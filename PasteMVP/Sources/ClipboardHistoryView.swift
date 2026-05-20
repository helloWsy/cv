import AppKit
import SwiftUI

struct ClipboardHistoryView: View {
    @ObservedObject var store: ClipboardStore
    @ObservedObject var presentationState: PanelPresentationState
    let onSelect: (ClipboardItem) -> Void
    let onDelete: (ClipboardItem) -> Void
    let onClose: () -> Void

    @State private var searchText = ""
    @State private var selectedID: UUID?
    @FocusState private var searchFocused: Bool

    private var filteredItems: [ClipboardItem] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else {
            return store.items
        }

        return store.items.filter { item in
            switch item.kind {
            case .text:
                let searchableText = (item.text ?? item.preview).lowercased()
                let typeAliases = ClipboardCardDisplayKind(for: item).searchAliases
                return searchableText.contains(query) || typeAliases.contains(query)
            case .image:
                return item.preview.lowercased().contains(query) || "image".contains(query)
            }
        }
    }

    var body: some View {
        VStack(spacing: 16) {
            toolbar

            if filteredItems.isEmpty {
                emptyState
            } else {
                historyRail
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(panelBackground)
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(.white.opacity(0.16), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .shadow(color: .black.opacity(0.30), radius: 28, x: 0, y: 18)
        .background(LocalKeyMonitor { event in
            handleKey(event)
        })
        .onAppear {
            resetForOpen()
        }
        .onChange(of: presentationState.openGeneration) { _, _ in
            resetForOpen()
        }
        .onChange(of: searchText) { _, _ in
            repairSelection()
        }
        .onChange(of: store.items.map(\.id)) { _, _ in
            repairSelection()
        }
    }

    private var toolbar: some View {
        HStack(spacing: 12) {
            HStack(spacing: 9) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.secondary)

                TextField("Search clipboard history", text: $searchText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 16, weight: .medium))
                    .focused($searchFocused)
            }
            .padding(.horizontal, 13)
            .frame(height: 42)
            .background(.black.opacity(0.20), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(.white.opacity(0.08), lineWidth: 1)
            )

            Button {
                onClose()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 14, weight: .bold))
                    .frame(width: 34, height: 34)
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .help("Close")
        }
    }

    private var historyRail: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 12) {
                    ForEach(filteredItems) { item in
                        ClipboardCard(
                            item: item,
                            image: store.image(for: item),
                            isSelected: item.id == selectedID,
                            onSelect: {
                                selectedID = item.id
                                onSelect(item)
                            },
                            onDelete: {
                                onDelete(item)
                            }
                        )
                        .id(item.id)
                    }
                }
                .padding(.horizontal, 2)
                .padding(.vertical, 4)
            }
            .onChange(of: selectedID) { _, id in
                guard let id else {
                    return
                }
                withAnimation(.easeOut(duration: 0.16)) {
                    proxy.scrollTo(id, anchor: .center)
                }
            }
            .onChange(of: presentationState.openGeneration) { _, _ in
                scrollToFirstItem(with: proxy)
            }
            .onChange(of: searchText) { _, _ in
                scrollToFirstItem(with: proxy)
            }
            .onAppear {
                scrollToFirstItem(with: proxy)
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "clipboard")
                .font(.system(size: 32, weight: .medium))
                .foregroundStyle(.secondary)
            Text("No clipboard history")
                .font(.system(size: 17, weight: .semibold))
            Text("Copy text or an image to start collecting history.")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var panelBackground: some ShapeStyle {
        .regularMaterial
    }

    private func handleKey(_ event: NSEvent) -> Bool {
        switch event.keyCode {
        case 53:
            onClose()
            return true
        case 123:
            moveSelection(by: -1)
            return true
        case 124:
            moveSelection(by: 1)
            return true
        case 36, 76:
            if let item = selectedItem {
                onSelect(item)
                return true
            }
            return false
        case 8:
            guard event.modifierFlags.contains(.command), let item = selectedItem else {
                return false
            }
            onSelect(item)
            return true
        case 51, 117:
            if searchFocused && !event.modifierFlags.contains(.command) {
                return false
            }
            if let item = selectedItem {
                onDelete(item)
                return true
            }
            return false
        default:
            return false
        }
    }

    private var selectedItem: ClipboardItem? {
        guard let selectedID else {
            return filteredItems.first
        }
        return filteredItems.first { $0.id == selectedID }
    }

    private func moveSelection(by offset: Int) {
        guard !filteredItems.isEmpty else {
            selectedID = nil
            return
        }

        let currentIndex = selectedID.flatMap { id in
            filteredItems.firstIndex { $0.id == id }
        } ?? 0
        let nextIndex = min(max(currentIndex + offset, 0), filteredItems.count - 1)
        selectedID = filteredItems[nextIndex].id
    }

    private func repairSelection() {
        if let selectedID, filteredItems.contains(where: { $0.id == selectedID }) {
            return
        }
        selectedID = filteredItems.first?.id
    }

    private func resetForOpen() {
        searchText = ""
        selectedID = store.items.first?.id
        searchFocused = true
    }

    private func scrollToFirstItem(with proxy: ScrollViewProxy) {
        guard let id = filteredItems.first?.id else {
            return
        }

        DispatchQueue.main.async {
            withAnimation(.easeOut(duration: 0.16)) {
                proxy.scrollTo(id, anchor: .leading)
            }
        }
    }
}

private struct ClipboardCard: View {
    let item: ClipboardItem
    let image: NSImage?
    let isSelected: Bool
    let onSelect: () -> Void
    let onDelete: () -> Void

    private var displayKind: ClipboardCardDisplayKind {
        ClipboardCardDisplayKind(for: item)
    }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label(displayKind.title, systemImage: displayKind.iconName)
                        .labelStyle(.iconOnly)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(isSelected ? .white : displayKind.color)

                    Spacer()
                }

                content

                Spacer(minLength: 0)

                Text(item.createdAt, format: .dateTime.month().day().hour().minute())
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(isSelected ? .white.opacity(0.72) : displayKind.color.opacity(0.82))
            }
            .padding(14)
            .frame(width: 190, height: 176)
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .onTapGesture(perform: onSelect)

            Button(action: onDelete) {
                Image(systemName: "trash")
                    .font(.system(size: 12, weight: .semibold))
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.plain)
            .foregroundStyle(isSelected ? .white.opacity(0.76) : displayKind.color.opacity(0.86))
            .background(.black.opacity(isSelected ? 0.10 : 0.04), in: Circle())
            .padding(10)
            .help("Delete")
        }
        .frame(width: 190, height: 176)
        .background(cardBackground, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(isSelected ? .white.opacity(0.50) : displayKind.color.opacity(0.32), lineWidth: isSelected ? 1.5 : 1)
        )
    }

    @ViewBuilder
    private var content: some View {
        switch item.kind {
        case .text:
            Text(item.preview.isEmpty ? "Text" : item.preview)
                .font(.system(size: 14, weight: .medium))
                .lineLimit(5)
                .foregroundStyle(isSelected ? .white : .primary)
                .frame(maxWidth: .infinity, alignment: .leading)
        case .image:
            if let image {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(maxWidth: .infinity)
                    .frame(height: 96)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            } else {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(displayKind.color.opacity(0.14))
                    .overlay(
                        Image(systemName: "photo")
                            .font(.system(size: 24, weight: .medium))
                            .foregroundStyle(displayKind.color)
                    )
                    .frame(height: 96)
            }
        }
    }

    private var cardBackground: some ShapeStyle {
        if isSelected {
            return AnyShapeStyle(displayKind.color.opacity(0.88))
        }
        return AnyShapeStyle(
            LinearGradient(
                colors: [
                    displayKind.color.opacity(0.18),
                    displayKind.color.opacity(0.08)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
    }
}

private enum ClipboardCardDisplayKind {
    case link
    case image
    case text

    init(for item: ClipboardItem) {
        switch item.kind {
        case .image:
            self = .image
        case .text:
            self = Self.isLink(item.text ?? item.preview) ? .link : .text
        }
    }

    var title: String {
        switch self {
        case .link:
            return "Link"
        case .image:
            return "Image"
        case .text:
            return "Text"
        }
    }

    var iconName: String {
        switch self {
        case .link:
            return "link"
        case .image:
            return "photo"
        case .text:
            return "text.alignleft"
        }
    }

    var color: Color {
        switch self {
        case .link:
            return Color(nsColor: .systemGreen)
        case .image:
            return Color(nsColor: .systemRed)
        case .text:
            return Color(nsColor: .systemBlue)
        }
    }

    var searchAliases: String {
        switch self {
        case .link:
            return "link url website"
        case .image:
            return "image photo picture"
        case .text:
            return "text"
        }
    }

    private static func isLink(_ value: String) -> Bool {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return false
        }

        if let url = URL(string: trimmed), let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme) {
            return true
        }

        guard
            trimmed.rangeOfCharacter(from: .whitespacesAndNewlines) == nil,
            let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
        else {
            return false
        }

        let range = NSRange(trimmed.startIndex..<trimmed.endIndex, in: trimmed)
        guard let match = detector.firstMatch(in: trimmed, options: [], range: range) else {
            return false
        }
        return match.range.location == range.location && match.range.length == range.length
    }
}

private struct LocalKeyMonitor: NSViewRepresentable {
    let handler: (NSEvent) -> Bool

    func makeCoordinator() -> Coordinator {
        Coordinator(handler: handler)
    }

    func makeNSView(context: Context) -> NSView {
        let view = NSView(frame: .zero)
        context.coordinator.view = view
        context.coordinator.install()
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        context.coordinator.handler = handler
        context.coordinator.view = nsView
    }

    static func dismantleNSView(_ nsView: NSView, coordinator: Coordinator) {
        coordinator.uninstall()
    }

    final class Coordinator {
        var handler: (NSEvent) -> Bool
        weak var view: NSView?
        private var monitor: Any?

        init(handler: @escaping (NSEvent) -> Bool) {
            self.handler = handler
        }

        func install() {
            guard monitor == nil else {
                return
            }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                guard
                    let self,
                    let view,
                    event.window === view.window,
                    handler(event)
                else {
                    return event
                }
                return nil
            }
        }

        func uninstall() {
            if let monitor {
                NSEvent.removeMonitor(monitor)
                self.monitor = nil
            }
        }

        deinit {
            uninstall()
        }
    }
}
