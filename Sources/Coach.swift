import CoreGraphics
import Foundation

/// The small brightness grid that the shot director reads.
enum Coach {
    static let cols = 48
    static let rows = 64

    /// Small luma grid and average warmth of a still picture.
    static func sample(_ cg: CGImage) -> (luma: [Double], warmth: Double) {
        var px = [UInt8](repeating: 0, count: cols * rows * 4)
        px.withUnsafeMutableBytes { raw in
            let c = CGContext(data: raw.baseAddress, width: cols, height: rows, bitsPerComponent: 8, bytesPerRow: cols * 4,
                              space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
            c?.interpolationQuality = .high
            c?.draw(cg, in: CGRect(x: 0, y: 0, width: cols, height: rows))
        }
        var warmth = 0.0
        let luma = (0..<(cols * rows)).map { i -> Double in
            let r = Double(px[i * 4]), g = Double(px[i * 4 + 1]), b = Double(px[i * 4 + 2])
            warmth += r - b
            return 0.3 * r + 0.59 * g + 0.11 * b
        }
        return (luma, warmth / Double(cols * rows))
    }
}
