import Foundation

/// Picks the look from what is in front of the camera: how much light, its colour, the place and the shot.
struct AutoLook {
    /// What the camera measures.
    struct Sight {
        var light = 1.0          // Exposure seconds x ISO. Sun 0.03, indoors 2, lit street 15, dark 40
        var warmth = 0.0         // Mean red minus blue, 0...255
        var glare = 0.0          // Share of the picture that is nearly white
        var middle = 90.0        // Middle brightness, 0...255
        var labels: [String: Double] = [:]
    }

    private var last = ""
    private var next = ""
    private var since = 0.0

    /// Changes only after a new look has been right for a second, so the picture does not jump.
    mutating func follow(_ s: Sight, _ plan: Plan?, ready: Bool, time: Double) -> String {
        let want = AutoLook.choose(s, plan)
        if last.isEmpty { last = want }
        if want != next {
            next = want
            since = time
        }
        if want != last && !ready && time - since > 1 { last = want }
        return last
    }

    private static func sees(_ s: Sight, _ words: [String]) -> Bool {
        for (name, sure) in s.labels where sure > 0.25 {
            for part in name.split(separator: "_") where words.contains(String(part)) { return true }
        }
        return false
    }

    static func choose(_ s: Sight, _ plan: Plan?) -> String {
        let night = s.light > 8.5 || (s.light > 6 && s.middle < 50)
        let dim = !night && s.light > 3.5
        let day = s.light < 0.6
        let cold = s.warmth < 0
        guard let p = plan else { return night ? "Night lights" : day ? "Old phone" : "Low light" }

        if let head = p.head {
            let kind = p.recipe.kind
            let close = (p.recipe.head ?? head).height >= 0.18
            if night {
                if s.warmth < -12 { return "Foggy flash" }  // Cold and dark: flash turns it milky
                if kind == .pair && !close && s.glare > 0.03 { return "Low light" }
                // Shop light is enough for a small figure. Someone close gets the flash
                if sees(s, close ? ["umbrella"] : ["storefront", "restaurant", "umbrella", "shop"]) { return "Night lights" }
                return "Flash"
            }
            if kind == .closeUp && s.glare > 0.15 { return "Hazy" }  // Strong light behind them
            if s.warmth < -8 { return "Cold blue" }
            if day {
                // Flash close up by day makes the person pop. Small figures stay soft
                if close && sees(s, ["alley", "brick", "street", "building", "graffiti"]) { return "Flash" }
                if sees(s, ["snow", "water", "ocean", "beach"]) { return "Cold blue" }
                return !close && sees(s, ["flower", "plant", "garden", "blossom"]) ? "Hazy" : "Old phone"
            }
            return s.warmth > 20 ? "Warm light" : "Low light"
        }

        switch p.recipe.kind {
        case .treat:
            return cold ? "Low light" : "Warm light"
        case .shopWindow, .sign, .vending, .lantern:
            return s.warmth > 28 ? "Warm light" : "Night lights"
        case .trainWindow, .station:
            return "Hazy"
        case .mirror:
            return s.warmth > 25 ? "Warm light" : "Low light"
        case .corridor:
            return cold ? "Cold blue" : "Old phone"
        case .shelves:
            return "Old phone"
        case .view:
            if s.middle < 80 || night || sees(s, ["forest", "waterfall", "cliff", "cave", "jungle"]) { return "Dark" }
            return cold ? "Cold blue" : "Hazy"
        default:
            if night { return "Night lights" }
            if dim { return "Low light" }
            return cold ? "Cold blue" : "Old phone"
        }
    }
}
