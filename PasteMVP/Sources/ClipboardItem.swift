import Foundation
import SwiftData

enum ClipboardKind: String, Codable, CaseIterable {
    case text
    case image
}

@Model
final class ClipboardItem {
    @Attribute(.unique) var id: UUID
    var kindRawValue: String
    var text: String?
    var imageFilename: String?
    var contentHash: String
    var createdAt: Date
    var preview: String

    var kind: ClipboardKind {
        ClipboardKind(rawValue: kindRawValue) ?? .text
    }

    init(
        id: UUID = UUID(),
        kind: ClipboardKind,
        text: String? = nil,
        imageFilename: String? = nil,
        contentHash: String,
        createdAt: Date = Date(),
        preview: String
    ) {
        self.id = id
        self.kindRawValue = kind.rawValue
        self.text = text
        self.imageFilename = imageFilename
        self.contentHash = contentHash
        self.createdAt = createdAt
        self.preview = preview
    }
}
