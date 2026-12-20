import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        Task { @MainActor in Store.shared.start() }
    }

    /// Files dropped on the Dock icon or opened via "Open With".
    func application(_ application: NSApplication, open urls: [URL]) {
        Task { @MainActor in
            Store.shared.add(urls)
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}

@main
struct PrintDockApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @StateObject private var store = Store.shared

    var body: some Scene {
        Window("PrintDock", id: "main") {
            ContentView()
                .environmentObject(store)
        }
        .defaultSize(width: 920, height: 720)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Add Files…") { store.showImporter = true }.keyboardShortcut("o")
            }
            CommandGroup(replacing: .printItem) {
                Button("Print") { store.printAll() }.keyboardShortcut("p").disabled(!store.canPrint)
            }
        }

        MenuBarExtra("PrintDock", systemImage: "printer.fill") {
            MenuBarContent().environmentObject(store)
        }
    }
}

struct MenuBarContent: View {
    @EnvironmentObject var store: Store
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button("Print Files…") { quickPrint() }
        Button("Open PrintDock") { showMain() }
        Divider()
        if let p = store.currentPrinter {
            Text("\(p.displayName) — \(p.stateText)")
        }
        Text(store.jobs.isEmpty ? "Queue is empty" : "\(store.jobs.count) job\(store.jobs.count == 1 ? "" : "s") in queue")
        if !store.jobs.isEmpty {
            Button("Cancel All Jobs") { store.cancelAll() }
        }
        Divider()
        Button("Quit PrintDock") { NSApp.terminate(nil) }.keyboardShortcut("q")
    }

    private func showMain() {
        openWindow(id: "main")
        NSApp.activate(ignoringOtherApps: true)
    }

    /// Pick files and print them right away with the saved settings.
    private func quickPrint() {
        NSApp.activate(ignoringOtherApps: true)
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.title = "Choose files to print"
        panel.prompt = "Print"
        guard panel.runModal() == .OK else { return }
        store.add(panel.urls)
        showMain()
        store.printAll()
    }
}
