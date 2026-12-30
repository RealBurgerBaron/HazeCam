import CoreGraphics
import CoreImage
import ImageIO
import Vision

/// Guesses what the camera is looking at, so the right look can be picked.
enum Scene {
    static func request() -> VNClassifyImageRequest {
        let r = VNClassifyImageRequest()
        r.revision = VNClassifyImageRequestRevision1  // The names below are from this one
        return r
    }

    /// Names and confidence, for the shot director.
    static func labels(from r: VNClassifyImageRequest) -> [String: Double] {
        var out: [String: Double] = [:]
        for o in (r.results as? [VNClassificationObservation]) ?? [] where o.confidence > 0.05 {
            out[o.identifier.lowercased()] = Double(o.confidence)
        }
        return out
    }

    /// For a saved photo: the look that suits it, as an index into Look.all.
    static func look(for cg: CGImage, data: Data, luma: [Double], warmth: Double) -> Int {
        let r = request()
        let face = VNDetectFaceRectanglesRequest()
        try? VNImageRequestHandler(cgImage: cg, options: [:]).perform([r, face])
        var s = AutoLook.Sight()
        s.labels = labels(from: r)
        s.warmth = warmth
        s.middle = luma.sorted()[luma.count / 2]
        s.glare = Double(luma.filter { $0 > 235 }.count) / Double(luma.count)
        s.light = light(in: data) ?? (s.middle < 60 ? 20 : s.middle < 100 ? 5 : 0.3)
        let person = ((face.results as [Any]?)?.count ?? 0) > 0 || ["people", "adult", "child"].contains { (s.labels[$0] ?? 0) > 0.4 }
        let name = AutoLook.choose(s, Plan(recipe: Recipe.of(person ? .halfBody : kind(s.labels)), head: person ? .zero : nil))
        return Look.all.firstIndex { $0.name == name } ?? 0
    }

    private static func kind(_ labels: [String: Double]) -> ShotKind {
        let best = Evidence.fit(labels).max { $0.value < $1.value }
        return best.map { $0.value > 0.35 ? $0.key : .street } ?? .street
    }

    /// Exposure seconds times ISO from the camera's own notes in the file.
    private static func light(in data: Data) -> Double? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let all = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let exif = all[kCGImagePropertyExifDictionary] as? [CFString: Any],
              let time = exif[kCGImagePropertyExifExposureTime] as? Double,
              let iso = (exif[kCGImagePropertyExifISOSpeedRatings] as? [NSNumber])?.first else { return nil }
        return time * iso.doubleValue
    }
}
