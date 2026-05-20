import AppKit
import Foundation

final class ImageStorage {
    private let fileManager: FileManager
    let imageDirectory: URL

    init(fileManager: FileManager = .default) throws {
        self.fileManager = fileManager
        let baseDirectory = try fileManager.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        let appDirectory = baseDirectory.appendingPathComponent("PasteMVP", isDirectory: true)
        imageDirectory = appDirectory.appendingPathComponent("Images", isDirectory: true)
        try fileManager.createDirectory(at: imageDirectory, withIntermediateDirectories: true)
    }

    func savePNGData(_ data: Data, hash: String) throws -> String {
        let filename = "\(hash).png"
        let url = imageDirectory.appendingPathComponent(filename)
        if !fileManager.fileExists(atPath: url.path) {
            try data.write(to: url, options: .atomic)
        }
        return filename
    }

    func imageURL(for filename: String) -> URL {
        imageDirectory.appendingPathComponent(filename)
    }

    func image(for filename: String?) -> NSImage? {
        guard let filename else {
            return nil
        }
        return NSImage(contentsOf: imageURL(for: filename))
    }

    func deleteImage(named filename: String?) {
        guard let filename else {
            return
        }
        try? fileManager.removeItem(at: imageURL(for: filename))
    }

    func removeAllImages() {
        guard let filenames = try? fileManager.contentsOfDirectory(atPath: imageDirectory.path) else {
            return
        }
        for filename in filenames {
            try? fileManager.removeItem(at: imageDirectory.appendingPathComponent(filename))
        }
    }

    static func pngData(from image: NSImage) -> Data? {
        var proposedRect = NSRect(origin: .zero, size: image.size)
        if let cgImage = image.cgImage(forProposedRect: &proposedRect, context: nil, hints: nil) {
            let bitmap = NSBitmapImageRep(cgImage: cgImage)
            bitmap.size = image.size
            if let data = bitmap.representation(using: .png, properties: [:]) {
                return data
            }
        }

        guard
            let tiffData = image.tiffRepresentation,
            let bitmap = NSBitmapImageRep(data: tiffData)
        else {
            return nil
        }
        return bitmap.representation(using: .png, properties: [:])
    }
}
