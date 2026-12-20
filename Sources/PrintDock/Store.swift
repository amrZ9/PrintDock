import AppKit
import QuickLookThumbnailing

struct PrintItem: Identifiable, Equatable {
    enum Status: Equatable { case ready, sending, sent, failed(String) }
    let id = UUID()
    let url: URL
    var thumbnail: NSImage?
    var pageCount: Int?
    var status: Status = .ready

    var name: String { url.lastPathComponent }
}

@MainActor
final class Store: ObservableObject {
    static let shared = Store()

    @Published var items: [PrintItem] = []
    @Published var printers: [Printer] = []
    @Published var selectedPrinter = UserDefaults.standard.string(forKey: "printer") ?? "" {
        didSet { UserDefaults.standard.set(selectedPrinter, forKey: "printer") }
    }
    @Published var options = PrintOptions.load() { didSet { options.save() } }
    @Published var jobs: [PrintJob] = []
    @Published var isPrinting = false
    @Published var banner: Banner?
    @Published var showImporter = false

    struct Banner: Equatable { let text: String; let isError: Bool }

    private var timer: Timer?
    private let tempDir: URL = {
        let d = FileManager.default.temporaryDirectory.appendingPathComponent("PrintDock", isDirectory: true)
        try? FileManager.default.removeItem(at: d)   // clear conversions from previous runs
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }()

    var currentPrinter: Printer? { printers.first { $0.name == selectedPrinter } }
    var totalPages: Int? {
        let counts = items.compactMap(\.pageCount)
        return counts.count == items.count && !counts.isEmpty ? counts.reduce(0, +) : nil
    }
    var canPrint: Bool { !items.isEmpty && !isPrinting && currentPrinter != nil && options.isRangeValid }

    func start() {
        guard timer == nil else { return }
        refreshPrinters()
        refreshJobs()
        timer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refreshJobs(); self?.refreshPrinterStates() }
        }
    }

    // MARK: printers & jobs

    func refreshPrinters() {
        Task.detached {
            let r = CUPS.printers()
            await MainActor.run {
                self.printers = r.list
                if !r.list.contains(where: { $0.name == self.selectedPrinter }) {
                    self.selectedPrinter = r.defaultName ?? ""
                }
            }
        }
    }

    private func refreshPrinterStates() {
        let names = printers.map(\.name)
        Task.detached {
            let updated = names.map(CUPS.printer(named:))
            await MainActor.run { if updated.map(\.name) == self.printers.map(\.name) { self.printers = updated } }
        }
    }

    func refreshJobs() {
        Task.detached {
            let j = CUPS.jobs()
            await MainActor.run { if j != self.jobs { self.jobs = j } }
        }
    }

    func cancel(_ job: PrintJob) {
        Task.detached { _ = CUPS.cancel(job.id); await MainActor.run { self.refreshJobs() } }
    }

    func cancelAll() {
        let names = printers.map(\.name)
        Task.detached {
            names.forEach { _ = CUPS.cancelAll(printer: $0) }
            await MainActor.run { self.refreshJobs() }
        }
    }

    func resumePrinter() {
        guard let p = currentPrinter else { return }
        Task.detached {
            let r = CUPS.resume(printer: p.name)
            await MainActor.run {
                if r.code != 0 { self.show("Couldn't resume printer: \(r.out)", error: true) }
                self.refreshPrinterStates()
            }
        }
    }

    // MARK: files

    func add(_ urls: [URL]) {
        var skipped: [String] = []
        for url in urls {
            var isDir: ObjCBool = false
            guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir) else { continue }
            if isDir.boolValue {
                let kids = (try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: nil,
                                                                        options: .skipsHiddenFiles)) ?? []
                add(kids.sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending })
                continue
            }
            guard Converter.isSupported(url) else { skipped.append(url.lastPathComponent); continue }
            guard !items.contains(where: { $0.url == url && $0.status != .sent }) else { continue }
            let item = PrintItem(url: url, pageCount: Converter.pageCount(of: url))
            items.append(item)
            loadThumbnail(for: item)
        }
        if !skipped.isEmpty { show("Skipped unsupported: \(skipped.joined(separator: ", "))", error: true) }
    }

    func remove(_ item: PrintItem) {
        guard !isPrinting else { return }
        items.removeAll { $0.id == item.id }
    }

    func clear() { if !isPrinting { items.removeAll() } }

    private func loadThumbnail(for item: PrintItem) {
        let req = QLThumbnailGenerator.Request(fileAt: item.url, size: CGSize(width: 240, height: 300),
                                               scale: NSScreen.main?.backingScaleFactor ?? 2,
                                               representationTypes: .thumbnail)
        QLThumbnailGenerator.shared.generateBestRepresentation(for: req) { rep, _ in
            guard let img = rep?.nsImage else { return }
            Task { @MainActor in
                if let i = self.items.firstIndex(where: { $0.id == item.id }) { self.items[i].thumbnail = img }
            }
        }
    }

    // MARK: printing

    func printAll() {
        guard canPrint, let printer = currentPrinter else { return }
        isPrinting = true
        banner = nil
        let opts = options
        let ids = items.filter { $0.status != .sent }.map(\.id)

        Task { @MainActor in
            var ok = 0, failed = 0
            for id in ids {
                guard let i = items.firstIndex(where: { $0.id == id }) else { continue }
                items[i].status = .sending
                let item = items[i]
                do {
                    let file = try Converter.printableFile(for: item.url, in: tempDir)
                    let r = await Task.detached {
                        CUPS.submit(file: file.path, printer: printer.name, title: item.name, options: opts)
                    }.value
                    setStatus(id, r.code == 0 ? .sent : .failed(r.out.isEmpty ? "Printer refused the job" : r.out))
                    r.code == 0 ? (ok += 1) : (failed += 1)
                } catch {
                    setStatus(id, .failed(error.localizedDescription))
                    failed += 1
                }
            }
            isPrinting = false
            refreshJobs()
            if failed == 0 {
                NSSound(named: "Glass")?.play()
                show("Sent \(ok) file\(ok == 1 ? "" : "s") to \(printer.displayName)", error: false)
                try? await Task.sleep(for: .seconds(1.5))
                withAnimationSafe { self.items.removeAll { $0.status == .sent } }
            } else {
                show("\(failed) file\(failed == 1 ? "" : "s") failed — see the red cards", error: true)
            }
        }
    }

    private func setStatus(_ id: UUID, _ s: PrintItem.Status) {
        if let i = items.firstIndex(where: { $0.id == id }) { items[i].status = s }
    }

    func show(_ text: String, error: Bool) {
        let b = Banner(text: text, isError: error)
        banner = b
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(error ? 8 : 4))
            if self.banner == b { self.banner = nil }
        }
    }

    private func withAnimationSafe(_ f: () -> Void) { f() }
}
