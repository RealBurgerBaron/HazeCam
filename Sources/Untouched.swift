import CoreImage
import Foundation
import ImageIO

/// Develops the sensor's own data, without the sharpening, smoothing and merging that iPhones add to photos.
enum Untouched {
    private static let context = CIContext(options: [.cacheIntermediates: false])

    /// A clean JPEG from the raw file, or nil when it does not match the phone's own picture of the same moment.
    static func develop(raw: Data, like jpeg: Data) -> Data? {
        guard let own = CIImage(data: jpeg, options: [.applyOrientationProperty: true]),
              let filter = CIFilter(imageData: raw, options: nil) else { return nil }
        func set(_ option: CIRAWFilterOption, _ value: Any) {
            if filter.inputKeys.contains(option.rawValue) { filter.setValue(value, forKey: option.rawValue) }
        }
        set(.enableSharpening, false)
        set(.noiseReductionSharpnessAmount, 0)
        set(.luminanceNoiseReductionAmount, 0.1)  // Only the worst speckles
        set(.colorNoiseReductionAmount, 0.5)
        guard let full = filter.outputImage, !full.extent.isInfinite, full.extent.width > 100 else { return nil }
        let k = min(1, 3000 / max(full.extent.width, full.extent.height))
        guard let turned = fit(full.transformed(by: CGAffineTransform(scaleX: k, y: k), highQualityDownsample: true), like: own),
              let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        var notes = own.properties
        notes[kCGImagePropertyOrientation as String] = 1
        let key = CIImageRepresentationOption(rawValue: kCGImageDestinationLossyCompressionQuality as String)
        return context.jpegRepresentation(of: turned.settingProperties(notes), colorSpace: space, options: [key: 0.95])
    }

    /// The middle of the picture, as large as the zoom showed it.
    static func crop(_ data: Data, zoom: CGFloat, slow: Bool = false) -> Data? {
        guard zoom > 1, let img = CIImage(data: data, options: [.applyOrientationProperty: true]),
              let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        let e = img.extent
        let w = floor(e.width / zoom), h = floor(e.height / zoom)
        let part = img.cropped(to: CGRect(x: floor(e.midX - w / 2), y: floor(e.midY - h / 2), width: w, height: h))
        var notes = img.properties
        notes[kCGImagePropertyOrientation as String] = 1
        let key = CIImageRepresentationOption(rawValue: kCGImageDestinationLossyCompressionQuality as String)
        // The processor does this job even when the app is in the background
        let ctx = slow ? CIContext(options: [.useSoftwareRenderer: true]) : context
        return ctx.jpegRepresentation(of: part.settingProperties(notes), colorSpace: space, options: [key: 0.95])
    }

    /// Turns the picture the way `own` stands. Nil when they do not show the same thing at about the same brightness.
    static func fit(_ image: CIImage, like own: CIImage) -> CIImage? {
        guard let goal = grid(own) else { return nil }
        let tall = own.extent.height > own.extent.width
        var best: (CIImage, Double, [Double])?
        for way in [CGImagePropertyOrientation.up, .right, .down, .left] {
            let t = image.oriented(way)
            guard (t.extent.height > t.extent.width) == tall, let g = grid(t) else { continue }
            let c = match(g, goal)
            if c > (best?.1 ?? 0) { best = (t, c, g) }
        }
        guard let (picture, sure, g) = best, sure > 0.8 else { return nil }
        let ratio = (g.reduce(0, +) + 1) / (goal.reduce(0, +) + 1)
        return ratio > 0.55 && ratio < 1.8 ? picture : nil
    }

    /// Brightness on a 16 x 16 grid.
    private static func grid(_ i: CIImage) -> [Double]? {
        let e = i.extent
        guard e.width > 16, e.height > 16, let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        let small = i.transformed(by: CGAffineTransform(translationX: -e.minX, y: -e.minY))
            .transformed(by: CGAffineTransform(scaleX: 16 / e.width, y: 16 / e.height), highQualityDownsample: true)
        var bytes = [UInt8](repeating: 0, count: 16 * 16 * 4)
        context.render(small, toBitmap: &bytes, rowBytes: 64, bounds: CGRect(x: 0, y: 0, width: 16, height: 16), format: .RGBA8, colorSpace: space)
        return (0..<256).map { 0.3 * Double(bytes[$0 * 4]) + 0.59 * Double(bytes[$0 * 4 + 1]) + 0.11 * Double(bytes[$0 * 4 + 2]) }
    }

    private static func match(_ a: [Double], _ b: [Double]) -> Double {
        let ma = a.reduce(0, +) / Double(a.count), mb = b.reduce(0, +) / Double(b.count)
        var ab = 0.0, aa = 0.0, bb = 0.0
        for i in a.indices {
            ab += (a[i] - ma) * (b[i] - mb)
            aa += (a[i] - ma) * (a[i] - ma)
            bb += (b[i] - mb) * (b[i] - mb)
        }
        // A nearly even picture, such as a plain wall, looks the same any way up
        if aa < 400 && bb < 400 { return 0.81 }
        return ab / max(1, (aa * bb).squareRoot())
    }
}
