import AppKit
import Observation
import UniformTypeIdentifiers

@MainActor @Observable
final class Item: Identifiable {
    enum State {
        case reading, converting
        case done(Converter.Output)
        case failed(String)
    }

    let id = UUID()
    let url: URL
    var info: Converter.SourceInfo?
    var state: State = .reading
    var savedURL: URL?

    init(url: URL) { self.url = url }

    var name: String { url.lastPathComponent }

    var output: Converter.Output? {
        if case .done(let output) = state { return output }
        return nil
    }

    var isBusy: Bool {
        switch state {
        case .reading, .converting: true
        default: false
        }
    }

    /// Converted and not written next to the original yet.
    var needsSaving: Bool {
        guard let output else { return false }
        return !output.alreadyInFormat && savedURL == nil
    }
}

@MainActor @Observable
final class Store {
    static let shared = Store()

    private(set) var items: [Item] = []

    // View state kept here because the Command Line Tools don't ship
    // SwiftUI's @State macro.
    var isDropTargeted = false
    var hoveredRow: String?

    var theme: Theme = .saved {
        didSet { theme.save(); applyTheme() }
    }

    func applyTheme() {
        NSApp.appearance = theme.appearance
        DockIcon.update()
    }

    var format: ImageFormat = .jpeg {
        didSet { if format != oldValue { reconvertAll() } }
    }

    /// Bumped when the format changes or the list is cleared, so results
    /// from older conversions are thrown away.
    private var generation = 0
    private let workFolder = FileManager.default.temporaryDirectory
        .appendingPathComponent("Swaprr-\(ProcessInfo.processInfo.processIdentifier)")

    // MARK: Summary

    var isBusy: Bool { items.contains { $0.isBusy } }
    var convertedCount: Int { items.filter { $0.output != nil }.count }
    var unsavedCount: Int { items.filter(\.needsSaving).count }
    var savedURLs: [URL] { items.compactMap(\.savedURL) }
    var allAlreadyInFormat: Bool {
        !items.isEmpty && !isBusy && items.allSatisfy { $0.output?.alreadyInFormat ?? true }
            && items.contains { $0.output != nil }
    }

    // MARK: Adding

    func add(_ urls: [URL]) {
        let known = Set(items.map(\.url))
        let fresh = expand(urls).filter { !known.contains($0) }.map(Item.init)
        guard !fresh.isEmpty else { return }
        items += fresh

        Task {
            let infos = await withTaskGroup(of: (Int, Converter.SourceInfo?).self) { group in
                for (index, item) in fresh.enumerated() {
                    let url = item.url
                    group.addTask { (index, Converter.inspect(url)) }
                }
                var result: [Int: Converter.SourceInfo] = [:]
                for await (index, info) in group { result[index] = info }
                return result
            }
            for (index, item) in fresh.enumerated() {
                item.info = infos[index]
                if item.info == nil { item.state = .failed(Converter.Failure.unreadable.errorDescription!) }
            }
            convert(fresh.filter { $0.info != nil })
        }
    }

    /// Folders are opened and their images added.
    private func expand(_ urls: [URL]) -> [URL] {
        urls.flatMap { url -> [URL] in
            let isFolder = (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
            guard isFolder else { return [url] }
            let files = FileManager.default.enumerator(at: url, includingPropertiesForKeys: [.contentTypeKey],
                                                       options: [.skipsHiddenFiles, .skipsPackageDescendants])
            return (files?.allObjects as? [URL] ?? []).filter {
                (try? $0.resourceValues(forKeys: [.contentTypeKey]).contentType)?.conforms(to: .image) ?? false
            }.sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
        }
    }

    func chooseFiles() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = true
        panel.allowedContentTypes = [.image]
        panel.prompt = "Adicionar"
        if panel.runModal() == .OK { add(panel.urls) }
    }

    // MARK: Selection (originals panel)

    var selection: Set<UUID> = []
    /// Where a ⇧-click range starts, like in Finder.
    private var anchor: UUID?

    var selectedItems: [Item] { items.filter { selection.contains($0.id) } }

    /// Click selects one, ⌘-click toggles, ⇧-click extends a range.
    func select(_ item: Item, modifiers: NSEvent.ModifierFlags) {
        if modifiers.contains(.command) {
            if selection.contains(item.id) { selection.remove(item.id) } else { selection.insert(item.id) }
            anchor = item.id
        } else if modifiers.contains(.shift),
                  let anchor, let from = items.firstIndex(where: { $0.id == anchor }),
                  let to = items.firstIndex(where: { $0.id == item.id }) {
            selection = Set(items[min(from, to)...max(from, to)].map(\.id))
        } else {
            selection = [item.id]
            anchor = item.id
        }
    }

    func selectAll() {
        selection = Set(items.map(\.id))
    }

    func remove(_ ids: Set<UUID>) {
        items.removeAll { ids.contains($0.id) }
        selection.subtract(ids)
        if let anchor, ids.contains(anchor) { self.anchor = nil }
        if items.isEmpty { clear() }
    }

    func removeSelected() {
        remove(selection)
    }

    func clear() {
        generation += 1
        items = []
        selection = []
        try? FileManager.default.removeItem(at: workFolder)
    }

    // MARK: Converting

    private func reconvertAll() {
        generation += 1
        for item in items { item.savedURL = nil }
        convert(items.filter { $0.info != nil })
    }

    private func convert(_ list: [Item]) {
        guard !list.isEmpty else { return }
        let generation = generation, format = format, folder = workFolder
        for item in list { item.state = .converting }

        Task {
            let width = max(2, min(4, ProcessInfo.processInfo.activeProcessorCount / 2))
            for start in stride(from: 0, to: list.count, by: width) {
                let chunk = Array(list[start..<min(start + width, list.count)])
                await withTaskGroup(of: (Int, Result<Converter.Output, Error>).self) { group in
                    for (index, item) in chunk.enumerated() {
                        let url = item.url
                        let subfolder = folder.appendingPathComponent(UUID().uuidString)
                        group.addTask {
                            (index, Result { try Converter.convert(url, to: format, in: subfolder) })
                        }
                    }
                    for await (index, result) in group where generation == self.generation {
                        switch result {
                        case .success(let output): chunk[index].state = .done(output)
                        case .failure(let error): chunk[index].state = .failed(error.localizedDescription)
                        }
                    }
                }
                guard generation == self.generation else { return }
            }
        }
    }

    // MARK: Saving

    /// One button, two jobs: save what's new, then show it in Finder.
    func primaryAction() {
        if unsavedCount > 0 { save() } else if !savedURLs.isEmpty { revealSaved() }
    }

    func save() {
        var failed: [Item] = []
        for item in items where item.needsSaving {
            guard let output = item.output else { continue }
            let target = availableURL(in: item.url.deletingLastPathComponent(), name: output.url.lastPathComponent)
            do {
                try FileManager.default.copyItem(at: output.url, to: target)
                item.savedURL = target
            } catch {
                failed.append(item)
            }
        }
        if !failed.isEmpty { saveWithPanel(failed) }
    }

    /// When the original's folder can't be written to, ask where to put them.
    private func saveWithPanel(_ list: [Item]) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.prompt = "Guardar aqui"
        panel.message = "Não foi possível guardar junto aos originais. Escolha outra pasta."
        guard panel.runModal() == .OK, let folder = panel.url else { return }
        for item in list {
            guard let output = item.output else { continue }
            let target = availableURL(in: folder, name: output.url.lastPathComponent)
            if (try? FileManager.default.copyItem(at: output.url, to: target)) != nil { item.savedURL = target }
        }
    }

    func revealSaved() {
        NSWorkspace.shared.activateFileViewerSelecting(savedURLs)
    }

    /// "foto.png", then "foto 2.png", "foto 3.png"… like Finder.
    private func availableURL(in folder: URL, name: String) -> URL {
        let base = (name as NSString).deletingPathExtension, ext = (name as NSString).pathExtension
        var candidate = folder.appendingPathComponent(name)
        var n = 2
        while FileManager.default.fileExists(atPath: candidate.path) {
            candidate = folder.appendingPathComponent("\(base) \(n).\(ext)")
            n += 1
        }
        return candidate
    }

    func cleanUp() {
        try? FileManager.default.removeItem(at: workFolder)
    }
}
