import CoreGraphics
import CoreImage
import Vision

/// Guesses what the camera is looking at, so the right look can be picked.
enum Scene {
    /// Word lists in the same order as Look.all.
    private static let words: [Set<String>] = [
        ["night", "lamp", "light", "lighting", "candle", "lantern", "neon", "flower", "plant", "bouquet", "storefront"],
        ["sky", "crosswalk", "car", "sunset", "street", "building", "cityscape", "people", "person", "adult", "portrait", "road", "tree", "outdoor", "skyscraper"],
        ["train", "bus", "airplane", "window", "vehicle", "subway", "railroad", "station", "windshield"],
        ["food", "tableware", "cup", "plate", "spoon", "dessert", "cake", "cream", "drink", "coffee", "bakery", "restaurant", "bread", "fruit", "cookie", "meal"],
        ["book", "bookshelf", "shelf", "magazine", "library", "document", "newspaper", "toy", "poster", "store"]
    ]

    static func request() -> VNClassifyImageRequest { VNClassifyImageRequest() }

    /// Names and confidence, for the shot director.
    static func labels(from r: VNClassifyImageRequest) -> [String: Double] {
        var out: [String: Double] = [:]
        for o in (r.results as? [VNClassificationObservation]) ?? [] where o.confidence > 0.08 {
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

    /// Index into Look.all, or nil when unsure.
    static func look(from r: VNClassifyImageRequest) -> Int? {
        guard let all = r.results as? [VNClassificationObservation] else { return nil }
        var sums = [Float](repeating: 0, count: words.count)
        for o in all where o.confidence > 0.1 {
            let parts = Set(o.identifier.lowercased().split(separator: "_").map(String.init))
            for i in 0..<words.count where !words[i].isDisjoint(with: parts) { sums[i] += o.confidence }
        }
        guard let top = sums.max(), top > 0.3 else { return nil }
        return sums.firstIndex(of: top)
    }

    /// For a still photo: recognition first, then colour and brightness.
    static func look(for cg: CGImage, median: Double, warmth: Double) -> Int {
        let r = request()
        try? VNImageRequestHandler(cgImage: cg, options: [:]).perform([r])
        if let i = look(from: r) { return i }
        if warmth < -6 { return 1 }
        if median > 120 { return 4 }
        return warmth > 28 ? 3 : 0
    }
}
