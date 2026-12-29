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
    /// Name of the camera look: Night, Dusk, Window, Warm, Faded, Flash or Mono.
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
    var countText: String { have == total ? "You have all \(total)" : "You have \(have) of \(total)" }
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
            return "Best next piece: \(garment.lower). It completes \(completes) \(completes == 1 ? "outfit" : "outfits")."
        }
        return "Best next piece: \(garment.lower). It helps with \(helps) \(helps == 1 ? "outfit" : "outfits")."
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
        Garment(id: "stripedTop", name: "Striped long sleeve tee", group: .tops),
        Garment(id: "blackLong", name: "Black fitted long sleeve", group: .tops),
        Garment(id: "laceTop", name: "Black lace top", group: .tops),
        Garment(id: "polka", name: "Polka dot piece", group: .tops),
        Garment(id: "darkShirt", name: "Dark shirt", group: .tops),
        Garment(id: "collarShirt", name: "Light collared shirt", group: .tops),
        Garment(id: "mesh", name: "Mesh or sheer top", group: .tops),

        Garment(id: "thinShirt", name: "Thin shirt to wear open", group: .layers),
        Garment(id: "leather", name: "Black leather jacket", group: .layers),
        Garment(id: "zipHoodie", name: "Light zip hoodie", group: .layers),
        Garment(id: "graphicHoodie", name: "Faded graphic zip hoodie", group: .layers),
        Garment(id: "greyHoodie", name: "Oversized grey hoodie", group: .layers),
        Garment(id: "stripedCardigan", name: "Striped cardigan", group: .layers),
        Garment(id: "darkCardigan", name: "Navy or dark cardigan", group: .layers),
        Garment(id: "darkCoat", name: "Long dark coat or parka", group: .layers),
        Garment(id: "greyCoat", name: "Long grey coat with buttons", group: .layers),

        Garment(id: "straightJeans", name: "Dark straight jeans", group: .bottoms),
        Garment(id: "baggyJeans", name: "Baggy jeans", group: .bottoms),
        Garment(id: "trousers", name: "Dark trousers", group: .bottoms),
        Garment(id: "coated", name: "Black leather or coated trousers", group: .bottoms),
        Garment(id: "darkSkirt", name: "Dark skirt", group: .bottoms),
        Garment(id: "plaid", name: "Plaid skirt or trousers", group: .bottoms),
        Garment(id: "shorts", name: "Long baggy shorts", group: .bottoms),

        Garment(id: "boots", name: "Black boots", group: .shoes),
        Garment(id: "slouchBoots", name: "Slouchy boots", group: .shoes),

        Garment(id: "beanie", name: "Black beanie", group: .extras),
        Garment(id: "cap", name: "Bright embroidered cap", group: .extras),
        Garment(id: "headband", name: "Headband or bandana", group: .extras),
        Garment(id: "furHood", name: "Fur-trim hood or collar", group: .extras),
        Garment(id: "scarf", name: "Black scarf", group: .extras),
        Garment(id: "silver", name: "Silver rings and chain", group: .extras),
        Garment(id: "pendant", name: "Long pendant", group: .extras),
        Garment(id: "choker", name: "Thin choker", group: .extras),
        Garment(id: "wristbands", name: "Wristbands", group: .extras),
        Garment(id: "belt", name: "Studded belt", group: .extras),
        Garment(id: "socks", name: "Dark tights or tall socks", group: .extras),
        Garment(id: "silverBag", name: "Small silver bag", group: .extras),
        Garment(id: "shoulderBag", name: "Shoulder bag", group: .extras),
        Garment(id: "umbrella", name: "Clear umbrella", group: .extras),
        Garment(id: "earphones", name: "Wired earphones", group: .extras)
    ]

    // MARK: Outfits

    static let outfits: [Outfit] = [
        Outfit(
            name: "Leather and stripes",
            slots: [
                OutfitSlot(["leather"], hot: ["mesh", "thinShirt"]),
                OutfitSlot(["stripedTop", "blackLong"]),
                OutfitSlot(["straightJeans", "baggyJeans", "trousers"]),
                OutfitSlot(["beanie", "headband"], hot: ["headband"]),
                OutfitSlot(["belt"]),
                OutfitSlot(["silver", "pendant"])
            ],
            hotSwap: "Layer mesh or a thin open shirt in place of leather. Push the sleeves up and trade the beanie for a bandana.",
            look: "Flash",
            place: "A brick wall, close behind you.",
            pose: "Lean one shoulder on the wall and look past the camera."),
        Outfit(
            name: "Fur hood",
            slots: [
                OutfitSlot(["zipHoodie", "graphicHoodie", "greyHoodie"], hot: ["thinShirt"]),
                OutfitSlot(["furHood", "scarf"], hot: []),
                OutfitSlot(["baggyJeans", "straightJeans"], hot: ["shorts", "baggyJeans"]),
                OutfitSlot(["blackTee", "plainTee"]),
                OutfitSlot(["wristbands", "silver"])
            ],
            hotSwap: "Leave the fur at home. Wear a loose thin shirt open, with long baggy shorts for the same wide shape.",
            look: "Night",
            place: "A closed shop shutter under a street light.",
            pose: "Hands in pockets, chin down, eyes up."),
        Outfit(
            name: "Star hoodie",
            slots: [
                OutfitSlot(["graphicHoodie", "zipHoodie", "greyHoodie"], hot: ["thinShirt"]),
                OutfitSlot(["plainTee", "blackTee"]),
                OutfitSlot(["baggyJeans", "straightJeans"], hot: ["shorts", "baggyJeans"]),
                OutfitSlot(["headband", "beanie"], hot: ["headband"]),
                OutfitSlot(["pendant", "silver"])
            ],
            hotSwap: "Wear a big thin shirt open in place of the hoodie, with long baggy shorts.",
            look: "Faded",
            place: "Concrete steps or a quiet car park.",
            pose: "Sit low, elbows on knees, hands loose."),
        Outfit(
            name: "Lace and cardigan",
            slots: [
                OutfitSlot(["laceTop", "mesh"]),
                OutfitSlot(["stripedCardigan", "darkCardigan"]),
                OutfitSlot(["darkSkirt", "trousers", "straightJeans"]),
                OutfitSlot(["pendant", "silver"]),
                OutfitSlot(["silverBag", "shoulderBag"])
            ],
            hotSwap: "Let the cardigan slip off both shoulders, or tie it at your waist. The lace is cool enough alone.",
            look: "Window",
            place: "Beside a window with soft daylight.",
            pose: "Turn side on and look back towards the light."),
        Outfit(
            name: "Rain day",
            slots: [
                OutfitSlot(["umbrella"]),
                OutfitSlot(["blackLong", "laceTop", "blackTee"], hot: ["mesh", "laceTop", "blackTee"]),
                OutfitSlot(["plaid", "darkSkirt"]),
                OutfitSlot(["choker", "pendant", "silver"]),
                OutfitSlot(["shoulderBag", "silverBag"])
            ],
            hotSwap: "Wear a fitted mesh top or black tee in place of the long sleeve.",
            look: "Dusk",
            place: "A wet pavement with lights behind you.",
            pose: "Rest the umbrella on your shoulder and pause mid-step."),
        Outfit(
            name: "Polka and boots",
            slots: [
                OutfitSlot(["polka"]),
                OutfitSlot(["darkCardigan", "stripedCardigan"], hot: ["thinShirt"]),
                OutfitSlot(["socks"]),
                OutfitSlot(["slouchBoots", "boots"]),
                OutfitSlot(["silverBag", "shoulderBag"])
            ],
            hotSwap: "Use a thin collared shirt, open, in place of the cardigan. Choose tall socks over tights.",
            look: "Warm",
            place: "A cafe front or a warm lit doorway.",
            pose: "Cross one boot in front and hold the bag low."),
        Outfit(
            name: "Grey hoodie",
            slots: [
                OutfitSlot(["greyHoodie", "zipHoodie"], hot: ["thinShirt"]),
                OutfitSlot(["baggyJeans", "straightJeans"], hot: ["shorts", "baggyJeans"]),
                OutfitSlot(["plainTee", "blackTee"]),
                OutfitSlot(["earphones"])
            ],
            hotSwap: "Wear an oversized thin shirt open over the tee, with long baggy shorts.",
            look: "Night",
            place: "An empty platform or a bus stop.",
            pose: "Look down the line as if you are waiting."),
        Outfit(
            name: "Dusk layers",
            slots: [
                OutfitSlot(["darkCoat", "greyCoat"], hot: ["thinShirt"]),
                OutfitSlot(["scarf"], hot: []),
                OutfitSlot(["blackTee", "blackLong"]),
                OutfitSlot(["trousers", "coated", "straightJeans"])
            ],
            hotSwap: "Skip the scarf. Wear a long thin shirt open, so it still moves like a coat.",
            look: "Dusk",
            place: "A footbridge or rooftop just after sunset.",
            pose: "Walk slowly across the frame and look away."),
        Outfit(
            name: "Military coat",
            slots: [
                OutfitSlot(["greyCoat", "darkCoat"], hot: ["thinShirt"]),
                OutfitSlot(["darkShirt", "blackLong", "blackTee"], hot: ["blackTee", "mesh"]),
                OutfitSlot(["coated", "trousers", "straightJeans"], hot: ["trousers", "straightJeans"]),
                OutfitSlot(["boots", "slouchBoots"])
            ],
            hotSwap: "Wear a long thin shirt open over a black tee, with light dark trousers. Keep the boots.",
            look: "Mono",
            place: "A plain concrete wall or stone columns.",
            pose: "Stand straight, arms down, and face the camera."),
        Outfit(
            name: "Cap and cardigan",
            slots: [
                OutfitSlot(["cap"]),
                OutfitSlot(["darkCardigan", "stripedCardigan"]),
                OutfitSlot(["collarShirt", "plainTee"]),
                OutfitSlot(["baggyJeans", "straightJeans"], hot: ["shorts", "baggyJeans"])
            ],
            hotSwap: "Drape the cardigan over your shoulders and roll the shirt sleeves. Long baggy shorts work too.",
            look: "Warm",
            place: "A quiet street in late sun.",
            pose: "Touch the cap brim and look to one side.")
    ]
}
