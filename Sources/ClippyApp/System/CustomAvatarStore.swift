import AppKit
import Foundation
import Observation

@MainActor
@Observable
public final class CustomAvatarStore {
    public private(set) var image: NSImage?
    public let storageURL: URL

    private let fileManager: FileManager
    private let targetPixelSize: Int = 256

    public static func defaultStorageURL(fileManager: FileManager = .default) -> URL {
        let base = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support", isDirectory: true)
        return base
            .appendingPathComponent("Clippy", isDirectory: true)
            .appendingPathComponent("custom-avatar.png")
    }

    public init(
        storageURL: URL = CustomAvatarStore.defaultStorageURL(),
        fileManager: FileManager = .default
    ) {
        self.storageURL = storageURL
        self.fileManager = fileManager
        load()
    }

    public var hasImage: Bool {
        image != nil
    }

    @discardableResult
    public func saveImage(from url: URL) -> Bool {
        guard let source = NSImage(contentsOf: url) else {
            return false
        }
        let sourceSize = source.size
        guard sourceSize.width > 0, sourceSize.height > 0 else {
            return false
        }

        let side = min(sourceSize.width, sourceSize.height)
        let cropRect = NSRect(
            x: (sourceSize.width - side) / 2,
            y: (sourceSize.height - side) / 2,
            width: side,
            height: side
        )

        guard let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: targetPixelSize,
            pixelsHigh: targetPixelSize,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else {
            return false
        }
        bitmap.size = NSSize(width: targetPixelSize, height: targetPixelSize)

        guard let context = NSGraphicsContext(bitmapImageRep: bitmap) else {
            return false
        }

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        context.imageInterpolation = .high
        source.draw(
            in: NSRect(x: 0, y: 0, width: targetPixelSize, height: targetPixelSize),
            from: cropRect,
            operation: .copy,
            fraction: 1.0,
            respectFlipped: true,
            hints: [.interpolation: NSImageInterpolation.high]
        )
        NSGraphicsContext.restoreGraphicsState()

        guard let pngData = bitmap.representation(using: .png, properties: [:]) else {
            return false
        }

        do {
            let dir = storageURL.deletingLastPathComponent()
            if !fileManager.fileExists(atPath: dir.path) {
                try fileManager.createDirectory(at: dir, withIntermediateDirectories: true)
            }
            try pngData.write(to: storageURL, options: .atomic)
            if let loaded = NSImage(data: pngData) {
                loaded.size = NSSize(width: targetPixelSize, height: targetPixelSize)
                image = loaded
            } else {
                let fallback = NSImage(size: NSSize(width: targetPixelSize, height: targetPixelSize))
                fallback.addRepresentation(bitmap)
                image = fallback
            }
            return true
        } catch {
            return false
        }
    }

    public func removeImage() {
        if fileManager.fileExists(atPath: storageURL.path) {
            try? fileManager.removeItem(at: storageURL)
        }
        image = nil
    }

    private func load() {
        guard fileManager.fileExists(atPath: storageURL.path),
              let data = try? Data(contentsOf: storageURL),
              let loaded = NSImage(data: data) else {
            image = nil
            return
        }
        loaded.size = NSSize(width: targetPixelSize, height: targetPixelSize)
        image = loaded
    }
}
