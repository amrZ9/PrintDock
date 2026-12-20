# PrintDock

A fast, no-nonsense print app for macOS. Drop files in, hit **Print**. That's it.

- **Drag & drop** files or whole folders onto the window or the Dock icon
- Prints **PDF, images (PNG, JPEG, HEIC, TIFF…), Word (.docx/.doc), RTF, OpenDocument, text and HTML**, converting them to PDF on the fly with built-in macOS frameworks
- **Copies, page ranges, two-sided printing, paper size, orientation, pages per sheet, fit to page, black & white**, with your settings remembered
- **Live print queue** with per-job cancel and *Cancel All*
- Shows printer status and offers a one-click **Resume** when a printer is paused
- **Menu bar icon** for quick "Print Files…" without opening the window
- Shortcuts: `⌘O` add files, `⌘P` print
- Native SwiftUI, universal binary (Apple Silicon + Intel), ~1 MB, no dependencies

Requires macOS 14 Sonoma or later.

## Install

1. Download `PrintDock-x.y.z.dmg` from [Releases](../../releases/latest)
2. Open it and drag **PrintDock** into **Applications**
3. First launch only: the app isn't notarized by Apple, so **right-click PrintDock → Open → Open**.
   (Or run `xattr -dr com.apple.quarantine /Applications/PrintDock.app`.)

## Build from source

```bash
git clone https://github.com/amrZ9/PrintDock.git
cd PrintDock
./scripts/build.sh 1.0.0      # → dist/PrintDock.app and dist/PrintDock-1.0.0.dmg
```

Needs Xcode 15+ (or the Swift toolchain). For quick dev runs: `swift run`.

## How it works

PrintDock talks to the standard macOS printing system (CUPS) via `lp`, `lpstat` and `cancel`, so it works with any printer that already shows up in **System Settings → Printers & Scanners**. Non-PDF documents are rendered to PDF first with AppKit/PDFKit so they print consistently.

## License

MIT. See [LICENSE](LICENSE).
