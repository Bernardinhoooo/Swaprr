import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @Environment(Store.self) private var store

    var body: some View {
        @Bindable var store = store
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                OriginalsPanel(isDropTargeted: store.isDropTargeted)
                Image(systemName: "arrow.right")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(store.items.isEmpty ? .tertiary : .secondary)
                    .offset(x: store.isBusy ? 3 : 0)
                    .animation(.spring(duration: 0.45, bounce: 0), value: store.isBusy)
                    .frame(width: 44)
                    .accessibilityHidden(true)
                ConvertedPanel()
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)
            .padding(.bottom, 16)

            Divider()
            FooterBar()
        }
        .frame(minWidth: 640, minHeight: 380)
        .onDrop(of: [.fileURL], isTargeted: $store.isDropTargeted) { providers in
            for provider in providers {
                _ = provider.loadObject(ofClass: URL.self) { url, _ in
                    guard let url else { return }
                    Task { @MainActor in store.add([url]) }
                }
            }
            return true
        }
        .navigationTitle("Swaprr")
        .navigationSubtitle(subtitle)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                if !store.items.isEmpty {
                    Button("Adicionar imagens", systemImage: "plus") { store.chooseFiles() }
                        .help("Adicionar imagens")
                    if store.selection.isEmpty {
                        Button("Limpar", systemImage: "trash") { store.clear() }
                            .help("Limpar a lista")
                    } else {
                        Button("Remover selecionadas", systemImage: "trash") { store.removeSelected() }
                            .help("Remover as imagens selecionadas (⌫)")
                    }
                }
                Menu {
                    Picker("Tema", selection: $store.theme) {
                        ForEach(Theme.allCases) { theme in
                            Label(theme.label, systemImage: theme.symbol).tag(theme)
                        }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                } label: {
                    Label("Tema", systemImage: store.theme.symbol)
                }
                .menuIndicator(.hidden)
                .help("Tema: \(store.theme.label)")
            }
        }
    }

    private var subtitle: String {
        switch store.items.count {
        case 0: ""
        case 1: "1 imagem"
        case let n: "\(n) imagens"
        }
    }
}

// MARK: - Panels

private struct OriginalsPanel: View {
    @Environment(Store.self) private var store
    let isDropTargeted: Bool

    var body: some View {
        if store.items.isEmpty {
            DropZone(isTargeted: isDropTargeted)
        } else {
            Panel(title: "Originais", count: store.items.count, detail: selectionDetail,
                  highlighted: isDropTargeted, onBackgroundTap: { store.selection = [] }) {
                ForEach(store.items) { item in
                    let selected = store.selection.contains(item.id)
                    ImageRow(hoverKey: "in-\(item.id)", thumbnail: item.info?.thumbnail, name: item.name,
                             meta: originalMeta(item), selected: selected)
                        .onTapGesture { store.select(item, modifiers: NSEvent.modifierFlags) }
                        .contextMenu {
                            Button("Mostrar no Finder") {
                                let urls = selected ? store.selectedItems.map(\.url) : [item.url]
                                NSWorkspace.shared.activateFileViewerSelecting(urls)
                            }
                            Divider()
                            if selected && store.selection.count > 1 {
                                Button("Remover \(store.selection.count) da lista") { store.removeSelected() }
                            } else {
                                Button("Remover da lista") { store.remove([item.id]) }
                            }
                        }
                }
            }
        }
    }

    private var selectionDetail: String? {
        switch store.selection.count {
        case 0: nil
        case 1: "1 selecionada"
        case let n: "\(n) selecionadas"
        }
    }

    private func originalMeta(_ item: Item) -> Text {
        guard let info = item.info else {
            if case .failed = item.state {
                return Text(item.url.pathExtension.uppercased() + " · " + bytes(Converter.fileSize(item.url)))
            }
            return Text("A ler…")
        }
        return Text("\(info.label) · \(bytes(Converter.fileSize(item.url))) · \(info.width) × \(info.height)")
    }
}

private struct ConvertedPanel: View {
    @Environment(Store.self) private var store

    var body: some View {
        if store.items.isEmpty {
            Panel(title: nil, count: 0) {
                EmptyView()
            }
            .overlay {
                Text("As imagens em \(store.format.label) aparecem aqui")
                    .font(.system(size: 12))
                    .foregroundStyle(.tertiary)
                    .padding(24)
            }
        } else {
            Panel(title: store.format.label, count: store.convertedCount) {
                ForEach(store.items) { item in
                    ConvertedRow(item: item, format: store.format)
                }
            }
        }
    }
}

private struct ConvertedRow: View {
    let item: Item
    let format: ImageFormat

    var body: some View {
        switch item.state {
        case .reading, .converting:
            ImageRow(hoverKey: hoverKey, thumbnail: item.info?.thumbnail, name: convertedName, meta: Text("A converter…"),
                     status: { ProgressView().controlSize(.small) })
        case .failed(let message):
            ImageRow(hoverKey: hoverKey, thumbnail: item.info?.thumbnail, name: item.name, meta: Text(message), dimmed: true,
                     status: { Image(systemName: "exclamationmark.circle").foregroundStyle(.orange) })
        case .done(let output):
            ImageRow(hoverKey: hoverKey, thumbnail: output.thumbnail ?? item.info?.thumbnail,
                     name: output.alreadyInFormat ? item.name : convertedName,
                     meta: meta(output),
                     status: {
                         Image(systemName: "checkmark.circle.fill")
                             .symbolRenderingMode(.palette)
                             .foregroundStyle(.white, .green)
                             .transition(.scale(scale: 0.4).combined(with: .opacity))
                     })
                .onDrag { NSItemProvider(contentsOf: item.savedURL ?? output.url) ?? NSItemProvider() }
                .contextMenu {
                    if let saved = item.savedURL {
                        Button("Mostrar no Finder") { NSWorkspace.shared.activateFileViewerSelecting([saved]) }
                    }
                }
        }
    }

    private var hoverKey: String { "out-\(item.id)" }

    private var convertedName: String {
        item.url.deletingPathExtension().lastPathComponent + "." + format.fileExtension
    }

    private func meta(_ output: Converter.Output) -> Text {
        let base = Text("\(format.label) · \(bytes(output.byteCount))")
        if output.alreadyInFormat { return base + Text(" · já estava neste formato") }
        if item.savedURL != nil { return base + Text(" · guardada") }
        let original = Converter.fileSize(item.url)
        guard original > 0 else { return base }
        let change = Int((1 - Double(output.byteCount) / Double(original)) * 100)
        return change > 0 ? base + Text(" · ") + Text("−\(change)%").foregroundStyle(.green) : base
    }
}

/// Rounded well that both lists live in.
private struct Panel<Content: View>: View {
    let title: String?
    let count: Int
    var detail: String? = nil
    var highlighted = false
    var onBackgroundTap: (() -> Void)? = nil
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 0) {
            if let title {
                HStack {
                    Text(title).font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                    Spacer()
                    if let detail {
                        Text(detail).font(.system(size: 11)).monospacedDigit().foregroundStyle(.secondary)
                    } else if count > 0 {
                        Text("\(count)").font(.system(size: 11)).monospacedDigit().foregroundStyle(.tertiary)
                    }
                }
                .padding(.horizontal, 14)
                .frame(height: 34)
            }
            ScrollView {
                LazyVStack(spacing: 0) { content }
                    .padding(.horizontal, 6)
                    .padding(.bottom, 6)
                    .animation(.spring(duration: 0.3, bounce: 0), value: count)
                // Clicking the empty space under the list clears the selection.
                Color.clear
                    .frame(maxWidth: .infinity, minHeight: 60)
                    .contentShape(Rectangle())
                    .onTapGesture { onBackgroundTap?() }
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(highlighted ? Color.accentColor.opacity(0.10) : Color.primary.opacity(0.04))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(highlighted ? Color.accentColor : Color.primary.opacity(0.06),
                              lineWidth: highlighted ? 2 : 1)
        )
        .animation(.easeOut(duration: 0.15), value: highlighted)
    }
}

private struct DropZone: View {
    @Environment(Store.self) private var store
    let isTargeted: Bool

    var body: some View {
        VStack(spacing: 0) {
            Image(systemName: "photo")
                .font(.system(size: 34, weight: .light))
                .foregroundStyle(isTargeted ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.tertiary))
                .offset(y: isTargeted ? -3 : 0)
                .padding(.bottom, 14)
            Text("Arraste imagens para aqui")
                .font(.system(size: 14, weight: .semibold))
            Text("Qualquer imagem, pode misturar formatos")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .padding(.top, 2)
            Button("Escolher ficheiros…") { store.chooseFiles() }
                .buttonStyle(.link)
                .padding(.top, 12)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(isTargeted ? Color.accentColor.opacity(0.10) : Color.primary.opacity(0.03))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(isTargeted ? Color.accentColor : Color.primary.opacity(0.15),
                              style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
        )
        .animation(.spring(duration: 0.35, bounce: 0), value: isTargeted)
    }
}

// MARK: - Row

private struct ImageRow<Status: View>: View {
    let thumbnail: CGImage?
    let name: String
    let meta: Text
    var dimmed = false
    var selected = false
    let hoverKey: String
    @ViewBuilder var status: () -> Status
    @Environment(Store.self) private var store

    init(hoverKey: String, thumbnail: CGImage?, name: String, meta: Text, dimmed: Bool = false, selected: Bool = false,
         @ViewBuilder status: @escaping () -> Status = { EmptyView() }) {
        self.selected = selected
        self.hoverKey = hoverKey
        self.thumbnail = thumbnail
        self.name = name
        self.meta = meta
        self.dimmed = dimmed
        self.status = status
    }

    var body: some View {
        HStack(spacing: 10) {
            Thumbnail(image: thumbnail)
            VStack(alignment: .leading, spacing: 1) {
                Text(name)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(selected ? Color.white : Color.primary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                meta
                    .font(.system(size: 11))
                    .monospacedDigit()
                    .foregroundStyle(selected ? AnyShapeStyle(Color.white.opacity(0.8)) : AnyShapeStyle(.secondary))
                    .lineLimit(1)
            }
            Spacer(minLength: 6)
            status()
                .frame(width: 18, height: 18)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 7)
        .opacity(dimmed ? 0.6 : 1)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(selected ? Color.accentColor
                      : store.hoveredRow == hoverKey ? Color.primary.opacity(0.05) : .clear)
        )
        .contentShape(Rectangle())
        .onHover { inside in
            if inside { store.hoveredRow = hoverKey } else if store.hoveredRow == hoverKey { store.hoveredRow = nil }
        }
        .transition(.opacity.combined(with: .offset(x: -8)))
    }
}

private struct Thumbnail: View {
    let image: CGImage?

    var body: some View {
        ZStack {
            Checkerboard()
            if let image {
                Image(decorative: image, scale: 2)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            }
        }
        .frame(width: 34, height: 34)
        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.5)
        )
    }
}

/// Shows through transparent images, like Preview does.
private struct Checkerboard: View {
    var body: some View {
        Canvas { context, size in
            let cell: CGFloat = 4
            for row in 0..<Int(size.height / cell) + 1 {
                for col in 0..<Int(size.width / cell) + 1 where (row + col).isMultiple(of: 2) {
                    context.fill(Path(CGRect(x: CGFloat(col) * cell, y: CGFloat(row) * cell, width: cell, height: cell)),
                                 with: .color(.primary.opacity(0.06)))
                }
            }
        }
    }
}

// MARK: - Footer

private struct FooterBar: View {
    @Environment(Store.self) private var store

    var body: some View {
        @Bindable var store = store
        HStack(spacing: 10) {
            Text("Converter para").foregroundStyle(.secondary)
            Picker("Converter para", selection: $store.format) {
                Section("Mais usados") {
                    ForEach(ImageFormat.common) { Text($0.menuLabel).tag($0) }
                }
                Section("Outros") {
                    ForEach(ImageFormat.other) { Text($0.menuLabel).tag($0) }
                }
            }
            .labelsHidden()
            .fixedSize()
            Text(hint)
                .font(.system(size: 11))
                .foregroundStyle(.tertiary)
                .lineLimit(1)
            Spacer(minLength: 8)
            Button(action: store.primaryAction) {
                Text(buttonTitle).padding(.horizontal, 4)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(store.isBusy || (store.unsavedCount == 0 && store.savedURLs.isEmpty))
        }
        .padding(.horizontal, 16)
        .frame(height: 52)
    }

    private var hint: String {
        if store.allAlreadyInFormat { return "Já estão todas em \(store.format.label)" }
        if !store.isBusy, store.unsavedCount == 0, !store.savedURLs.isEmpty { return "Guardadas junto aos originais" }
        return store.format.hint
    }

    private var buttonTitle: String {
        let unsaved = store.unsavedCount
        if store.isBusy || unsaved > 0 || store.savedURLs.isEmpty {
            return unsaved > 1 ? "Guardar \(unsaved)" : "Guardar"
        }
        return "Mostrar no Finder"
    }
}

func bytes(_ count: Int) -> String {
    ByteCountFormatter.string(fromByteCount: Int64(count), countStyle: .file)
}
