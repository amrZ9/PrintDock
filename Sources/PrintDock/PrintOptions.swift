import Foundation

enum Duplex: String, Codable, CaseIterable, Identifiable {
    case off, longEdge, shortEdge
    var id: String { rawValue }
    var label: String {
        switch self {
        case .off: return "Off"
        case .longEdge: return "Long edge (book)"
        case .shortEdge: return "Short edge (flip)"
        }
    }
    var cups: String {
        switch self {
        case .off: return "one-sided"
        case .longEdge: return "two-sided-long-edge"
        case .shortEdge: return "two-sided-short-edge"
        }
    }
}

struct PrintOptions: Codable, Equatable {
    var copies = 1
    var pageRange = ""
    var duplex: Duplex = .longEdge
    var paper = ""            // empty = printer default
    var landscape = false
    var pagesPerSheet = 1
    var fitToPage = true
    var collate = true
    var blackAndWhite = false

    static let pagesPerSheetChoices = [1, 2, 4, 6, 9, 16]

    var cleanedRange: String { pageRange.replacingOccurrences(of: " ", with: "") }

    var isRangeValid: Bool {
        cleanedRange.isEmpty ||
        cleanedRange.range(of: #"^\d+(-\d+)?(,\d+(-\d+)?)*$"#, options: .regularExpression) != nil
    }

    func lpArguments(printer: String, title: String) -> [String] {
        var a = ["-d", printer, "-t", title]
        if copies > 1 {
            a += ["-n", String(copies), "-o", collate ? "collate=true" : "collate=false"]
        }
        if !cleanedRange.isEmpty && isRangeValid { a += ["-P", cleanedRange] }
        a += ["-o", "sides=\(duplex.cups)"]
        if !paper.isEmpty { a += ["-o", "PageSize=\(paper)"] }
        if landscape { a += ["-o", "landscape"] }
        if pagesPerSheet > 1 { a += ["-o", "number-up=\(pagesPerSheet)"] }
        if fitToPage { a += ["-o", "fit-to-page"] }
        if blackAndWhite { a += ["-o", "print-color-mode=monochrome"] }
        return a
    }

    // MARK: persistence
    private static let key = "printOptions"
    static func load() -> PrintOptions {
        guard let d = UserDefaults.standard.data(forKey: key),
              let o = try? JSONDecoder().decode(PrintOptions.self, from: d) else { return PrintOptions() }
        return o
    }
    func save() {
        if let d = try? JSONEncoder().encode(self) { UserDefaults.standard.set(d, forKey: Self.key) }
    }
}
