import AppKit
import SwiftUI

@MainActor
final class HistoryPanelController {
    private let store: ClipboardStore
    private let presentationState = PanelPresentationState()
    private let onBeforeShow: () -> Void
    private let onSelect: (ClipboardItem) -> Void
    private let onDelete: (ClipboardItem) -> Void
    private let panelHeight: CGFloat = 292
    private let slideDuration: TimeInterval = 0.22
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
        onBeforeShow()
        store.fetchItems()
        NSApp.activate(ignoringOtherApps: true)

        guard let visibleFrame = panelFrame() else {
            panel.makeKeyAndOrderFront(nil)
            restoreDefaultSelection()
            return
        }

        var hiddenFrame = visibleFrame
        hiddenFrame.origin.y -= visibleFrame.height
        panel.setFrame(hiddenFrame, display: false)
        panel.makeKeyAndOrderFront(nil)
        restoreDefaultSelection()

        NSAnimationContext.runAnimationGroup { context in
            context.duration = slideDuration
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().setFrame(visibleFrame, display: true)
        }
    }

    private func restoreDefaultSelection() {
        DispatchQueue.main.async { [weak self] in
            guard let self else {
                return
            }
            self.panel.makeFirstResponder(nil)
            self.presentationState.prepareForOpen()
        }
    }

    func close() {
        guard panel.isVisible else {
            return
        }

        var hiddenFrame = panel.frame
        hiddenFrame.origin.y -= hiddenFrame.height
        NSAnimationContext.runAnimationGroup { context in
            context.duration = slideDuration
            context.timingFunction = CAMediaTimingFunction(name: .easeIn)
            panel.animator().setFrame(hiddenFrame, display: true)
        } completionHandler: { [weak self] in
            Task { @MainActor in
                self?.panel.orderOut(nil)
            }
        }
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
        panel.hasShadow = false
        panel.contentView = NSHostingView(rootView: contentView)
        return panel
    }

    private func panelFrame() -> NSRect? {
        let mouseLocation = NSEvent.mouseLocation
        let targetScreen = NSScreen.screens.first { NSMouseInRect(mouseLocation, $0.frame, false) }
            ?? NSScreen.main
            ?? NSScreen.screens.first

        guard let screen = targetScreen else {
            return nil
        }

        let screenFrame = screen.frame
        return NSRect(
            x: screenFrame.minX,
            y: screenFrame.minY,
            width: screenFrame.width,
            height: panelHeight
        )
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
