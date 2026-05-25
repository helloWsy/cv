import AppKit
import Foundation
import UniformTypeIdentifiers

@MainActor
final class ClipboardMonitor {
    private let pasteboard: NSPasteboard
    private let store: ClipboardStore
    private var timer: Timer?
    private var lastChangeCount: Int
    private var suppressedChangeCount: Int?

    init(store: ClipboardStore, pasteboard: NSPasteboard = .general) {
        self.store = store
        self.pasteboard = pasteboard
        lastChangeCount = pasteboard.changeCount
    }

    func start() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.6, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.inspectPasteboardIfNeeded()
            }
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    func suppressNextChange() {
        suppressedChangeCount = pasteboard.changeCount
        lastChangeCount = pasteboard.changeCount
    }

    func syncNow() {
        inspectPasteboardIfNeeded(force: true)
    }

    private func inspectPasteboardIfNeeded(force: Bool = false) {
        let currentChangeCount = pasteboard.changeCount
        guard force || currentChangeCount != lastChangeCount else {
            return
        }

        lastChangeCount = currentChangeCount
        if suppressedChangeCount == currentChangeCount {
            suppressedChangeCount = nil
            return
        }

        if let pngData = imagePNGDataFromPasteboard() {
            store.addImagePNGData(pngData)
            return
        }

        if let text = pasteboard.string(forType: .string) {
            store.addText(text)
            return
        }
    }

    private func imagePNGDataFromPasteboard() -> Data? {
        if let fileImageData = imagePNGDataFromFileURL() {
            return fileImageData
        }

        if hasFileURL {
            return nil
        }

        if let pngData = imagePNGDataFromImageTypes() {
            return pngData
        }

        if
            let image = NSImage(pasteboard: pasteboard),
            let pngData = ImageStorage.pngData(from: image)
        {
            return pngData
        }

        return nil
    }

    private var hasFileURL: Bool {
        pasteboard.string(forType: .fileURL) != nil
    }

    private func imagePNGDataFromFileURL() -> Data? {
        guard
            let fileURLString = pasteboard.string(forType: .fileURL),
            let fileURL = URL(string: fileURLString),
            let fileType = UTType(filenameExtension: fileURL.pathExtension),
            fileType.conforms(to: .image),
            let image = NSImage(contentsOf: fileURL)
        else {
            return nil
        }

        return ImageStorage.pngData(from: image)
    }

    private func imagePNGDataFromImageTypes() -> Data? {
        for type in pasteboard.types ?? [] {
            guard
                let uniformType = UTType(type.rawValue),
                uniformType.conforms(to: .image),
                let data = pasteboard.data(forType: type)
            else {
                continue
            }

            if uniformType == .png {
                return data
            }

            if
                let image = NSImage(data: data),
                let pngData = ImageStorage.pngData(from: image)
            {
                return pngData
            }
        }

        if
            let tiffData = pasteboard.data(forType: .tiff),
            let image = NSImage(data: tiffData),
            let pngData = ImageStorage.pngData(from: image)
        {
            return pngData
        }

        return nil
    }
}
