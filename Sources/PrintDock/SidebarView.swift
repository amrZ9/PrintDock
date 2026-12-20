import SwiftUI

struct SidebarView: View {
    @EnvironmentObject var store: Store

    var body: some View {
        VStack(spacing: 0) {
            Form {
                printerSection
                optionsSection
                queueSection
            }
            .formStyle(.grouped)

            Divider()
            footer
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }

    // MARK: printer

    private var printerSection: some View {
        Section {
            if store.printers.isEmpty {
                HStack {
                    Label("No printers found", systemImage: "exclamationmark.triangle").foregroundStyle(.secondary)
                    Spacer()
                    Button("Add…") {
                        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Print-Scan-Settings.extension")!)
                    }
                }
            } else {
                Picker("Printer", selection: $store.selectedPrinter) {
                    ForEach(store.printers) { p in Text(p.displayName).tag(p.name) }
                }
                if let p = store.currentPrinter {
                    HStack {
                        Circle().fill(color(for: p)).frame(width: 8, height: 8)
                        Text(p.stateText).foregroundStyle(.secondary)
                        Spacer()
                        if p.state == 5 {
                            Button("Resume") { store.resumePrinter() }.controlSize(.small)
                        }
                    }
                    .font(.callout)
                }
            }
        }
    }

    private func color(for p: Printer) -> Color {
        switch p.state { case 4: return .blue; case 5: return .orange; default: return .green }
    }

    // MARK: options

    private var optionsSection: some View {
        Section("Options") {
            Stepper(value: $store.options.copies, in: 1...999) {
                HStack { Text("Copies"); Spacer(); Text("\(store.options.copies)").monospacedDigit().foregroundStyle(.secondary) }
            }
            if store.options.copies > 1 {
                Toggle("Collate", isOn: $store.options.collate)
            }
            LabeledContent("Pages") {
                TextField("", text: $store.options.pageRange, prompt: Text("All"))
                    .multilineTextAlignment(.trailing)
                    .textFieldStyle(.plain)
                    .foregroundStyle(store.options.isRangeValid ? Color.primary : .red)
                    .help("e.g. 1-3, 5, 8-10")
            }
            Picker("Two-sided", selection: $store.options.duplex) {
                ForEach(Duplex.allCases) { Text($0.label).tag($0) }
            }
            .disabled(store.currentPrinter?.hasDuplex == false)

            Picker("Paper", selection: $store.options.paper) {
                Text("Printer default").tag("")
                ForEach(paperChoices, id: \.self) { Text(prettyPaper($0)).tag($0) }
            }
            Picker("Orientation", selection: $store.options.landscape) {
                Label("Portrait", systemImage: "rectangle.portrait").tag(false)
                Label("Landscape", systemImage: "rectangle").tag(true)
            }
            .pickerStyle(.segmented)
            Picker("Pages per sheet", selection: $store.options.pagesPerSheet) {
                ForEach(PrintOptions.pagesPerSheetChoices, id: \.self) { Text("\($0)").tag($0) }
            }
            Toggle("Fit to page", isOn: $store.options.fitToPage)
            Toggle("Black & white", isOn: $store.options.blackAndWhite)
        }
    }

    private var paperChoices: [String] {
        var c = store.currentPrinter?.paperSizes ?? ["A4", "Letter", "Legal", "A5"]
        if !store.options.paper.isEmpty && !c.contains(store.options.paper) { c.append(store.options.paper) }
        return c
    }

    private func prettyPaper(_ s: String) -> String {
        s.replacingOccurrences(of: "Env", with: "Envelope ")
    }

    // MARK: queue

    private var queueSection: some View {
        Section {
            if store.jobs.isEmpty {
                Text("Nothing in the queue").foregroundStyle(.secondary)
            } else {
                ForEach(store.jobs) { job in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Job \(job.id.split(separator: "-").last.map(String.init) ?? job.id)")
                            Text("\(ByteCountFormatter.string(fromByteCount: job.size, countStyle: .file)) · \(job.date)")
                                .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        }
                        Spacer()
                        Button { store.cancel(job) } label: { Image(systemName: "xmark.circle.fill") }
                            .buttonStyle(.borderless).foregroundStyle(.secondary).help("Cancel this job")
                    }
                }
            }
        } header: {
            HStack {
                Text("Queue")
                Spacer()
                if store.jobs.count > 1 {
                    Button("Cancel All", role: .destructive) { store.cancelAll() }
                        .buttonStyle(.borderless).font(.caption)
                }
            }
        }
    }

    // MARK: footer

    private var footer: some View {
        VStack(spacing: 8) {
            if !store.items.isEmpty {
                Text(summary).font(.callout).foregroundStyle(.secondary)
            }
            Button(action: store.printAll) {
                HStack {
                    if store.isPrinting { ProgressView().controlSize(.small) }
                    Text(store.isPrinting ? "Printing…" : "Print")
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.extraLarge)
            .keyboardShortcut("p")
            .disabled(!store.canPrint)
        }
        .padding(14)
    }

    private var summary: String {
        let n = store.items.count
        var s = "\(n) file\(n == 1 ? "" : "s")"
        if let p = store.totalPages { s += " · \(p) page\(p == 1 ? "" : "s")" }
        if store.options.copies > 1 { s += " × \(store.options.copies)" }
        return s
    }
}
