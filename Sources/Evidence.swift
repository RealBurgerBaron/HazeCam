import CoreGraphics
import Foundation

/// Turns names from the camera into a choice of shot. Label names are Vision's own (revision 1, the iOS 13 list);
/// object names are those of the bundled detector, which uses the older COCO spelling for some.
enum Evidence {
    /// How much each label says about a shot. The strongest one counts.
    private static let words: [ShotKind: [String: Double]] = [
        .treat: ["food": 1, "dessert": 1, "baked_goods": 0.95, "coffee": 1, "tea_drink": 0.9, "drink": 0.85, "plate": 0.85, "bowl": 0.85,
                 "cup": 0.85, "mug": 0.85, "drinking_glass": 0.7, "tableware": 0.75],
        .sign: ["billboards": 1, "street_sign": 1, "sign": 0.8, "scoreboard": 0.9, "traffic_light": 0.6, "banner": 0.5, "night_sky": 0.3],
        .shopWindow: ["storefront": 1, "restaurant": 0.9, "interior_shop": 0.85],
        .trainWindow: ["train_real": 1, "train": 1, "streetcar": 1, "tramway": 1, "monorail": 1, "bus": 0.9, "railroad": 0.6, "seat": 1.2],
        .corridor: ["tunnel": 1, "elevator": 0.9],
        .mirror: ["camera": 0.95],
        .vending: ["refrigerator": 1, "atm": 1.5, "keypad": 1.5, "payphone": 1.2, "soda": 1],
        .lantern: ["lamppost": 1, "lantern": 1.2, "lamp": 0.9, "chandelier": 0.95, "candle": 1, "light": 0.75, "light_bulb": 0.6, "spotlight": 0.9,
                  "balloon_hotair": 0.7, "balloon": 0.7],
        .detail: ["statue": 1, "cat": 1, "dog": 1, "bird": 0.9, "animal": 0.9, "bicycle": 1, "motorcycle": 1, "scooter": 0.9, "car": 0.7, "flower": 0.9,
                  "umbrella": 0.8, "clock": 0.9, "decorative_plant": 0.75, "toy": 0.8, "figurine": 0.9, "stuffed_animals": 0.9, "shoes": 0.8, "fountain": 0.8, "wheel": 0.8, "vase": 0.8],
        .shelves: ["bookshelf": 1, "library": 1, "book": 0.9, "magazine": 0.9],
        .station: ["train_station": 1, "airport": 1, "escalator": 0.9],
        .street: ["alley": 0.95, "cityscape": 0.8, "skyscraper": 0.7, "building": 0.62, "street": 0.65, "road": 0.6, "sidewalk": 0.6, "apartment": 0.5, "road_other": 0.6, "outdoor": 0.35, "sky": 0.3],
        .view: ["waterfall": 1.1, "forest": 1, "jungle": 1, "mountain": 1, "canyon": 1, "cliff": 1, "cave": 0.9, "river": 1, "creek": 1, "lake": 0.95,
                "ocean": 1, "beach": 1, "shore": 0.9, "water_body": 0.85, "hill": 0.9, "vegetation": 0.8, "snow": 0.7, "rocks": 0.7, "tree": 0.6,
                "plant": 0.55, "foliage": 0.75, "grass": 0.6, "sunset_sunrise": 0.8, "wetland": 0.8, "trail": 0.7, "sky": 0.32],
        .crosswalk: ["crosswalk": 1]
    ]

    /// Detector names: the shot, how much it says, and the word to use out loud.
    private static let objects: [String: (kind: ShotKind, worth: Double, word: String)] = [
        "cup": (.treat, 0.8, "cup"), "bowl": (.treat, 0.9, "bowl"), "cake": (.treat, 0.9, "cake"), "pizza": (.treat, 1, "pizza"),
        "sandwich": (.treat, 1, "food"), "donut": (.treat, 1, "donut"), "hot dog": (.treat, 1, "food"), "wine glass": (.treat, 0.7, "glass"),
        "fork": (.treat, 0.5, "food"), "spoon": (.treat, 0.5, "food"), "banana": (.treat, 0.8, "fruit"), "apple": (.treat, 0.7, "fruit"),
        "orange": (.treat, 0.7, "fruit"), "broccoli": (.treat, 0.8, "food"), "carrot": (.treat, 0.8, "food"),
        "traffic light": (.sign, 0.8, "light"), "stop sign": (.sign, 1, "sign"),
        "refrigerator": (.vending, 0.9, "machine"),
        "train": (.trainWindow, 1, "train"), "bus": (.trainWindow, 0.9, "bus"),
        "bicycle": (.detail, 1, "bike"), "motorbike": (.detail, 1, "motorbike"), "motorcycle": (.detail, 1, "motorbike"), "car": (.detail, 0.9, "car"),
        "cat": (.detail, 1, "cat"), "dog": (.detail, 1, "dog"), "bird": (.detail, 0.9, "bird"), "umbrella": (.detail, 0.9, "umbrella"),
        "pottedplant": (.detail, 0.9, "plant"), "potted plant": (.detail, 0.9, "plant"), "clock": (.detail, 0.9, "clock"), "vase": (.detail, 0.7, "vase"),
        "teddy bear": (.detail, 0.9, "toy"), "boat": (.detail, 0.8, "boat"), "book": (.shelves, 0.7, "books")
    ]

    /// Labels worth saying out loud.
    private static let spoken: [String: (kind: ShotKind, word: String)] = [
        "ramen": (.treat, "ramen"), "sushi": (.treat, "sushi"), "cake": (.treat, "cake"), "coffee": (.treat, "coffee"), "ice_cream": (.treat, "ice cream"),
        "hamburger": (.treat, "burger"), "donut": (.treat, "donut"), "drink": (.treat, "drink"), "lantern": (.lantern, "lantern"), "candle": (.lantern, "candle"),
        "streetcar": (.trainWindow, "tram"), "statue": (.detail, "statue"), "cat": (.detail, "cat"), "dog": (.detail, "dog"), "bicycle": (.detail, "bike"),
        "motorcycle": (.detail, "motorbike"), "car": (.detail, "car"), "flower": (.detail, "flowers"), "umbrella": (.detail, "umbrella"), "clock": (.detail, "clock"),
        "fountain": (.detail, "fountain"), "bird": (.detail, "bird"), "toy": (.detail, "toy")
    ]

    /// 0...1 for each shot, from labels alone.
    static func fit(_ l: [String: Double]) -> [ShotKind: Double] {
        func v(_ names: String...) -> Double { return names.map { l[$0] ?? 0 }.max() ?? 0 }
        var out: [ShotKind: Double] = [:]
        for (kind, list) in words {
            var best = 0.0
            for (name, worth) in list { best = max(best, (l[name] ?? 0) * worth) }
            out[kind] = min(1, best)
        }
        let sky = v("sky", "road", "plant", "grass", "crosswalk")
        // Shop fronts are often called a window or a door with only a hint of a shop
        let front = v("storefront"), glass = v("door", "window", "raw_glass", "sign")
        if front > 0.1 && glass > 0.25 { out[.shopWindow] = max(out[.shopWindow] ?? 0, 0.45 + front * 0.5) }
        // There is no label for a hallway: it is a way or a door with no sky, road, plants or shop around it.
        // One hint is a guess, two are good
        let outside = max(sky, v("alley", "train_station", "bookshelf", "crowd", "cabinet"), min(1, front * 3))
        let hints = [v("path"), v("door", "elevator"), v("arch"), v("light_bulb")].sorted(by: >)
        let way = hints[1] > 0.25 ? 0.5 + hints[1] * 0.5 : min(0.5, hints[0] * 0.8)
        out[.corridor] = max(out[.corridor] ?? 0, way * (1 - outside))
        // Nor for a vending machine: goods or buttons with writing on them. Always a guess
        let goods = v("bottle", "container", "carton", "atm", "refrigerator", "keypad"), writing = v("sign", "interior_shop")
        if goods * writing > 0.012 && sky < 0.35 && v("food", "bookshelf", "plate", "people") < 0.4 {
            out[.vending] = max(out[.vending] ?? 0, 0.5)
        }
        // Indoors, "sign" alone is as often a lit machine. Neither is certain
        let board = v("sign")
        if board > 0.2 && max(sky, front, v("building", "people")) < 0.3 && v("billboards", "street_sign", "scoreboard", "night_sky") < 0.15 {
            out[.vending] = max(out[.vending] ?? 0, min(0.54, board))
            out[.sign] = board * 0.7
        }
        // Many people under a roof
        out[.station] = max(out[.station] ?? 0, v("crowd") * 0.55 * (1 - sky))
        return out
    }

    private static func size(_ b: CGRect) -> Double { return Double(max(b.width, b.height)) }

    /// The scene network's answer as 0...1 for each shot. 0.58 is where being sure starts, so the director's lines keep their meaning.
    static func fits(_ chances: [String: Double], sure: [String: Double]) -> [ShotKind: Double] {
        var out: [ShotKind: Double] = [:]
        for (name, p) in chances {
            guard let kind = ShotKind(rawValue: name) else { continue }   // `none` is no shot
            let t = min(0.98, max(0.05, sure[name] ?? 0.6))
            out[kind] = p < t ? p / t * 0.58 : 0.58 + (p - t) / (1 - t) * 0.42
        }
        return out
    }

    /// The same from everything the camera found.
    static func fit(_ r: Reading) -> [ShotKind: Double] {
        if let trained = r.fits { return trained }
        var out = fit(r.labels)
        for t in r.things {
            guard let o = objects[t.name] else { continue }
            // Something small and far away is not what the picture is about
            out[o.kind] = max(out[o.kind] ?? 0, t.confidence * o.worth * min(1, size(t.box) / 0.35))
        }
        if r.things.filter({ $0.name == "book" }).count >= 3 { out[.shelves] = max(out[.shelves] ?? 0, 0.8) }
        // Somebody holding up a phone is looking in a mirror
        if let phone = r.things.first(where: { $0.name == "cell phone" }), r.things.contains(where: { $0.name == "person" && size($0.box) > 0.3 }) {
            out[.mirror] = max(out[.mirror] ?? 0, phone.confidence)
        } else if r.things.contains(where: { $0.name == "person" && size($0.box) > 0.5 }), max(r.labels["people"] ?? 0, r.labels["adult"] ?? 0) > 0.6 {
            // Only somebody large and indoors: a guess
            out[.mirror] = max(out[.mirror] ?? 0, 0.5 * (1 - (r.labels["outdoor"] ?? 0)))
        }
        let writing = r.texts.map { Double($0.width * $0.height) }.reduce(0, +)
        let board = ["sign", "banner", "document"].map { r.labels[$0] ?? 0 }.max() ?? 0
        if writing > 0.012 && board > 0.1 { out[.sign] = max(out[.sign] ?? 0, min(0.65, 0.35 + writing * 2 + board * 0.3)) }
        return out
    }

    /// The biggest thing the detector found that belongs in this shot.
    static func main(_ r: Reading, _ kind: ShotKind) -> Found? {
        return r.things.filter { objects[$0.name]?.kind == kind && size($0.box) > 0.06 }
            .max { $0.confidence * size($0.box) < $1.confidence * size($1.box) }
    }

    /// Words for what is there, with how sure they are.
    static func names(_ r: Reading, _ kind: ShotKind) -> [String: Double] {
        var out: [String: Double] = [:]
        guard Recipe.of(kind).box != nil else { return out }
        for (name, sure) in r.labels { if let s = spoken[name], s.kind == kind { out[s.word] = max(out[s.word] ?? 0, sure * 0.9) } }
        if let t = main(r, kind), let o = objects[t.name] { out[o.word] = max(out[o.word] ?? 0, t.confidence) }
        return out
    }
}
