import AppKit
import SwiftUI

@MainActor
final class HistoryPanelController {
    private let store: ClipboardStore
    private let presentationState = PanelPresentationState()
    private let onBeforeShow: () -> Void
    private let onSelect: (ClipboardItem) -> Void
    private let onDelete: (ClipboardItem) -> Void
    private lazy var panel: NSPanel = makePanel()

    init(
        store: ClipboardStore,
        onBeforeShow: @escaping () -> Void = {},
        onSelect: @escaping (ClipboardItem) -> Void,
        onDelete: @escaping (ClipboardItem) -> Void
    ) {
        self.store = store
        self.onBeforeShow = onBeforeShow
        self.onSelect = onSelect
        self.onDelete = onDelete
    }

    func toggle() {
        if panel.isVisible {
            close()
        } else {
            show()
        }
    }

    func show() {
        positionPanel()
        onBeforeShow()
        store.fetchItems()
        presentationState.prepareForOpen()
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
    }

    func close() {
        panel.orderOut(nil)
    }

    private func makePanel() -> NSPanel {
        let contentView = ClipboardHistoryView(
            store: store,
            presentationState: presentationState,
            onSelect: { [weak self] item in
                self?.onSelect(item)
                self?.close()
            },
            onDelete: { [weak self] item in
                self?.onDelete(item)
            },
            onClose: { [weak self] in
                self?.close()
            }
        )

        let panel = HistoryPanel(
            contentRect: NSRect(x: 0, y: 0, width: 980, height: 280),
            styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.isMovableByWindowBackground = false
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.contentView = NSHostingView(rootView: contentView)
        return panel
    }

    private func positionPanel() {
        let mouseLocation = NSEvent.mouseLocation
        let targetScreen = NSScreen.screens.first { NSMouseInRect(mouseLocation, $0.frame, false) }
            ?? NSScreen.main
            ?? NSScreen.screens.first

        guard let screen = targetScreen else {
            return
        }

        let visibleFrame = screen.visibleFrame
        let width = min(1080, max(720, visibleFrame.width - 96))
        let height: CGFloat = 292
        let x = visibleFrame.midX - width / 2
        let y = visibleFrame.minY + 34
        panel.setFrame(NSRect(x: x, y: y, width: width, height: height), display: true)
    }
}

@MainActor
final class PanelPresentationState: ObservableObject {
    @Published private(set) var openGeneration = 0

    func prepareForOpen() {
        openGeneration += 1
    }
}

private final class HistoryPanel: NSPanel {
    override var canBecomeKey: Bool {
        true
    }

    override var canBecomeMain: Bool {
        true
    }
}
