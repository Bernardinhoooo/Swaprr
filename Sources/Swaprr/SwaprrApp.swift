import SwiftUI

@main
struct SwaprrApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    private let store = Store.shared

    var body: some Scene {
        Window("Swaprr", id: "main") {
            ContentView()
                .environment(store)
        }
        .defaultSize(width: 760, height: 480)
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Abrir…") { store.chooseFiles() }
                    .keyboardShortcut("o")
            }
            CommandGroup(replacing: .saveItem) {
                Button("Guardar") { store.save() }
                    .keyboardShortcut("s")
                    .disabled(store.isBusy || store.unsavedCount == 0)
                Button("Mostrar no Finder") { store.revealSaved() }
                    .keyboardShortcut("r")
                    .disabled(store.savedURLs.isEmpty)
            }
            // No text fields in Swaprr, so Edit only needs list commands.
            CommandGroup(replacing: .pasteboard) {
                Button("Selecionar tudo") { store.selectAll() }
                    .keyboardShortcut("a")
                    .disabled(store.items.isEmpty)
                Button("Remover da lista") { store.removeSelected() }
                    .keyboardShortcut(.delete, modifiers: [])
                    .disabled(store.selection.isEmpty)
            }
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var appearanceObservation: NSKeyValueObservation?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        MainActor.assumeIsolated { Store.shared.applyTheme() }
        // Keep the Dock icon in step when the Mac switches light/dark by itself.
        appearanceObservation = NSApp.observe(\.effectiveAppearance) { _, _ in
            Task { @MainActor in DockIcon.update() }
        }
        NSApp.activate()
    }

    /// Files dropped on the Dock icon or opened with "Abrir com".
    func application(_ application: NSApplication, open urls: [URL]) {
        Task { @MainActor in Store.shared.add(urls) }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationWillTerminate(_ notification: Notification) {
        MainActor.assumeIsolated { Store.shared.cleanUp() }
    }
}
