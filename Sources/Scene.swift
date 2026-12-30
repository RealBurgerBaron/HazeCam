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

    /// Things worth naming out loud. Vision's word, then ours.
    private static let names: [String: String] = [
        "palm_tree": "palm tree", "tree": "tree", "flower": "flowers", "bouquet": "flowers", "plant": "plant", "lamp": "lamp",
        "streetlight": "street light", "lantern": "lantern", "candle": "candle", "chandelier": "chandelier", "sign": "sign", "street_sign": "sign",
        "car": "car", "motorcycle": "motorbike", "bicycle": "bike", "train": "train", "bus": "bus", "boat": "boat", "airplane": "plane",
        "building": "building", "skyscraper": "tower", "tower": "tower", "bridge": "bridge", "door": "door", "window": "window", "mirror": "mirror",
        "stairs": "stairs", "statue": "statue", "clock": "clock", "fountain": "fountain", "moon": "moon", "sun": "sun", "cloud": "clouds", "cat": "cat", "dog": "dog",
        "cake": "cake", "dessert": "dessert", "ice_cream": "ice cream", "coffee": "coffee", "cup": "cup", "drink": "drink", "fruit": "fruit",
        "book": "book", "bookshelf": "books", "storefront": "shop", "umbrella": "umbrella"
    ]

    /// A plain name for one thing in the picture, or nil when unsure.
    static func name(from r: VNClassifyImageRequest) -> String? {
        var best: (String, Float)?
        for o in (r.results as? [VNClassificationObservation]) ?? [] where o.confidence > 0.3 {
            guard let n = names[o.identifier.lowercased()] else { continue }
            if o.confidence > (best?.1 ?? 0) { best = (n, o.confidence) }
        }
        return best?.0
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
        let person = ((face.results as [Any]?)?.count ?? 0) > 0 || sure(s.labels, ["people", "person", "adult", "portrait"])
        let name = AutoLook.choose(s, Plan(recipe: Recipe.of(person ? .halfBody : kind(s.labels)), head: person ? .zero : nil))
        return Look.all.firstIndex { $0.name == name } ?? 0
    }

    private static func sure(_ labels: [String: Double], _ words: [String]) -> Bool {
        labels.contains { $0.value > 0.4 && words.contains($0.key) }
    }

    private static func kind(_ labels: [String: Double]) -> ShotKind {
        let table: [(ShotKind, [String])] = [
            (.treat, ["food", "dessert", "cake", "drink", "coffee", "bread", "fruit", "cookie", "meal", "ice_cream"]),
            (.shopWindow, ["storefront", "flower", "bouquet", "shop"]),
            (.sign, ["sign", "neon"]),
            (.shelves, ["book", "bookshelf", "shelf", "magazine"]),
            (.trainWindow, ["train", "bus", "subway", "airplane"]),
            (.corridor, ["corridor", "hallway", "tunnel"]),
            (.mirror, ["mirror"]),
            (.view, ["forest", "waterfall", "cliff", "mountain", "ocean", "lake", "beach", "river"])
        ]
        for (kind, words) in table where sure(labels, words) { return kind }
        return .street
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
