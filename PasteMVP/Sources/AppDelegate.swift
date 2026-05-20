import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem?
    private var store: ClipboardStore?
    private var monitor: ClipboardMonitor?
    private var hotKeyManager: HotKeyManager?
    private var panelController: HistoryPanelController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        do {
            let store = try ClipboardStore()
            let monitor = ClipboardMonitor(store: store)
            let panelController = HistoryPanelController(
                store: store,
                onBeforeShow: { [weak monitor] in
                    monitor?.syncNow()
                },
                onSelect: { [weak monitor] item in
                    if store.writeToPasteboard(item) {
                        store.promote(item)
                        monitor?.suppressNextChange()
                    }
                },
                onDelete: { item in
                    store.delete(item)
                }
            )
            let hotKeyManager = HotKeyManager {
                panelController.toggle()
            }

            self.store = store
            self.monitor = monitor
            self.panelController = panelController
            self.hotKeyManager = hotKeyManager

            configureStatusItem()
            monitor.start()
            hotKeyManager.register()
        } catch {
            showStartupError(error)
            NSApp.terminate(nil)
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        monitor?.stop()
        hotKeyManager?.unregister()
    }

    private func configureStatusItem() {
        let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.title = "Paste"
        statusItem.button?.imagePosition = .imageLeading

        let menu = NSMenu()
        menu.addItem(NSMenuItem(title: "Open History", action: #selector(openHistory), keyEquivalent: ""))
        menu.addItem(NSMenuItem(title: "Clear History", action: #selector(clearHistory), keyEquivalent: ""))
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit PasteMVP", action: #selector(quit), keyEquivalent: "q"))
        menu.items.forEach { $0.target = self }
        statusItem.menu = menu

        self.statusItem = statusItem
    }

    @objc private func openHistory() {
        panelController?.show()
    }

    @objc private func clearHistory() {
        store?.clearAll()
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }

    private func showStartupError(_ error: Error) {
        let alert = NSAlert()
        alert.messageText = "PasteMVP could not start"
        alert.informativeText = error.localizedDescription
        alert.alertStyle = .critical
        alert.runModal()
    }
}
