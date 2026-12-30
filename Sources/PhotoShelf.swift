import UIKit
import ImageIO

/// Keeps small copies of the last finished photos, so a photo dump needs no access to the library.
enum PhotoShelf {
    static let limit = 24
    private static let queue = DispatchQueue(label: "haze.shelf", qos: .utility)

    private static var folder: URL? {
        guard let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return nil }
        let f = base.appendingPathComponent("Shelf", isDirectory: true)
        try? FileManager.default.createDirectory(at: f, withIntermediateDirectories: true)
        return f
    }

    /// Returns at once. The copy is made in the background.
    static func add(_ jpg: Data) {
        let stamp = String(format: "%015.0f", Date().timeIntervalSince1970 * 1000)
        queue.async {
            autoreleasepool {
                guard let f = folder, let small = picture(jpg, longest: 1600)?.jpegData(compressionQuality: 0.88) else { return }
                try? small.write(to: f.appendingPathComponent(stamp + "-" + UUID().uuidString + ".jpg"), options: .atomic)
                for old in list().dropFirst(limit) { try? FileManager.default.removeItem(at: old) }
            }
        }
    }

    /// Newest first. Waits for copies still being made, so call it off the main thread.
    static func all() -> [URL] {
        return queue.sync { list() }
    }

    private static func list() -> [URL] {
        guard let f = folder, let files = try? FileManager.default.contentsOfDirectory(at: f, includingPropertiesForKeys: nil) else { return [] }
        return files.filter { $0.pathExtension == "jpg" }.sorted { $0.lastPathComponent > $1.lastPathComponent }
    }

    /// A small decoded picture, the right way up.
    static func picture(_ data: Data, longest: Int) -> UIImage? {
        guard let s = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return picture(s, longest)
    }

    static func picture(_ url: URL, longest: Int) -> UIImage? {
        guard let s = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return picture(s, longest)
    }

    private static func picture(_ s: CGImageSource, _ longest: Int) -> UIImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: longest
        ]
        return CGImageSourceCreateThumbnailAtIndex(s, 0, options as CFDictionary).map { UIImage(cgImage: $0) }
    }

    #if targetEnvironment(simulator)
    static func demo() {
        guard all().isEmpty else { return }
        for i in 0..<8 {
            if let p = Bundle.main.path(forResource: "good\(i)", ofType: "jpg"), let d = FileManager.default.contents(atPath: p) { add(d) }
        }
    }
    #endif
}
