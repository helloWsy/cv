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
    @State private var selectedFilter: HistoryFilter = .all
    @State private var focusRegion: FocusRegion = .history
    @State private var previewItem: ClipboardItem?
    @State private var isCreatingTag = false
    @State private var newTagName = ""
    @State private var newTagColor = Color(nsColor: .systemPurple)
    @FocusState private var searchFocused: Bool

    private var filteredItems: [ClipboardItem] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return store.items.filter { item in
            let displayKind = ClipboardCardDisplayKind(for: item)
            switch selectedFilter {
            case .all:
                break
            case .kind(let kind):
                guard displayKind == kind else {
                    return false
                }
            case .tag(let id):
                guard item.customTagID == id else {
                    return false
                }
            }

            guard !query.isEmpty else {
                return true
            }

            switch item.kind {
            case .text:
                let searchableText = (item.text ?? item.preview).lowercased()
                let typeAliases = displayKind.searchAliases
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
            panelShape
                .stroke(.white.opacity(0.16), lineWidth: 1)
        )
        .clipShape(panelShape)
        .background(LocalKeyMonitor { event in
            handleKey(event)
        })
        .popover(item: $previewItem, attachmentAnchor: .rect(.bounds), arrowEdge: .bottom) { item in
            ClipboardPreviewView(
                item: item,
                image: store.image(for: item),
                tag: store.tags.first { $0.id == item.customTagID },
                onClose: {
                    previewItem = nil
                },
                onNavigate: { offset in
                    moveSelection(by: offset)
                }
            )
        }
        .onAppear {
            resetForOpen()
        }
        .onChange(of: presentationState.openGeneration) { _, _ in
            resetForOpen()
        }
        .onChange(of: searchText) { _, _ in
            repairSelection()
        }
        .onChange(of: selectedFilter) { _, _ in
            repairSelection()
        }
        .onChange(of: searchFocused) { _, focused in
            if focused {
                activateToolbar(focusSearch: false)
            }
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
            .frame(width: 360)

            tagFilters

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
                            tags: store.tags,
                            isSelected: focusRegion == .history && item.id == selectedID,
                            onSelect: {
                                selectedID = item.id
                                onSelect(item)
                            },
                            onSetTag: { tag in
                                store.setTag(tag, for: item)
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
                    proxy.scrollTo(id, anchor: .leading)
                }
            }
            .onChange(of: presentationState.openGeneration) { _, _ in
                scrollToFirstItem(with: proxy)
            }
            .onChange(of: searchText) { _, _ in
                scrollToFirstItem(with: proxy)
            }
            .onChange(of: selectedFilter) { _, _ in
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

    private var panelShape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(
            topLeadingRadius: 22,
            bottomLeadingRadius: 0,
            bottomTrailingRadius: 0,
            topTrailingRadius: 22,
            style: .continuous
        )
    }

    private var tagFilters: some View {
        HStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    FilterTagButton(
                        title: "All",
                        iconName: "square.grid.2x2",
                        color: .primary,
                        isSelected: selectedFilter == .all
                    ) {
                        activateToolbar(focusSearch: false)
                        selectedFilter = .all
                    }

                    ForEach(ClipboardCardDisplayKind.allCases, id: \.self) { kind in
                        FilterTagButton(
                            title: kind.title,
                            iconName: kind.iconName,
                            color: kind.color,
                            isSelected: selectedFilter == .kind(kind)
                        ) {
                            activateToolbar(focusSearch: false)
                            selectedFilter = .kind(kind)
                        }
                    }

                    ForEach(store.tags) { tag in
                        FilterTagButton(
                            title: tag.name,
                            iconName: "tag.fill",
                            color: Color(tagHex: tag.colorHex),
                            isSelected: selectedFilter == .tag(tag.id)
                        ) {
                            activateToolbar(focusSearch: false)
                            selectedFilter = .tag(tag.id)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity)

            Button {
                activateToolbar(focusSearch: false)
                isCreatingTag.toggle()
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 14, weight: .bold))
                    .frame(width: 34, height: 34)
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .background(.black.opacity(0.10), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .help("New Tag")
            .popover(isPresented: $isCreatingTag, arrowEdge: .bottom) {
                NewTagEditor(name: $newTagName, color: $newTagColor) {
                    guard store.addTag(name: newTagName, colorHex: newTagColor.tagHex) != nil else {
                        return
                    }
                    newTagName = ""
                    newTagColor = Color(nsColor: .systemPurple)
                    isCreatingTag = false
                }
            }
        }
    }

    private func handleKey(_ event: NSEvent) -> Bool {
        switch event.keyCode {
        case 53:
            if previewItem != nil {
                previewItem = nil
                return true
            }
            onClose()
            return true
        case 49:
            if previewItem != nil {
                previewItem = nil
                return true
            }
            guard focusRegion == .history, let item = selectedItem else {
                return false
            }
            previewItem = item
            return true
        case 126:
            if focusRegion == .history {
                activateToolbar(focusSearch: true)
                return true
            }
            return false
        case 125:
            if focusRegion == .toolbar {
                activateHistory()
                return true
            }
            return false
        case 123:
            guard focusRegion == .history else {
                return false
            }
            moveSelection(by: -1)
            return true
        case 124:
            guard focusRegion == .history else {
                return false
            }
            moveSelection(by: 1)
            return true
        case 36, 76:
            if focusRegion == .history, let item = selectedItem {
                onSelect(item)
                return true
            }
            return false
        case 8:
            guard focusRegion == .history, event.modifierFlags.contains(.command), let item = selectedItem else {
                return false
            }
            onSelect(item)
            return true
        case 51, 117:
            if focusRegion == .history, let item = selectedItem {
                onDelete(item)
                return true
            }
            return false
        default:
            return false
        }
    }

    private var selectedItem: ClipboardItem? {
        guard focusRegion == .history, let selectedID else {
            return nil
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
        let nextItem = filteredItems[nextIndex]
        selectedID = nextItem.id
        if previewItem != nil {
            previewItem = nextItem
        }
    }

    private func repairSelection() {
        guard focusRegion == .history else {
            selectedID = nil
            return
        }
        if let selectedID, filteredItems.contains(where: { $0.id == selectedID }) {
            return
        }
        selectedID = filteredItems.first?.id
    }

    private func resetForOpen() {
        searchText = ""
        selectedFilter = .all
        previewItem = nil
        focusRegion = .history
        selectedID = store.items.first?.id
        searchFocused = false
    }

    private func activateToolbar(focusSearch: Bool) {
        focusRegion = .toolbar
        selectedID = nil
        if focusSearch {
            searchFocused = true
        }
    }

    private func activateHistory() {
        guard !filteredItems.isEmpty else {
            return
        }
        focusRegion = .history
        searchFocused = false
        selectedID = filteredItems.first?.id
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

private enum HistoryFilter: Hashable {
    case all
    case kind(ClipboardCardDisplayKind)
    case tag(UUID)
}

private enum FocusRegion {
    case toolbar
    case history
}

private struct FilterTagButton: View {
    let title: String
    let iconName: String
    let color: Color
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: iconName)
                .lineLimit(1)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(isSelected ? .white : color)
                .padding(.horizontal, 12)
                .frame(height: 34)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(isSelected ? color.opacity(0.88) : color.opacity(0.12))
                )
        }
        .buttonStyle(.plain)
        .help("Filter \(title)")
    }
}

private struct ClipboardPreviewView: View {
    let item: ClipboardItem
    let image: NSImage?
    let tag: ClipboardTag?
    let onClose: () -> Void
    let onNavigate: (Int) -> Void

    private var displayKind: ClipboardCardDisplayKind {
        ClipboardCardDisplayKind(for: item)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Label(displayKind.title, systemImage: displayKind.iconName)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(displayKind.color)

                if let tag {
                    Text(tag.name)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color(tagHex: tag.colorHex))
                        .padding(.horizontal, 8)
                        .frame(height: 22)
                        .background(Color(tagHex: tag.colorHex).opacity(0.12), in: Capsule())
                }

                Spacer()

                Text(item.createdAt, format: .dateTime.month().day().hour().minute())
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)

                Button {
                    onClose()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .bold))
                        .frame(width: 30, height: 30)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .keyboardShortcut(.cancelAction)
            }
            .padding(.horizontal, 20)
            .frame(height: 54)
            .background(.black.opacity(0.06))

            previewContent
                .padding(22)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(minWidth: 680, idealWidth: 760, minHeight: 500, idealHeight: 560)
        .background(.regularMaterial)
        .background(LocalKeyMonitor { event in
            switch event.keyCode {
            case 49, 53:
                onClose()
                return true
            case 123:
                onNavigate(-1)
                return true
            case 124:
                onNavigate(1)
                return true
            default:
                return false
            }
        })
    }

    @ViewBuilder
    private var previewContent: some View {
        switch item.kind {
        case .text:
            ScrollView {
                Text(item.text ?? item.preview)
                    .font(.system(size: 17))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
            }
            .padding(20)
            .background(.black.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        case .image:
            if let image {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ContentUnavailableView("Image unavailable", systemImage: "photo")
            }
        }
    }
}

private struct NewTagEditor: View {
    @Binding var name: String
    @Binding var color: Color
    let onCreate: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("New Tag")
                .font(.system(size: 15, weight: .semibold))

            TextField("Tag name", text: $name)
                .textFieldStyle(.roundedBorder)
                .frame(width: 220)

            ColorPicker("Color", selection: $color, supportsOpacity: false)
                .font(.system(size: 13, weight: .medium))

            HStack {
                Spacer()
                Button("Create", action: onCreate)
                    .keyboardShortcut(.defaultAction)
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(16)
        .frame(width: 252)
    }
}

private struct ClipboardCard: View {
    let item: ClipboardItem
    let image: NSImage?
    let tags: [ClipboardTag]
    let isSelected: Bool
    let onSelect: () -> Void
    let onSetTag: (ClipboardTag?) -> Void
    let onDelete: () -> Void

    private var displayKind: ClipboardCardDisplayKind {
        ClipboardCardDisplayKind(for: item)
    }

    private var assignedTag: ClipboardTag? {
        tags.first { $0.id == item.customTagID }
    }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label(displayKind.title, systemImage: displayKind.iconName)
                        .labelStyle(.iconOnly)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(isSelected ? .white : displayKind.color)

                    if let assignedTag {
                        Text(assignedTag.name)
                            .font(.system(size: 10, weight: .semibold))
                            .lineLimit(1)
                            .foregroundStyle(isSelected ? .white : Color(tagHex: assignedTag.colorHex))
                            .padding(.horizontal, 6)
                            .frame(height: 18)
                            .background(
                                Color(tagHex: assignedTag.colorHex).opacity(isSelected ? 0.24 : 0.13),
                                in: Capsule()
                            )
                    }

                    Spacer()
                }
                .padding(.trailing, 62)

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

            HStack(spacing: 4) {
                Menu {
                    ForEach(tags) { tag in
                        Button {
                            onSetTag(tag)
                        } label: {
                            Label(tag.name, systemImage: item.customTagID == tag.id ? "checkmark" : "tag")
                        }
                    }

                    if tags.isEmpty {
                        Text("No custom tags")
                    }

                    if item.customTagID != nil {
                        Divider()
                        Button("Remove Tag") {
                            onSetTag(nil)
                        }
                    }
                } label: {
                    Image(systemName: item.customTagID == nil ? "tag" : "tag.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .frame(width: 28, height: 28)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .foregroundStyle(isSelected ? .white.opacity(0.76) : displayKind.color.opacity(0.86))
                .background(.black.opacity(isSelected ? 0.10 : 0.04), in: Circle())
                .help("Assign Tag")

                Button(action: onDelete) {
                    Image(systemName: "trash")
                        .font(.system(size: 12, weight: .semibold))
                        .frame(width: 28, height: 28)
                }
                .buttonStyle(.plain)
                .foregroundStyle(isSelected ? .white.opacity(0.76) : displayKind.color.opacity(0.86))
                .background(.black.opacity(isSelected ? 0.10 : 0.04), in: Circle())
                .help("Delete")
            }
            .padding(10)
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
                GeometryReader { proxy in
                    Image(nsImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: proxy.size.width, height: proxy.size.height)
                        .clipped()
                }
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

private enum ClipboardCardDisplayKind: CaseIterable, Hashable {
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

private extension Color {
    init(tagHex: String) {
        let normalized = tagHex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var value: UInt64 = 0
        Scanner(string: normalized).scanHexInt64(&value)
        guard normalized.count == 6 else {
            self = .gray
            return
        }

        self.init(
            red: Double((value >> 16) & 0xff) / 255,
            green: Double((value >> 8) & 0xff) / 255,
            blue: Double(value & 0xff) / 255
        )
    }

    var tagHex: String {
        guard let color = NSColor(self).usingColorSpace(.sRGB) else {
            return "#8E8E93"
        }

        return String(
            format: "#%02X%02X%02X",
            Int(round(color.redComponent * 255)),
            Int(round(color.greenComponent * 255)),
            Int(round(color.blueComponent * 255))
        )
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
