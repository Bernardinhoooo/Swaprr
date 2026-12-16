import AppKit

/// The app's look: follow the Mac, or always light, or always dark.
enum Theme: String, CaseIterable, Identifiable {
    case system, light, dark

    var id: String { rawValue }

    var label: String {
        switch self {
        case .system: "Automático"
        case .light: "Claro"
        case .dark: "Escuro"
        }
    }

    var symbol: String {
        switch self {
        case .system: "circle.lefthalf.filled"
        case .light: "sun.max"
        case .dark: "moon"
        }
    }

    var appearance: NSAppearance? {
        switch self {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }

    static var saved: Theme {
        Theme(rawValue: UserDefaults.standard.string(forKey: "theme") ?? "") ?? .system
    }

    func save() { UserDefaults.standard.set(rawValue, forKey: "theme") }
}

enum DockIcon {
    /// macOS only picks a dark app icon from an asset catalog, which needs
    /// Xcode to build; until then the Dock icon is swapped while Swaprr runs.
    @MainActor static func update() {
        let isDark = NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        guard let url = Bundle.main.url(forResource: isDark ? "AppIcon-Dark" : "AppIcon", withExtension: "icns"),
              let image = NSImage(contentsOf: url)
        else { return }
        NSApp.applicationIconImage = image
    }
}
