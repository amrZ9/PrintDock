import Foundation

enum Shell {
    @discardableResult
    static func run(_ path: String, _ args: [String]) -> (code: Int32, out: String) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = pipe
        do { try p.run() } catch { return (-1, error.localizedDescription) }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return (p.terminationStatus,
                String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines))
    }
}

struct Printer: Identifiable, Hashable {
    var id: String { name }
    let name: String
    var displayName: String
    /// 3 = idle, 4 = printing, 5 = stopped
    var state: Int
    var paperSizes: [String]
    var hasDuplex: Bool

    var stateText: String {
        switch state {
        case 4: return "Printing"
        case 5: return "Paused"
        default: return "Ready"
        }
    }
}

struct PrintJob: Identifiable, Hashable {
    let id: String
    let user: String
    let size: Int64
    let date: String
}

enum CUPS {
    static func printers() -> (list: [Printer], defaultName: String?) {
        let names = Shell.run("/usr/bin/lpstat", ["-e"]).out
            .split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        let list = names.map(printer(named:))
        var def: String?
        let d = Shell.run("/usr/bin/lpstat", ["-d"]).out
        if let r = d.range(of: ": ") {
            let s = d[r.upperBound...].trimmingCharacters(in: .whitespaces)
            if names.contains(s) { def = s }
        }
        return (list, def ?? names.first)
    }

    static func printer(named name: String) -> Printer {
        let info = Shell.run("/usr/bin/lpoptions", ["-p", name]).out
        let display = value(of: "printer-info", in: info) ?? name.replacingOccurrences(of: "_", with: " ")
        let state = Int(value(of: "printer-state", in: info) ?? "3") ?? 3

        var sizes: [String] = []
        var duplex = false
        for line in Shell.run("/usr/bin/lpoptions", ["-p", name, "-l"]).out.split(separator: "\n") {
            guard let colon = line.firstIndex(of: ":") else { continue }
            let key = line[..<colon].split(separator: "/").first.map(String.init) ?? ""
            let opts = line[line.index(after: colon)...].split(separator: " ")
                .map { $0.hasPrefix("*") ? String($0.dropFirst()) : String($0) }
            if key == "PageSize" { sizes = opts }
            if key == "Duplex" && opts.contains(where: { $0.hasPrefix("Duplex") }) { duplex = true }
        }
        return Printer(name: name, displayName: display, state: state, paperSizes: sizes, hasDuplex: duplex)
    }

    /// Parses `key=value`, `key='quoted value'` or `key=escaped\ value` from lpoptions output.
    private static func value(of key: String, in text: String) -> String? {
        guard let r = text.range(of: key + "=") else { return nil }
        var rest = text[r.upperBound...]
        if rest.first == "'" {
            rest = rest.dropFirst()
            return rest.firstIndex(of: "'").map { String(rest[..<$0]) }
        }
        var out = ""
        var escaped = false
        for c in rest {
            if escaped { out.append(c); escaped = false; continue }
            if c == "\\" { escaped = true; continue }
            if c == " " { break }
            out.append(c)
        }
        return out
    }

    static func jobs() -> [PrintJob] {
        Shell.run("/usr/bin/lpstat", ["-o"]).out.split(separator: "\n").compactMap { line in
            let p = line.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
            guard p.count >= 3 else { return nil }
            return PrintJob(id: p[0], user: p[1], size: Int64(p[2]) ?? 0,
                            date: p.dropFirst(3).joined(separator: " "))
        }
    }

    static func cancel(_ jobID: String) -> (code: Int32, out: String) {
        Shell.run("/usr/bin/cancel", [jobID])
    }

    static func cancelAll(printer: String) -> (code: Int32, out: String) {
        Shell.run("/usr/bin/cancel", ["-a", printer])
    }

    static func resume(printer: String) -> (code: Int32, out: String) {
        Shell.run("/usr/sbin/cupsenable", [printer])
    }

    static func submit(file: String, printer: String, title: String, options: PrintOptions) -> (code: Int32, out: String) {
        Shell.run("/usr/bin/lp", options.lpArguments(printer: printer, title: title) + [file])
    }
}
