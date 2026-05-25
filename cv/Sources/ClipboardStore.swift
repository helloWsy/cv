import AppKit
import Foundation
import SwiftData

@MainActor
final class ClipboardStore: ObservableObject {
    @Published private(set) var items: [ClipboardItem] = []
    @Published private(set) var tags: [ClipboardTag] = []

    let container: ModelContainer
    let context: ModelContext
    let imageStorage: ImageStorage

    init() throws {
        let schema = Schema([ClipboardItem.self, ClipboardTag.self])
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)
        container = try ModelContainer(for: schema, configurations: [configuration])
        context = ModelContext(container)
        imageStorage = try ImageStorage()
        fetchItems()
        fetchTags()
    }

    func fetchItems() {
        let descriptor = FetchDescriptor<ClipboardItem>(
            sortBy: [SortDescriptor(\.createdAt, order: .reverse)]
        )
        items = (try? context.fetch(descriptor)) ?? []
    }

    func fetchTags() {
        let descriptor = FetchDescriptor<ClipboardTag>(
            sortBy: [SortDescriptor(\.createdAt, order: .forward)]
        )
        tags = (try? context.fetch(descriptor)) ?? []
    }

    @discardableResult
    func addTag(name: String, colorHex: String) -> ClipboardTag? {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else {
            return nil
        }

        if let existingTag = tags.first(where: {
            $0.name.compare(trimmedName, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
        }) {
            existingTag.colorHex = colorHex
            saveAndRefresh()
            return existingTag
        }

        let tag = ClipboardTag(name: String(trimmedName.prefix(24)), colorHex: colorHex)
        context.insert(tag)
        saveAndRefresh()
        return tag
    }

    func setTag(_ tag: ClipboardTag?, for item: ClipboardItem) {
        item.customTagID = tag?.id
        saveAndRefresh()
    }

    func addText(_ text: String) {
        let trimmedPreview = text
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedPreview.isEmpty else {
            return
        }

        let hash = Hashing.sha256Hex(text)
        if let existingItem = existingItem(withHash: hash) {
            existingItem.kindRawValue = ClipboardKind.text.rawValue
            existingItem.text = text
            existingItem.imageFilename = nil
            existingItem.preview = String(trimmedPreview.prefix(240))
            promote(existingItem)
            return
        }

        let item = ClipboardItem(
            kind: .text,
            text: text,
            contentHash: hash,
            preview: String(trimmedPreview.prefix(240))
        )
        context.insert(item)
        saveAndRefresh()
    }

    func addImagePNGData(_ data: Data) {
        let hash = Hashing.sha256Hex(data)

        do {
            let filename = try imageStorage.savePNGData(data, hash: hash)
            if let existingItem = existingItem(withHash: hash) {
                existingItem.kindRawValue = ClipboardKind.image.rawValue
                existingItem.text = nil
                existingItem.imageFilename = filename
                existingItem.preview = "Image copied \(Date.now.formatted(date: .abbreviated, time: .shortened))"
                promote(existingItem)
                return
            }

            let item = ClipboardItem(
                kind: .image,
                imageFilename: filename,
                contentHash: hash,
                preview: "Image copied \(Date.now.formatted(date: .abbreviated, time: .shortened))"
            )
            context.insert(item)
            saveAndRefresh()
        } catch {
            NSLog("cv failed to persist copied image: \(error.localizedDescription)")
        }
    }

    func promote(_ item: ClipboardItem) {
        item.createdAt = Date()
        removeDuplicateRows(matching: item.contentHash, keeping: item)
        saveAndRefresh()
    }

    func delete(_ item: ClipboardItem) {
        if item.kind == .image {
            imageStorage.deleteImage(named: item.imageFilename)
        }
        context.delete(item)
        saveAndRefresh()
    }

    func clearAll() {
        for item in items {
            context.delete(item)
        }
        imageStorage.removeAllImages()
        saveAndRefresh()
    }

    @discardableResult
    func writeToPasteboard(_ item: ClipboardItem) -> Bool {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()

        switch item.kind {
        case .text:
            if let text = item.text {
                pasteboard.setString(text, forType: .string)
                return true
            }
        case .image:
            guard
                let image = imageStorage.image(for: item.imageFilename),
                let pngData = ImageStorage.pngData(from: image)
            else {
                return false
            }
            pasteboard.writeObjects([image])
            pasteboard.setData(pngData, forType: .png)
            return true
        }
        return false
    }

    func image(for item: ClipboardItem) -> NSImage? {
        imageStorage.image(for: item.imageFilename)
    }

    private func saveAndRefresh() {
        do {
            try context.save()
        } catch {
            NSLog("cv failed to save clipboard history: \(error.localizedDescription)")
        }
        fetchItems()
        fetchTags()
    }

    private func existingItem(withHash hash: String) -> ClipboardItem? {
        items.first { $0.contentHash == hash }
    }

    private func removeDuplicateRows(matching hash: String, keeping keptItem: ClipboardItem) {
        for duplicate in items where duplicate.contentHash == hash && duplicate.id != keptItem.id {
            context.delete(duplicate)
        }
    }
}
