import Foundation

/// One kind of clothing the user may own.
struct Garment {
    enum Group: String, CaseIterable {
        case tops = "Tops"
        case layers = "Layers"
        case bottoms = "Bottoms"
        case shoes = "Shoes"
        case extras = "Extras"
    }

    let id: String
    let name: String
    let group: Group

    /// The name as it reads in the middle of a sentence.
    var lower: String { name.prefix(1).lowercased() + String(name.dropFirst()) }
}

/// One place in an outfit. The first id is the ideal piece, the rest are substitutes.
struct OutfitSlot {
    let wear: [String]
    /// Used in hot weather. Nil keeps the same piece, empty leaves it out.
    let hot: [String]?

    init(_ wear: [String], hot: [String]? = nil) {
        self.wear = wear
        self.hot = hot
    }
}

struct Outfit {
    let name: String
    let slots: [OutfitSlot]
    let hotSwap: String
    /// Name of the camera look, exactly as in Look.all.
    let look: String
    let place: String
    let pose: String
}

/// One piece of an outfit, checked against the closet.
struct OutfitPiece {
    let ideal: Garment
    /// The owned piece that fills this place. Nil when missing.
    let owned: Garment?

    var isSubstitute: Bool {
        guard let o = owned else { return false }
        return o.id != ideal.id
    }
}

struct OutfitMatch {
    let outfit: Outfit
    let pieces: [OutfitPiece]

    var have: Int { pieces.filter { $0.owned != nil }.count }
    var total: Int { pieces.count }
    var missing: [Garment] { pieces.filter { $0.owned == nil }.map { $0.ideal } }
    var share: Double { total == 0 ? 0 : Double(have) / Double(total) }
    var countText: String { have == 0 ? "\(total) pieces" : have < total ? "You have \(have) of \(total)" : pieces.contains { $0.isSubstitute } ? "Works with your clothes" : "You have it all" }
}

/// The missing piece that helps most.
struct WardrobeTip {
    let garment: Garment
    /// Outfits this piece would complete.
    let completes: Int
    /// Outfits this piece would bring closer, including the completed ones.
    let helps: Int

    var text: String {
        if completes > 0 {
            return "Get this next: \(garment.lower). It finishes \(completes) \(completes == 1 ? "outfit" : "outfits")."
        }
        return "Get this next: \(garment.lower). It works in \(helps) \(helps == 1 ? "outfit" : "outfits")."
    }
}

/// What the user owns, saved on the phone.
final class Wardrobe {
    static let shared = Wardrobe()

    private static let ownedKey = "wardrobe.owned"
    private static let hotKey = "wardrobe.hot"

    private(set) var owned: Set<String>
    var hot: Bool {
        didSet { UserDefaults.standard.set(hot, forKey: Wardrobe.hotKey) }
    }

    private init() {
        let saved: [String] = UserDefaults.standard.stringArray(forKey: Wardrobe.ownedKey) ?? []
        owned = Set<String>(saved)
        hot = UserDefaults.standard.bool(forKey: Wardrobe.hotKey)
    }

    var isEmpty: Bool { owned.isEmpty }

    func owns(_ id: String) -> Bool { owned.contains(id) }

    func toggle(_ id: String) {
        if owned.contains(id) { owned.remove(id) } else { owned.insert(id) }
        save()
    }

    func replace(with ids: [String]) {
        owned = Set<String>(ids)
        save()
    }

    private func save() {
        UserDefaults.standard.set(owned.sorted(), forKey: Wardrobe.ownedKey)
    }

    // MARK: Matching

    func match(_ outfit: Outfit) -> OutfitMatch {
        return Wardrobe.match(outfit, owned: owned, hot: hot)
    }

    /// All outfits, best covered first. Ties keep their usual order.
    func ranked() -> [OutfitMatch] {
        let all: [OutfitMatch] = Wardrobe.outfits.map { match($0) }
        let sorted = all.enumerated().sorted { a, b in
            if a.element.share != b.element.share { return a.element.share > b.element.share }
            return a.offset < b.offset
        }
        return sorted.map { $0.element }
    }

    /// The single missing piece that completes the most outfits, then helps the most.
    func bestNext() -> WardrobeTip? {
        let now: [OutfitMatch] = Wardrobe.outfits.map { match($0) }
        var best: WardrobeTip?
        for g in Wardrobe.garments where !owned.contains(g.id) {
            var more: Set<String> = owned
            more.insert(g.id)
            var completes = 0
            var helps = 0
            for old in now {
                let new = Wardrobe.match(old.outfit, owned: more, hot: hot)
                if new.have > old.have {
                    helps += 1
                    if new.have == new.total { completes += 1 }
                }
            }
            guard helps > 0 else { continue }
            if let b = best {
                let better = completes > b.completes || (completes == b.completes && helps > b.helps)
                if !better { continue }
            }
            best = WardrobeTip(garment: g, completes: completes, helps: helps)
        }
        return best
    }

    /// Ideal pieces are placed first, then substitutes. Nothing is used twice.
    private static func match(_ outfit: Outfit, owned: Set<String>, hot: Bool) -> OutfitMatch {
        var choices: [[String]] = []
        for slot in outfit.slots {
            let ids: [String] = hot ? (slot.hot ?? slot.wear) : slot.wear
            if !ids.isEmpty { choices.append(ids) }
        }
        var used = Set<String>()
        var found: [String?] = Array(repeating: nil, count: choices.count)
        for (i, ids) in choices.enumerated() {
            let id = ids[0]
            if owned.contains(id) && !used.contains(id) {
                found[i] = id
                used.insert(id)
            }
        }
        for (i, ids) in choices.enumerated() where found[i] == nil {
            if let id = ids.first(where: { owned.contains($0) && !used.contains($0) }) {
                found[i] = id
                used.insert(id)
            }
        }
        var pieces: [OutfitPiece] = []
        for (i, ids) in choices.enumerated() {
            guard let ideal = garment(ids[0]) else { continue }
            var mine: Garment?
            if let id = found[i] { mine = garment(id) }
            pieces.append(OutfitPiece(ideal: ideal, owned: mine))
        }
        return OutfitMatch(outfit: outfit, pieces: pieces)
    }

    // MARK: Closet

    static func garment(_ id: String) -> Garment? {
        return garments.first(where: { $0.id == id })
    }

    static func garments(in group: Garment.Group) -> [Garment] {
        return garments.filter { $0.group == group }
    }

    static let garments: [Garment] = [
        Garment(id: "plainTee", name: "White or plain tee", group: .tops),
        Garment(id: "blackTee", name: "Black tee", group: .tops),
        Garment(id: "graphicTee", name: "Graphic tee", group: .tops),
        Garment(id: "tank", name: "Black tank top", group: .tops),
        Garment(id: "stripedTop", name: "Striped long sleeve tee", group: .tops),
        Garment(id: "blackLong", name: "Black fitted long sleeve", group: .tops),
        Garment(id: "laceTop", name: "Lace top", group: .tops),
        Garment(id: "mesh", name: "Mesh or see-through top", group: .tops),

        Garment(id: "thinShirt", name: "Thin shirt to wear open", group: .layers),
        Garment(id: "leather", name: "Black leather jacket", group: .layers),
        Garment(id: "puffer", name: "Black puffer vest", group: .layers),
        Garment(id: "zipHoodie", name: "Short, boxy zip hoodie", group: .layers),
        Garment(id: "graphicHoodie", name: "Zip hoodie with a big print", group: .layers),
        Garment(id: "greyHoodie", name: "Big grey hoodie", group: .layers),
        Garment(id: "trackJacket", name: "Track jacket", group: .layers),
        Garment(id: "stripedCardigan", name: "Striped knit or cardigan", group: .layers),
        Garment(id: "darkCardigan", name: "Black or dark cardigan", group: .layers),

        Garment(id: "baggyJeans", name: "Baggy jeans", group: .bottoms),
        Garment(id: "straightJeans", name: "Dark straight jeans", group: .bottoms),
        Garment(id: "trousers", name: "Loose black trousers", group: .bottoms),
        Garment(id: "darkSkirt", name: "Black skirt", group: .bottoms),
        Garment(id: "plaid", name: "Plaid skirt or trousers", group: .bottoms),
        Garment(id: "shorts", name: "Long baggy shorts", group: .bottoms),

        Garment(id: "boots", name: "Black boots", group: .shoes),
        Garment(id: "slouchBoots", name: "Slouchy boots", group: .shoes),
        Garment(id: "sneakers", name: "Chunky sneakers", group: .shoes),

        Garment(id: "beanie", name: "Black beanie", group: .extras),
        Garment(id: "cap", name: "Black cap", group: .extras),
        Garment(id: "headband", name: "Headband or bandana", group: .extras),
        Garment(id: "furHood", name: "Fur hood or collar", group: .extras),
        Garment(id: "scarf", name: "Black scarf", group: .extras),
        Garment(id: "silver", name: "Silver chains and rings", group: .extras),
        Garment(id: "pendant", name: "Long necklace", group: .extras),
        Garment(id: "choker", name: "Thin choker", group: .extras),
        Garment(id: "wristbands", name: "Black wristbands", group: .extras),
        Garment(id: "armWarmers", name: "Arm warmers", group: .extras),
        Garment(id: "belt", name: "Studded belt", group: .extras),
        Garment(id: "socks", name: "Tall socks or tights", group: .extras),
        Garment(id: "shoulderBag", name: "Big shoulder bag", group: .extras),
        Garment(id: "umbrella", name: "Clear umbrella", group: .extras),
        Garment(id: "earphones", name: "Wired earphones", group: .extras)
    ]

    // MARK: Outfits

    static let outfits: [Outfit] = [
        Outfit(
            name: "Leather jacket and stripes",
            slots: [
                OutfitSlot(["leather", "zipHoodie"], hot: ["thinShirt"]),
                OutfitSlot(["stripedTop", "blackLong"], hot: ["stripedTop", "blackTee"]),
                OutfitSlot(["baggyJeans", "straightJeans"]),
                OutfitSlot(["beanie", "cap"], hot: ["cap", "headband"]),
                OutfitSlot(["belt"]),
                OutfitSlot(["silver", "pendant"])
            ],
            hotSwap: "Swap the jacket for a thin shirt, worn open. Push your sleeves up.",
            look: "Flash",
            place: "Outside at night, next to a wall or tree.",
            pose: "One hand in your pocket, one near your chin. Look away."),
        Outfit(
            name: "Fur hood and zip hoodie",
            slots: [
                OutfitSlot(["zipHoodie", "greyHoodie", "graphicHoodie"], hot: ["tank", "blackTee"]),
                OutfitSlot(["furHood", "scarf"], hot: ["headband"]),
                OutfitSlot(["blackTee", "tank"], hot: []),
                OutfitSlot(["baggyJeans", "straightJeans"], hot: ["shorts", "baggyJeans"]),
                OutfitSlot(["belt", "wristbands"]),
                OutfitSlot(["silver", "pendant"])
            ],
            hotSwap: "No fur, no hoodie. Wear a black tank top, long baggy shorts and a headband.",
            look: "Flash",
            place: "A dark street with parked bikes or cars.",
            pose: "Hood up, both hands low in front. Look down."),
        Outfit(
            name: "Puffer vest and hoodie",
            slots: [
                OutfitSlot(["puffer", "leather"], hot: ["thinShirt"]),
                OutfitSlot(["zipHoodie", "greyHoodie", "blackLong"], hot: []),
                OutfitSlot(["graphicTee", "plainTee", "blackTee"]),
                OutfitSlot(["trousers", "baggyJeans"], hot: ["shorts", "baggyJeans"]),
                OutfitSlot(["beanie", "cap"], hot: ["cap", "headband"]),
                OutfitSlot(["sneakers", "boots"])
            ],
            hotSwap: "Skip the vest and hoodie. Wear the tee under a thin open shirt, with long shorts.",
            look: "Old phone",
            place: "An empty alley in the daytime.",
            pose: "Both hands in your pockets. Look down, no smile."),
        Outfit(
            name: "Printed hoodie, hood up",
            slots: [
                OutfitSlot(["graphicHoodie", "zipHoodie", "greyHoodie"]),
                OutfitSlot(["plainTee", "graphicTee", "blackTee"], hot: ["tank", "plainTee"]),
                OutfitSlot(["baggyJeans", "straightJeans"], hot: ["shorts", "baggyJeans"]),
                OutfitSlot(["wristbands", "silver"]),
                OutfitSlot(["sneakers", "boots"])
            ],
            hotSwap: "Put the hoodie on just for the photo. Wear a tank top under it and long shorts.",
            look: "Flash",
            place: "A plain wall or a dark shop window.",
            pose: "Hold the hood with both hands. Chin up."),
        Outfit(
            name: "Track jacket and big bag",
            slots: [
                OutfitSlot(["trackJacket", "zipHoodie"], hot: ["thinShirt", "trackJacket"]),
                OutfitSlot(["blackTee", "tank"], hot: ["tank", "blackTee"]),
                OutfitSlot(["baggyJeans", "straightJeans"]),
                OutfitSlot(["shoulderBag"]),
                OutfitSlot(["beanie", "cap"], hot: ["cap", "headband"]),
                OutfitSlot(["belt", "silver"])
            ],
            hotSwap: "Leave the jacket open over a tank top, or swap it for a thin shirt.",
            look: "Flash",
            place: "A narrow alley with brick or painted walls.",
            pose: "Hold the bag strap, other hand in your pocket. Chin up."),
        Outfit(
            name: "Lace top and striped knit",
            slots: [
                OutfitSlot(["laceTop", "mesh", "tank"]),
                OutfitSlot(["stripedCardigan", "darkCardigan", "thinShirt"], hot: ["thinShirt", "stripedCardigan"]),
                OutfitSlot(["baggyJeans", "darkSkirt", "trousers"]),
                OutfitSlot(["pendant", "silver"]),
                OutfitSlot(["shoulderBag"])
            ],
            hotSwap: "Swap the knit for a thin open shirt, or tie the knit around your waist.",
            look: "Night lights",
            place: "In front of a metal gate or fence.",
            pose: "Tilt your head a little. Arms down, no smile."),
        Outfit(
            name: "Plaid and a clear umbrella",
            slots: [
                OutfitSlot(["umbrella"]),
                OutfitSlot(["blackLong", "laceTop", "blackTee"], hot: ["mesh", "tank", "blackTee"]),
                OutfitSlot(["plaid", "darkSkirt", "trousers"]),
                OutfitSlot(["choker", "pendant", "silver"]),
                OutfitSlot(["shoulderBag"]),
                OutfitSlot(["boots", "slouchBoots", "sneakers"])
            ],
            hotSwap: "Wear a mesh top or a tank top instead of long sleeves.",
            look: "Flash",
            place: "A wet street with shop lights behind you.",
            pose: "Umbrella up, one hand on the handle. Look at the phone."),
        Outfit(
            name: "Arm warmers and boots",
            slots: [
                OutfitSlot(["tank", "blackTee"]),
                OutfitSlot(["armWarmers", "wristbands"], hot: ["wristbands"]),
                OutfitSlot(["darkSkirt", "shorts", "trousers"]),
                OutfitSlot(["socks"], hot: []),
                OutfitSlot(["boots", "slouchBoots", "sneakers"]),
                OutfitSlot(["belt", "choker"])
            ],
            hotSwap: "Swap the arm warmers for wristbands and skip the tall socks.",
            look: "Black & white",
            place: "Stone steps or a doorstep at night.",
            pose: "Sit down, arms on your knees. Look up."),
        Outfit(
            name: "Grey hoodie and earphones",
            slots: [
                OutfitSlot(["greyHoodie", "zipHoodie"], hot: ["plainTee", "graphicTee"]),
                OutfitSlot(["baggyJeans", "straightJeans"], hot: ["shorts", "baggyJeans"]),
                OutfitSlot(["earphones"]),
                OutfitSlot(["sneakers", "boots"])
            ],
            hotSwap: "Swap the hoodie for the biggest tee you own, with long baggy shorts.",
            look: "Low light",
            place: "A balcony or bridge with city lights behind.",
            pose: "Lean on the railing, one hand in your hair. Look down."),
        Outfit(
            name: "All black",
            slots: [
                OutfitSlot(["blackLong", "blackTee"], hot: ["blackTee", "tank"]),
                OutfitSlot(["trousers", "straightJeans"]),
                OutfitSlot(["darkCardigan", "scarf"], hot: []),
                OutfitSlot(["silver", "pendant"]),
                OutfitSlot(["boots", "slouchBoots", "sneakers"])
            ],
            hotSwap: "Wear only a black tee and loose black trousers. Keep the chains.",
            look: "Low light",
            place: "A quiet street or station at night.",
            pose: "Sit and hug one knee. Look down.")
    ]
}
