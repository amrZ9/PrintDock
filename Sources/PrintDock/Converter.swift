import AppKit
import PDFKit
import UniformTypeIdentifiers

/// Turns any supported file into something CUPS prints reliably (PDF, or the file itself).
@MainActor
enum Converter {
    enum Failure: LocalizedError {
        case unsupported(String), unreadable(String)
        var errorDescription: String? {
            switch self {
            case .unsupported(let n): return "Can't print this kind of file: \(n)"
            case .unreadable(let n): return "Couldn't open \(n)"
            }
        }
    }

    static func type(of url: URL) -> UTType? {
        (try? url.resourceValues(forKeys: [.contentTypeKey]))?.contentType
            ?? UTType(filenameExtension: url.pathExtension)
    }

    static func isSupported(_ url: URL) -> Bool {
        guard let t = type(of: url) else { return false }
        return t.conforms(to: .pdf) || t.conforms(to: UTType("com.adobe.postscript") ?? .pdf) || t.conforms(to: .image) || isRichText(t)
    }

    private static func isRichText(_ t: UTType) -> Bool {
        let extra = ["org.openxmlformats.wordprocessingml.document", "com.microsoft.word.doc",
                     "org.oasis-open.opendocument.text"].compactMap { UTType($0) }
        return t.conforms(to: .text) || t.conforms(to: .rtf) || t.conforms(to: .rtfd) ||
            t.conforms(to: .html) || t.conforms(to: .webArchive) || extra.contains { t.conforms(to: $0) }
    }

    static func printableFile(for url: URL, in dir: URL) throws -> URL {
        let name = url.lastPathComponent
        guard let t = type(of: url) else { throw Failure.unsupported(name) }
        if t.conforms(to: .pdf) || t.conforms(to: UTType("com.adobe.postscript") ?? .pdf) { return url }

        let out = dir.appendingPathComponent(url.deletingPathExtension().lastPathComponent + "-\(UUID().uuidString.prefix(6)).pdf")

        if t.conforms(to: .image) {
            guard let img = NSImage(contentsOf: url) else { throw Failure.unreadable(name) }
            let doc = PDFDocument()
            // Support multi-page TIFFs
            let reps = img.representations.compactMap { $0 as? NSBitmapImageRep }
            if reps.count > 1 {
                for (i, rep) in reps.enumerated() {
                    let one = NSImage(size: rep.size); one.addRepresentation(rep)
                    if let p = PDFPage(image: one) { doc.insert(p, at: i) }
                }
            } else if let p = PDFPage(image: img) {
                doc.insert(p, at: 0)
            }
            guard doc.pageCount > 0, doc.write(to: out) else { throw Failure.unreadable(name) }
            return out
        }

        if isRichText(t) {
            let attr: NSAttributedString
            do { attr = try NSAttributedString(url: url, options: [:], documentAttributes: nil) }
            catch { throw Failure.unreadable(name) }
            try renderToPDF(attr, out: out)
            return out
        }
        throw Failure.unsupported(name)
    }

    /// Paginates attributed text into a PDF using AppKit's print system (no dialog).
    private static func renderToPDF(_ text: NSAttributedString, out: URL) throws {
        let info = NSPrintInfo.shared.copy() as! NSPrintInfo
        info.jobDisposition = .save
        info.dictionary()[NSPrintInfo.AttributeKey.jobSavingURL] = out
        info.horizontalPagination = .fit
        info.verticalPagination = .automatic
        info.isVerticallyCentered = false
        info.isHorizontallyCentered = false
        info.leftMargin = 54; info.rightMargin = 54; info.topMargin = 54; info.bottomMargin = 54

        let width = info.paperSize.width - info.leftMargin - info.rightMargin
        let tv = NSTextView(frame: NSRect(x: 0, y: 0, width: width, height: 100))
        tv.isVerticallyResizable = true
        tv.textContainer?.widthTracksTextView = true
        tv.textStorage?.setAttributedString(text)
        if let lm = tv.layoutManager, let tc = tv.textContainer {
            lm.ensureLayout(for: tc)
            let h = lm.usedRect(for: tc).height
            tv.setFrameSize(NSSize(width: width, height: max(h, 10)))
        }

        let op = NSPrintOperation(view: tv, printInfo: info)
        op.showsPrintPanel = false
        op.showsProgressPanel = false
        guard op.run(), FileManager.default.fileExists(atPath: out.path) else {
            throw Failure.unreadable(out.lastPathComponent)
        }
    }

    static func pageCount(of url: URL) -> Int? {
        guard type(of: url)?.conforms(to: .pdf) == true else { return nil }
        return PDFDocument(url: url)?.pageCount
    }
}
