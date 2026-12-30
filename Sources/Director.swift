import CoreGraphics
import Foundation

/// What the screen shows: one still box and one sentence.
struct Advice {
    var score = 0                // For after the photo. 85 and up only when ready
    var text = ""
    var ready = false
    var sure = false             // Ready, and the wanted thing was really seen
    var plan: Plan?
    var parts: [Part] = []
    var look = ""                // Name of the look that suits this view
    var side = 0                 // -1 or 1 when the phone is on its side
}

extension Recipe {
    private static func person(_ kind: ShotKind, _ title: String, _ pose: String, _ headSize: CGFloat, _ look: String, _ words: [String],
                               _ up: CGRect = CGRect(x: 0.20, y: 0.07, width: 0.60, height: 0.73),
                               _ side: CGRect = CGRect(x: 0.31, y: 0.06, width: 0.38, height: 0.70)) -> [Recipe] {
        return [false, true].map { wide in
            let box = wide ? side : up
            let h = headSize * (wide ? 1.1 : 1)
            let w = h * (wide ? 0.6 : 1.05)
            let head = CGRect(x: box.midX - w / 2, y: box.minY + 0.04, width: w, height: h)
            return Recipe(kind: kind, title: title, say: "Put them in the box", pose: pose, box: box, head: head, look: look, words: words, wide: wide)
        }
    }

    private static func scene(_ kind: ShotKind, _ title: String, _ say: String, _ look: String, _ words: [String],
                              _ up: CGRect? = nil, _ side: CGRect? = nil) -> [Recipe] {
        return [Recipe(kind: kind, title: title, say: say, pose: "", box: up, head: nil, look: look, words: words),
                Recipe(kind: kind, title: title, say: say, pose: "", box: side, head: nil, look: look, words: words, wide: true)]
    }

    static let all: [Recipe] = [
        person(.halfBody, "Half body", "Hand in pocket, look down", 0.23, "Flash", ["street", "alley", "road", "car", "neon", "graffiti"]),
        person(.lookAway, "Look away", "Hand on chin, look away", 0.22, "Flash", ["park", "tree", "city", "night"]),
        person(.wallLean, "Lean on a wall", "Lean on the wall, look down", 0.23, "Flash", ["wall", "brick", "door", "concrete"]),
        person(.railing, "Lean on a rail", "Lean on the rail, look away", 0.17, "Old phone", ["railing", "bridge", "balcony", "handrail", "fence", "gate"]),
        person(.sitStep, "Sit down", "Sit down, arms on knees", 0.20, "Flash", ["stair", "stairs", "step", "steps", "bench", "chair", "curb"]),
        person(.hood, "Hood up", "Hood up, hold it with hands", 0.23, "Flash", ["storefront", "window", "parking"]),
        person(.closeUp, "Close up", "Tilt your head, no smile", 0.37, "Low light", ["cafe", "restaurant", "room", "interior"],
               CGRect(x: 0.14, y: 0.08, width: 0.72, height: 0.70), CGRect(x: 0.28, y: 0.06, width: 0.44, height: 0.70)),
        person(.fullBody, "Full body", "Stand still, look away", 0.12, "Old phone", ["path", "square", "platform", "crosswalk"],
               CGRect(x: 0.27, y: 0.10, width: 0.46, height: 0.70), CGRect(x: 0.35, y: 0.08, width: 0.30, height: 0.69)),
        person(.crouch, "Crouch down", "Crouch down, look away", 0.15, "Old phone", ["garden", "plant", "flower", "sidewalk"],
               CGRect(x: 0.22, y: 0.24, width: 0.56, height: 0.55), CGRect(x: 0.31, y: 0.20, width: 0.38, height: 0.56)),
        person(.pair, "Two people", "Heads close, no smile", 0.22, "Flash", [],
               CGRect(x: 0.10, y: 0.08, width: 0.80, height: 0.71), CGRect(x: 0.24, y: 0.06, width: 0.52, height: 0.70)),

        scene(.treat, "Food", "Put the food in the box", "Warm light",
              ["dessert", "food", "cake", "ice", "icecream", "cream", "pastry", "donut", "doughnut", "cookie", "candy", "chocolate", "drink",
               "coffee", "bread", "crepe", "waffle", "burger", "hamburger", "fruit", "noodle", "ramen", "sushi", "soup", "meal", "tableware"],
              CGRect(x: 0.15, y: 0.30, width: 0.70, height: 0.46), CGRect(x: 0.24, y: 0.24, width: 0.52, height: 0.52)),
        scene(.sign, "Sign", "Put the sign in the box", "Night lights", ["sign", "signage", "neon", "billboard", "poster"],
              CGRect(x: 0.20, y: 0.14, width: 0.60, height: 0.46), CGRect(x: 0.29, y: 0.12, width: 0.42, height: 0.54)),
        scene(.shopWindow, "Shop", "Put the shop in the box", "Night lights",
              ["shop", "store", "storefront", "florist", "market", "restaurant", "cafe", "bakery", "convenience"],
              CGRect(x: 0.10, y: 0.12, width: 0.80, height: 0.66), CGRect(x: 0.12, y: 0.08, width: 0.76, height: 0.68)),
        scene(.trainWindow, "Train", "Put the window in the box", "Hazy", ["train", "subway", "metro", "tram", "bus"],
              CGRect(x: 0.24, y: 0.18, width: 0.52, height: 0.58), CGRect(x: 0.28, y: 0.12, width: 0.44, height: 0.62)),
        scene(.corridor, "Hallway", "Put the far end in the box", "Old phone", ["corridor", "hallway", "tunnel", "passage", "aisle"],
              CGRect(x: 0.28, y: 0.20, width: 0.44, height: 0.40), CGRect(x: 0.31, y: 0.16, width: 0.38, height: 0.48)),
        scene(.mirror, "Mirror", "Put your outfit in the box", "Low light", ["mirror"],
              CGRect(x: 0.18, y: 0.09, width: 0.64, height: 0.69), CGRect(x: 0.30, y: 0.08, width: 0.40, height: 0.68)),
        scene(.vending, "Vending machine", "Put the machine in the box", "Night lights", ["vending"],
              CGRect(x: 0.22, y: 0.12, width: 0.56, height: 0.66), CGRect(x: 0.29, y: 0.08, width: 0.42, height: 0.68)),
        scene(.lantern, "Lamp", "Put the light in the box", "Night lights", ["lantern", "lamp", "streetlight", "chandelier", "candle"],
              CGRect(x: 0.26, y: 0.14, width: 0.48, height: 0.44), CGRect(x: 0.31, y: 0.12, width: 0.38, height: 0.52)),
        scene(.detail, "One thing", "Put one thing in the box", "Low light",
              ["flower", "statue", "clock", "bicycle", "motorcycle", "car", "toy", "shoe", "bag", "cat", "dog", "umbrella"],
              CGRect(x: 0.20, y: 0.18, width: 0.60, height: 0.54), CGRect(x: 0.29, y: 0.14, width: 0.42, height: 0.60)),
        scene(.shelves, "Shelves", "Fill the photo with shelves", "Old phone",
              ["shelf", "shelves", "bookshelf", "bookcase", "magazine", "library", "bookstore", "newsstand"]),
        scene(.station, "Station", "Show the big empty floor", "Hazy", ["station", "airport", "terminal", "escalator", "underground"]),
        scene(.street, "Street", "Fill the photo with street", "Low light", ["street", "road", "city", "cityscape", "building", "skyline", "sky", "sunset", "alley"]),
        scene(.view, "Nature view", "Fill the photo with the view", "Dark",
              ["waterfall", "forest", "mountain", "river", "lake", "ocean", "beach", "cliff", "canyon", "valley", "jungle", "landscape",
               "creek", "cave", "hill", "shore", "sea"]),
        scene(.crosswalk, "Crosswalk", "Fill the photo with stripes", "Old phone", ["crosswalk"])
    ].flatMap { $0 }

    static func of(_ kind: ShotKind, wide: Bool = false) -> Recipe {
        return all.first { $0.kind == kind && $0.wide == wide } ?? all[0]
    }
}

/// Picks one shot, keeps its box still, and says one thing at a time.
/// Not safe across threads: always call it on the same queue.
final class Director {
    private var mode = GuideMode.any
    private var wide = false
    private var plan: Plan?
    private var begun = 0.0          // When this shot was chosen
    private var topThen: ShotKind?   // Best picture without people when it was chosen
    private var topNow: ShotKind?
    private var otherSince: Double?
    private var used: Set<ShotKind> = []
    private var wantsAnother = false
    private var manual = false
    private var started: Double?
    private var lastTime: Double?

    private var heads: [CGRect] = []
    private var headLast = -10.0
    private var headSince: Double?
    private var pairSince: Double?

    private var goodSince: Double?
    private var badSince: Double?
    private var readySince = 0.0
    private var ready = false
    private var poseSince: Double?
    private var sentence = ""
    private var nextSentence = ""
    private var nextSince = 0.0
    private var sentenceSince = -10.0

    init() {}

    /// True while the shot on screen has a person in it.
    var directing: Bool { return plan?.head != nil }

    func reset() {
        plan = nil
        used = []
        wantsAnother = false
        manual = false
        started = nil
        lastTime = nil
        heads = []
        headLast = -10
        headSince = nil
        pairSince = nil
        otherSince = nil
        clearSteps()
    }

    /// The next reading gets a different shot.
    func another() { wantsAnother = true }

    func next(_ r: Reading) -> Advice {
        if let t = lastTime, r.time < t || r.time - t > 5 {
            let keep = wantsAnother
            reset()
            wantsAnother = keep
        }
        lastTime = r.time
        let want: GuideMode = r.people || r.solo ? .pose : r.scenes ? .scene : .any
        if want != mode || r.wide != wide || started == nil {
            mode = want
            wide = r.wide
            plan = nil
            used = []
            manual = false
            heads = []
            headSince = nil
            otherSince = nil
            started = r.time
            clearSteps()
        }
        readPeople(r)
        choose(r)
        guard let p = plan else { return Advice(text: "Looking for a good shot") }
        return p.head != nil ? guidePerson(r, p) : guideScene(r, p)
    }

    // MARK: People

    /// Vision boxes a face from brow to chin, so it is grown to a whole head.
    private func whole(_ f: CGRect) -> CGRect {
        return CGRect(x: f.minX - f.width * 0.08, y: f.minY - f.height * 0.40, width: f.width * 1.16, height: f.height * 1.5)
    }

    /// Someone looking down has no face to find, but still has shoulders.
    private func head(of b: CGRect) -> CGRect {
        let w = b.width * 0.42
        return CGRect(x: b.midX - w / 2, y: b.minY, width: w, height: min(b.height, w * (wide ? 1.7 : 0.95)))
    }

    private func readPeople(_ r: Reading) {
        guard mode != .scene else {
            heads = []
            headSince = nil
            return
        }
        let big = r.faces.map { $0.width }.max() ?? 0
        let least: CGFloat = mode == .pose ? 0.025 : 0.05
        var found = r.faces.filter { $0.width >= least && $0.width >= big * 0.5 }.map(whole)
        // Many faces without bodies are posters
        if mode == .any && r.bodies.isEmpty && r.faces.count >= 4 { found = [] }
        // Bodies without a face are people looking down or away
        for b in r.bodies where b.width >= least * 2 {
            let near = b.insetBy(dx: -0.03, dy: -0.05)
            if !r.faces.contains(where: { near.contains(CGPoint(x: $0.midX, y: $0.midY)) }) { found.append(head(of: b)) }
        }
        let widest = found.map { $0.width }.max() ?? 0
        found = found.filter { $0.width >= widest * 0.5 }
        if found.isEmpty {
            if r.time - headLast > 1.2 { heads = [] }
            if r.time - headLast > 0.8 { headSince = nil }
            pairSince = nil
            return
        }
        headLast = r.time
        if headSince == nil { headSince = r.time }
        heads = found.sorted { $0.width > $1.width }
        if found.count >= 2 { pairSince = pairSince ?? r.time } else { pairSince = nil }
    }

    // MARK: Choosing

    private func sure(_ r: Reading, _ words: [String]) -> Double {
        var best = 0.0
        for (name, value) in r.labels where value > best {
            let bits = name.lowercased().split(whereSeparator: { !$0.isLetter }).map(String.init)
            if bits.contains(where: { words.contains($0) || ($0.hasSuffix("s") && words.contains(String($0.dropLast()))) }) { best = value }
        }
        return best
    }

    /// Best first. `usual` decides when nothing is recognised.
    private func ranked(_ r: Reading, people: Bool) -> [(Recipe, Double)] {
        let list = Recipe.all.filter { $0.wide == wide && ($0.head != nil) == people && ($0.kind != .pair || heads.count >= 2)
            && !(r.front && !r.solo && [.fullBody, .crouch, .railing].contains($0.kind)) }
        var out: [(Recipe, Double)] = []
        for (i, x) in list.enumerated() {
            var fit = sure(r, x.words) - 0.002 * Double(i)
            if x.kind == .detail { fit = max(fit * 0.9, 0.20) }     // Always possible
            if x.kind == .street { fit *= 0.75 }                    // Nearly everything outside is a street
            if x.kind == .halfBody { fit = max(fit, 0.22) }
            if x.kind == .pair { fit = 1 }
            out.append((x, fit))
        }
        return out.sorted { $0.1 > $1.1 }
    }

    private func choose(_ r: Reading) {
        let somebody = headSince.map { r.time - $0 >= 0.8 } ?? false
        let scenes = ranked(r, people: false)
        topNow = scenes.first?.0.kind

        if wantsAnother {
            wantsAnother = false
            if let old = plan { used.insert(old.recipe.kind) }
            var people = mode == .pose || (mode == .any && !directing)
            if mode == .any && !heads.isEmpty { people = true }
            var list = ranked(r, people: people).filter { !used.contains($0.0.kind) }
            if list.isEmpty {
                used = plan.map { [$0.recipe.kind] } ?? []
                list = ranked(r, people: people).filter { !used.contains($0.0.kind) }
            }
            if let x = list.first?.0 { take(x, r, byHand: true) }
            return
        }
        guard let now = plan else {
            // Give the camera a moment to recognise the place
            guard !r.labels.isEmpty || r.time - (started ?? r.time) >= 1.5 else { return }
            let people = mode == .pose || (mode == .any && somebody)
            if let x = ranked(r, people: people).first?.0 { take(x, r, byHand: false) }
            return
        }
        // A person who stays gets a pose
        if mode == .any && somebody && now.head == nil && now.recipe.kind != .mirror {
            if let x = ranked(r, people: true).first?.0 { take(x, r, byHand: false) }
            return
        }
        if let s = pairSince, r.time - s > 1, now.head != nil, now.recipe.kind != .pair, !manual, !ready {
            take(Recipe.of(.pair, wide: wide), r, byHand: false)
            return
        }

        // The box stays where it is until the phone clearly looks at something else
        var different = false
        if now.head == nil {
            let best = scenes.first?.1 ?? 0
            different = topNow != topThen && topNow != now.recipe.kind && best >= 0.35
        } else if mode == .any && heads.isEmpty && (!manual || r.time - begun > 10) {
            different = r.time - headLast > 4
        }
        if !different || (ready && now.head != nil) {
            otherSince = nil
        } else {
            otherSince = otherSince ?? r.time
            if let s = otherSince, r.time - s >= 2.5, r.time - begun >= 6, let x = scenes.first?.0 {
                used = []
                take(x, r, byHand: false)
            }
        }
    }

    private func take(_ x: Recipe, _ r: Reading, byHand: Bool) {
        plan = Plan(recipe: x, head: x.head)
        begun = r.time
        topThen = topNow
        otherSince = nil
        manual = byHand
        clearSteps()
    }

    private func clearSteps() {
        goodSince = nil
        badSince = nil
        ready = false
        poseSince = nil
        sentence = ""
        nextSentence = ""
        sentenceSince = -10
    }

    // MARK: Guiding

    private func unit(_ v: Double) -> Double { return min(1, max(0, v)) }

    private func guidePerson(_ r: Reading, _ p: Plan) -> Advice {
        let box = p.recipe.box ?? CGRect(x: 0.2, y: 0.07, width: 0.6, height: 0.73)
        let right = p.head ?? box
        let you = r.front || r.solo
        guard let main = heads.first else {
            poseSince = nil
            let text = r.solo ? "Stand in front of the phone" : r.front ? "Put your face in the box" : "Put a person in the box"
            return answer(r, p, text, now: false, [Part(name: "Place", value: 0), Part(name: "Distance", value: 0)])
        }
        var x = main.midX, y = main.midY, tall = main.height
        if heads.count >= 2 && p.recipe.kind == .pair {
            x = (heads[0].midX + heads[1].midX) / 2
            y = (heads[0].midY + heads[1].midY) / 2
            tall = (heads[0].height + heads[1].height) / 2
        }
        let ratio = Double(tall / right.height)
        // Once good, small movements do not matter
        let ease: CGFloat = ready || poseSince != nil ? 0.07 : 0
        let across = x > box.minX + box.width * 0.18 - ease && x < box.maxX - box.width * 0.18 + ease
        let up = y > box.minY - 0.02 - ease && y < box.minY + box.height * (r.solo ? 0.75 : 0.55) + ease
        let low = ready || poseSince != nil ? 0.52 : 0.62
        let high = ready || poseSince != nil ? 1.85 : 1.55

        var text = ""
        if ratio < low {
            text = you ? "Come closer" : "Walk closer"
        } else if ratio > high {
            text = "Step back"
        } else if !across || !up {
            text = you ? "Put your face in the box" : "Put them in the box"
            if r.solo {
                // Facing the back camera, the left of the picture is their right
                if !across { text = (x > box.midX) != r.front ? "Step to your right" : "Step to your left" }
                else { text = y < box.midY ? "Bend your knees a little" : "Stand up tall" }
            }
        }
        let off = hypot(Double(x - right.midX), Double(y - right.midY))
        let parts = [Part(name: "Place", value: 1 - unit((off - 0.05) / 0.35)),
                     Part(name: "Distance", value: 1 - unit((max(ratio, 1 / max(ratio, 0.05)) - 1.15) / 1.2))]
        if text.isEmpty {
            // In the box: the pose, once, and then the photo
            if poseSince == nil { poseSince = r.time }
            if let s = poseSince, r.time - s < 1.6 { return answer(r, p, p.recipe.pose, now: false, parts) }
        } else if !ready {
            poseSince = nil
        }
        return answer(r, p, text, now: text.isEmpty, parts)
    }

    private func guideScene(_ r: Reading, _ p: Plan) -> Advice {
        let frame = CGRect(x: 0, y: 0, width: 1, height: 1)
        let bright = r.luma.sorted()
        let top = bright.isEmpty ? 0 : bright[bright.count * 98 / 100]
        let still = r.shake <= (ready ? 0.8 : 0.5)
        let box = p.recipe.box ?? frame
        let texture = spread(r.luma, box)
        var inside = 1.0
        var text = ""
        if top < (p.recipe.kind == .view ? 22 : 45) {
            text = "Too dark. Find a light"
        } else if p.recipe.box != nil {
            let near = box.insetBy(dx: ready ? -0.08 : -0.02, dy: ready ? -0.08 : -0.02)
            let things = r.salient.filter { near.contains(CGPoint(x: $0.midX, y: $0.midY)) }
            let size = things.map { Double(max($0.width / box.width, $0.height / box.height)) }.max() ?? 0
            if size >= (ready ? 0.3 : 0.4) {
                inside = 1
            } else if size > 0 {
                text = "Walk closer or zoom in"
                inside = 0.5
            } else {
                text = p.recipe.say
                inside = 0.2
            }
            // The camera does not know everything. After a while, trust the person
            if !text.isEmpty && r.time - begun > 5 && texture > 14 {
                text = ""
                inside = 0.7
            }
        }
        if text.isEmpty && texture < 7 { text = p.recipe.say }                         // A blank wall
        if text.isEmpty && !ready && r.time - begun < 1.6 { text = p.recipe.say }      // Time to read it
        if text.isEmpty && !still { text = "Hold still" }
        let parts = [Part(name: "Place", value: inside), Part(name: "Light", value: unit(top / 160))]
        return answer(r, p, text.isEmpty ? "" : text, now: text.isEmpty, parts)
    }

    /// How much there is to see in a box.
    private func spread(_ g: [Double], _ box: CGRect) -> Double {
        let cols = 48, rows = 64
        guard g.count == cols * rows else { return 0 }
        var n = 0.0, sum = 0.0, square = 0.0
        for y in max(0, Int(box.minY * 64))..<min(rows, max(1, Int(box.maxY * 64))) {
            for x in max(0, Int(box.minX * 48))..<min(cols, max(1, Int(box.maxX * 48))) {
                let v = g[y * cols + x]
                n += 1
                sum += v
                square += v * v
            }
        }
        guard n > 0 else { return 0 }
        return max(0, square / n - (sum / n) * (sum / n)).squareRoot()
    }

    /// Green comes after a short good moment and does not leave for a short bad one. Sentences stay long enough to read.
    private func answer(_ r: Reading, _ p: Plan, _ text: String, now good: Bool, _ parts: [Part]) -> Advice {
        if good {
            badSince = nil
            if goodSince == nil { goodSince = r.time }
            if !ready, let s = goodSince, r.time - s >= 0.35 {
                ready = true
                readySince = r.time
            }
        } else {
            goodSince = nil
            if badSince == nil { badSince = r.time }
            if ready, let s = badSince, r.time - s >= 0.8, r.time - readySince >= 1 { ready = false }
        }
        var a = Advice(plan: p, parts: parts)
        let value = parts.map { $0.value }.reduce(0, +) / Double(max(1, parts.count))
        a.ready = ready
        a.score = ready ? 85 + Int(15 * value) : min(84, Int(30 + 54 * value))
        if ready {
            a.text = "Perfect. Take it"
            sentence = ""
            sentenceSince = -10
            return a
        }
        let want = text.isEmpty ? (sentence.isEmpty ? p.recipe.say : sentence) : text
        if want != nextSentence {
            nextSentence = want
            nextSince = r.time
        }
        if sentence.isEmpty || (want != sentence && r.time - nextSince >= 0.35 && r.time - sentenceSince >= 1.2) {
            sentence = want
            sentenceSince = r.time
        }
        a.text = sentence
        return a
    }
}
