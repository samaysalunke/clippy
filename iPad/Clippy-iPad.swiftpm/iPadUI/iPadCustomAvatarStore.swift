import CoreGraphics
import Foundation
import Observation
#if canImport(UIKit)
import UIKit
#endif

@MainActor
@Observable
final class iPadCustomAvatarStore {
    #if canImport(UIKit)
    private(set) var image: UIImage?
    #endif
    let storageURL: URL

    private let fileManager: FileManager
    private let targetPixelSize: CGFloat = 256

    nonisolated static func defaultStorageURL(fileManager: FileManager = .default) -> URL {
        let base = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support", isDirectory: true)
        return base
            .appendingPathComponent("Clippy", isDirectory: true)
            .appendingPathComponent("custom-avatar.png")
    }

    init(
        storageURL: URL = iPadCustomAvatarStore.defaultStorageURL(),
        fileManager: FileManager = .default
    ) {
        self.storageURL = storageURL
        self.fileManager = fileManager
        load()
    }

    var hasImage: Bool {
        #if canImport(UIKit)
        return image != nil
        #else
        return false
        #endif
    }

    @discardableResult
    func saveImage(data: Data) -> Bool {
        #if canImport(UIKit)
        guard let source = UIImage(data: data),
              source.size.width > 0,
              source.size.height > 0 else {
            return false
        }

        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1.0
        format.opaque = false

        let canvasSize = CGSize(width: targetPixelSize, height: targetPixelSize)
        let renderer = UIGraphicsImageRenderer(size: canvasSize, format: format)
        let rendered = renderer.image { _ in
            let scale = max(targetPixelSize / source.size.width, targetPixelSize / source.size.height)
            let scaledWidth = source.size.width * scale
            let scaledHeight = source.size.height * scale
            let drawRect = CGRect(
                x: (targetPixelSize - scaledWidth) / 2.0,
                y: (targetPixelSize - scaledHeight) / 2.0,
                width: scaledWidth,
                height: scaledHeight
            )
            source.draw(in: drawRect)
        }

        guard let pngData = rendered.pngData() else {
            return false
        }

        do {
            let directory = storageURL.deletingLastPathComponent()
            if !fileManager.fileExists(atPath: directory.path) {
                try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
            }
            try pngData.write(to: storageURL, options: .atomic)
            image = UIImage(data: pngData) ?? rendered
            return true
        } catch {
            return false
        }
        #else
        return false
        #endif
    }

    func removeImage() {
        if fileManager.fileExists(atPath: storageURL.path) {
            try? fileManager.removeItem(at: storageURL)
        }
        #if canImport(UIKit)
        image = nil
        #endif
    }

    private func load() {
        #if canImport(UIKit)
        guard fileManager.fileExists(atPath: storageURL.path),
              let data = try? Data(contentsOf: storageURL),
              let loaded = UIImage(data: data) else {
            image = nil
            return
        }
        image = loaded
        #endif
    }
}
