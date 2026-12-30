import CoreImage
import CoreGraphics
import Foundation

// A pretend friend follows the instructions. Does the guide get them to the shot?
let C = Coach.cols, R = Coach.rows
struct Rand { var s: UInt64 = 7; mutating func next() -> Double { s = s &* 6364136223846793005 &+ 1442695040888963407; return Double(s >> 33) / Double(1 << 31) } }
var rnd = Rand()
func grid(_ f: (Double, Double) -> Double) -> [Double] {
    var o: [Double] = []
    for y in 0..<R { for x in 0..<C { o.append(max(0, min(255, f((Double(x) + 0.5) / Double(C), (Double(y) + 0.5) / Double(R))))) } }
    return o
}
func lamp(_ x: Double, _ y: Double, _ cx: Double, _ cy: Double, _ r: Double) -> Double { 255 * exp(-((x - cx) * (x - cx) + (y - cy) * (y - cy)) / (r * r)) }

/// What Vision would say about each picture without people
let real: [ShotKind: String] = [.treat: "food", .sign: "street_sign", .shopWindow: "storefront", .trainWindow: "train_real", .corridor: "tunnel", .mirror: "camera",
    .vending: "refrigerator", .lantern: "lamppost", .detail: "statue", .shelves: "bookshelf", .station: "train_station", .street: "cityscape", .view: "forest", .crosswalk: "crosswalk"]
let busy = grid { x, y in 90 + 60 * sin(x * 20) * cos(y * 17) }
/// The part inside the box carries the name only when the thing is in it
func peek(_ r: inout Reading, _ a: Advice) {
    guard let b = a.plan?.recipe.box, a.plan?.head == nil else { r.inBox = nil; return }
    let c = r.salient.first.map { CGPoint(x: $0.midX, y: $0.midY) } ?? .zero
    r.inBox = b.contains(c) ? r.labels : [:]
}

func check(_ name: String, _ ok: Bool) { print(ok ? "ok  " : "BAD ", name) }

// Every shot: put the person or thing in the box, step by step, with a shaky hand
var good = 0, all = 0
// Pictures without people twice: with the rules, and with the trained classifier's view
for (x, trained) in Recipe.all.filter({ $0.kind != .pair }).flatMap({ x in x.head == nil ? [(x, false), (x, true)] : [(x, false)] }) {
    all += 1
    let d = Director()
    var r = Reading(luma: grid { x, y in 90 + 60 * sin(x * 20) * cos(y * 17) })
    r.wide = x.wide; r.people = x.head != nil; r.scenes = x.head == nil
    if let w = x.words.first ?? real[x.kind] { r.labels = [w: 0.9] }
    if trained { r.fits = [x.kind: 0.8] }
    var a = d.next(r)
    for _ in 0..<6 { r.time += 0.2; a = d.next(r) }
    for _ in 0..<30 where a.plan?.recipe.kind != x.kind { d.another(); r.time += 0.2; a = d.next(r) }
    let started = a.plan?.recipe.kind == x.kind
    let box = x.box ?? CGRect(x: 0, y: 0, width: 1, height: 1)
    var cx = 0.05, cy = 0.95, h = 0.06, said: [String] = [], flick = 0, was = false, first = -1, sureAt = -1, early = false, boxes = Set<String>()
    for i in 0..<120 {
        r.time += 0.2
        let jx = (rnd.next() - 0.5) * 0.02, jy = (rnd.next() - 0.5) * 0.02
        if let head = x.head {
            r.faces = [CGRect(x: cx - h / 2 + jx, y: cy - h / 2 + jy, width: h * 0.9, height: h)]
            if i > 5 { cx += (Double(head.midX) - cx) * 0.08; cy += (Double(head.midY) - cy) * 0.08; h += (Double(head.height) / 1.5 - h) * 0.05 }
        } else {
            r.salient = [CGRect(x: cx - 0.2 + jx, y: cy - 0.2 + jy, width: 0.4, height: 0.4)]
            if i > 5 { cx += (Double(box.midX) - cx) * 0.08; cy += (Double(box.midY) - cy) * 0.08 }
        }
        peek(&r, a)
        if trained { r.boxFits = (r.inBox ?? [:]).isEmpty ? [:] : [x.kind: 0.8]; r.inBox = r.inBox.map { _ in [:] } }
        a = d.next(r)
        if said.last != a.text { said.append(a.text) }
        if a.sure && sureAt < 0 { sureAt = i }
        if a.sure && x.head == nil && !box.insetBy(dx: -0.12, dy: -0.12).contains(CGPoint(x: cx, y: cy)) { early = true }
        boxes.insert("\(a.plan?.recipe.box ?? .zero)")
        if was && !a.ready { flick += 1 }
        was = a.ready
        if a.ready && first < 0 { first = i }
    }
    let ok = started && a.ready && a.sure && !early && flick == 0 && boxes.count == 1 && said.count <= 8 && said.allSatisfy { $0.count <= 28 }
    if ok { good += 1 }
    print(ok ? "ok " : "BAD", trained ? "trained" : "rules  ", x.wide ? "wide" : "up  ", x.kind, "green after", Double(first) * 0.2, "s, sure after", Double(sureAt) * 0.2, "s, boxes", boxes.count, "lost green", flick, said)
}
// The box must not move while the camera's guesses jump around
do {
    let d = Director(); var r = Reading(luma: grid { x, y in 90 + 60 * sin(x * 20) * cos(y * 17) }); r.scenes = true
    var kinds: [String] = []
    for i in 0..<300 {
        r.time += 0.2
        r.labels = i % 3 == 0 ? ["food": 0.5] : i % 3 == 1 ? ["street_sign": 0.55] : ["cityscape": 0.6]
        r.salient = [CGRect(x: rnd.next() * 0.6, y: rnd.next() * 0.6, width: 0.1 + rnd.next() * 0.3, height: 0.1 + rnd.next() * 0.3)]
        let k = d.next(r).plan?.recipe.kind.rawValue ?? "none"
        if kinds.last != k { kinds.append(k) }
    }
    print("jumpy camera for 60 s, boxes shown:", kinds)
    check("box stays with a jumpy camera", kinds.filter { $0 != "none" }.count == 1)
}
// The detector flickers and names wobble: still one box
do {
    let d = Director(); var r = Reading(luma: busy); r.scenes = true
    var kinds: [String] = [], lost = 0, was = false
    for i in 0..<300 {
        r.time += 0.2
        r.labels = ["automobile": 0.5, "car": 0.5 + rnd.next() * 0.3, "street": 0.3 + rnd.next() * 0.5]
        r.things = i % 5 == 4 ? (i % 2 == 0 ? [] : [Found(name: "bowl", box: CGRect(x: 0.3, y: 0.3, width: 0.4, height: 0.3), confidence: 0.6)])
            : [Found(name: "car", box: CGRect(x: 0.28 + rnd.next() * 0.03, y: 0.3, width: 0.45, height: 0.3), confidence: 0.6 + rnd.next() * 0.4)]
        let a = d.next(r), k = a.plan?.recipe.kind.rawValue ?? "none"
        if kinds.last != k { kinds.append(k) }
        if was && !a.sure { lost += 1 }
        was = a.sure
    }
    print("flickering detector for 60 s:", kinds, "lost sure", lost, d.next(r).text)
    check("box and green stay with a flickering detector", kinds.filter { $0 != "none" } == ["detail"] && lost == 0 && was)
}
// Pointing at something new: every pair of shots must switch within 4 s, and not stay green
do {
    let scenes = ShotKind.allCases.filter { real[$0] != nil }
    var slowest = 0.0, missed: [String] = []
    for from in scenes { for to in scenes where from != to {
        let d = Director(); var r = Reading(luma: busy); r.scenes = true
        var a = Advice()
        for (kind, n) in [(from, 40), (to, 40)] {
            r.labels = [real[kind]!: 0.8]
            r.salient = [(a.plan?.recipe.box ?? CGRect(x: 0.3, y: 0.3, width: 0.4, height: 0.4)).insetBy(dx: 0.05, dy: 0.05)]
            var took = -1.0
            for i in 0..<n {
                r.time += 0.2; r.inBox = r.labels; a = d.next(r)
                if took < 0 && a.plan?.recipe.kind == to { took = Double(i + 1) * 0.2 }
            }
            if kind == to { if took < 0 || took > 4 { missed.append("\(from)->\(to) \(took)") }; slowest = max(slowest, took) }
        }
    } }
    print("new scene: slowest switch", slowest, "s, too slow:", missed)
    check("switches within 4 s", missed.isEmpty)
}
// Honest green
do {
    func after(_ seconds: Double, _ set: (inout Reading) -> Void) -> Advice {
        let d = Director(); var r = Reading(luma: busy); r.scenes = true; set(&r)
        var a = Advice(); for _ in 0..<Int(seconds * 5) { r.time += 0.2; a = d.next(r) }
        return a
    }
    let bike = CGRect(x: 0.3, y: 0.3, width: 0.4, height: 0.3)
    var a = after(6) { $0.things = [Found(name: "bicycle", box: bike, confidence: 0.9)] }
    check("bike in the box is sure", a.sure && a.text == "Take it")
    a = after(3) { $0.things = [Found(name: "bicycle", box: CGRect(x: 0, y: 0.75, width: 0.35, height: 0.25), confidence: 0.9)] }
    check("bike outside is asked for by name: \(a.text)", !a.ready && a.text == "Put the bike in the box")
    a = after(9) { $0.things = [Found(name: "bicycle", box: CGRect(x: 0, y: 0.75, width: 0.35, height: 0.25), confidence: 0.9)] }
    check("bike outside after 9 s may be taken, not sure", a.ready && !a.sure && a.text == "Looks okay. Take it")
    a = after(9) { $0.salient = [bike] }
    check("unknown thing in the box is never sure", a.ready && !a.sure)
    a = after(9) { $0.labels = ["food": 0.9]; $0.inBox = [:]; $0.salient = [bike] }
    check("food in the picture but not in the box is not sure", a.ready && !a.sure)
    a = after(9) { $0.labels = ["sky": 0.5, "outdoor": 0.5] }
    check("a full picture nobody can name is not sure", a.ready && !a.sure)
}
// For you: empty places give a filler, a person who stays gives a pose
for (n, l) in [("food", ["food": 0.8]), ("vending machine", ["atm": 0.4, "sign": 0.3]), ("unknown", [:]), ("shop", ["storefront": 0.6]), ("nature", ["waterfall": 0.7]),
               ("hallway", ["door": 0.8]), ("lamp", ["lamp": 0.6]), ("crosswalk", ["crosswalk": 0.6, "street": 0.6])] as [(String, [String: Double])] {
    let d = Director(); var r = Reading(luma: grid { x, y in 90 + 60 * sin(x * 20) * cos(y * 17) }); r.labels = l
    var a = d.next(r)
    for _ in 0..<12 { r.time += 0.2; a = d.next(r) }
    let empty = a.plan?.recipe.kind.rawValue ?? "none", say = a.text
    r.faces = [CGRect(x: 0.4, y: 0.2, width: 0.18, height: 0.14)]
    for _ in 0..<12 { r.time += 0.2; a = d.next(r) }
    print("for you", n, "->", empty, "|", say, "| person walks in ->", a.plan?.recipe.kind.rawValue ?? "none")
}
// Looking down: no face, only a body, with a stranger's face far behind
do {
    let d = Director(); var r = Reading(luma: grid { x, _ in x * 200 }); r.people = true
    r.bodies = [CGRect(x: 0.25, y: 0.12, width: 0.5, height: 0.6)]; r.faces = [CGRect(x: 0.88, y: 0.3, width: 0.03, height: 0.03)]
    var said: [String] = [], a = d.next(r)
    for _ in 0..<25 { r.time += 0.2; a = d.next(r); if said.last != a.text { said.append(a.text) } }
    print("looking down:", said, a.ready)
}
// Alone in front of the phone
do {
    let d = Director(); var r = Reading(luma: grid { x, _ in x * 200 }); r.people = true; r.solo = true
    var cx = 0.1, h = 0.05, said: [String] = [], done = -1
    for i in 0..<150 {
        r.time += 0.2; if i > 10 { r.faces = [CGRect(x: cx, y: 0.25, width: h, height: h)] }
        let a = d.next(r); if said.last != a.text { said.append(a.text) }
        if a.ready { done = i; break }
        if a.text.contains("closer") { h += 0.006 }
        if a.text.contains("your left") { cx += 0.015 }
        if a.text.contains("your right") { cx -= 0.015 }
    }
    print("alone: ready after", done, said)
}
print("zoom crop:", { () -> String in
    let d = try! Data(contentsOf: URL(fileURLWithPath: "Test/demo.jpg")), a = CIImage(data: d)!.extent, b = CIImage(data: Untouched.crop(d, zoom: 2)!)!.extent
    return "\(a.size) to \(b.size)" }())
// Automatic filter against the best filter of 33 reference photos
let refs: [(ShotKind, String, Double, Double, Double, Double, [String])] = [
    (.wallLean, "Flash", 25, 11.2, 0.046, 50, ["street", "brick"]),
    (.halfBody, "Flash", 25, 6.9, 0.112, 101, ["alley", "brick", "lamp"]),
    (.halfBody, "Flash", 25, 13.1, 0.127, 78, ["street", "billboards", "sign", "car"]),
    (.halfBody, "Low light", 25, 12.0, 0.013, 55, ["fence"]),
    (.sitStep, "Low light", 25, 12.0, 0.021, 59, ["balcony", "street", "crosswalk"]),
    (.pair, "Low light", 25, 14.8, 0.035, 41, ["stairs", "building"]),
    (.shopWindow, "Warm light", 25, 36.3, 0.013, 65, ["interior_shop", "flower", "plant", "lamp"]),
    (.halfBody, "Night lights", 25, 15.5, 0.059, 81, ["street", "umbrella", "night_sky", "storefront"]),
    (.corridor, "Old phone", 2.5, 13.3, 0.042, 99, ["path", "tunnel", "door"]),
    (.lookAway, "Night lights", 25, 20.2, 0.02, 32, ["street", "bicycle", "flower", "restaurant"]),
    (.pair, "Flash", 25, 4.1, 0.019, 68, ["fence", "brick", "plant"]),
    (.sitStep, "Flash", 25, 13.0, 0.001, 56, ["alley", "motorcycle", "chair"]),
    (.railing, "Flash", 25, 11.4, 0.006, 37, ["bridge", "fence", "street"]),
    (.hood, "Flash", 25, 5.9, 0.024, 101, ["brick", "window", "door"]),
    (.mirror, "Low light", 2.5, 6.3, 0.048, 38, ["camera", "interior_room", "shoes"]),
    (.halfBody, "Flash", 0.2, 11.6, 0.118, 149, ["alley", "brick", "street"]),
    (.railing, "Old phone", 0.2, 0.5, 0.119, 131, ["path", "bridge", "fence", "tree"]),
    (.hood, "Flash", 13, 3.9, 0.061, 47, ["street", "motorcycle", "building"]),
    (.lookAway, "Flash", 25, 10.9, 0.032, 23, ["park", "tree", "foliage"]),
    (.sitStep, "Foggy flash", 25, -14.4, 0.085, 138, ["stairs", "brick", "haze"]),
    (.sitStep, "Flash", 25, 22.2, 0.006, 48, ["stairs", "fence", "fence"]),
    (.closeUp, "Warm light", 2, 23.2, 0.101, 76, ["restaurant", "interior_room", "window"]),
    (.view, "Dark", 0.2, 5.3, 0.004, 35, ["canyon", "cliff", "river", "bridge", "tree"]),
    (.view, "Dark", 2.5, -4.1, 0.0, 29, ["canyon", "waterfall", "river", "tree"]),
    (.crouch, "Hazy", 0.2, 10.1, 0.026, 76, ["street", "fence", "plant", "blossom"]),
    (.station, "Hazy", 2.5, 16.5, 0.031, 93, ["train_station", "escalator", "arch"]),
    (.halfBody, "Cold blue", 2.5, -17.8, 0.046, 84, ["street", "building", "sky", "tree"]),
    (.treat, "Warm light", 2.5, 33.0, 0.032, 99, ["baked_goods", "cake", "ice"]),
    (.shelves, "Old phone", 2.5, 20.7, 0.018, 125, ["magazine", "bookshelf", "interior_shop"]),
    (.trainWindow, "Hazy", 0.2, 3.1, 0.049, 70, ["train", "window", "sky"]),
    (.shopWindow, "Night lights", 25, 7.9, 0.018, 68, ["flower", "plant", "lamp"]),
    (.shelves, "Warm light", 2.5, 16.2, 0.025, 87, ["magazine", "bookshelf", "library"]),
    (.sign, "Night lights", 25, 12.2, 0.023, 34, ["storefront", "sign"])
]
var agreed = 0
for (kind, best, light, warmth, glare, middle, words) in refs {
    var labels: [String: Double] = [:]
    for w in words { labels[w] = 0.6 }
    let recipe = Recipe.of(kind)
    let got = AutoLook.choose(AutoLook.Sight(light: light, warmth: warmth, glare: glare, middle: middle, labels: labels), Plan(recipe: recipe, head: recipe.head))
    if got == best { agreed += 1 } else { print("auto filter:", kind, words, "best", best, "got", got) }
}
print("auto filter agrees on", agreed, "of", refs.count)
// The unedited photo must stand the same way up as the phone's own
do {
    let own = CIImage(contentsOf: URL(fileURLWithPath: "Test/demo.jpg"))!
    let upright = own.cropped(to: CGRect(x: 0, y: 0, width: floor(own.extent.height * 0.75), height: own.extent.height))
    var good = 0
    for way in [CGImagePropertyOrientation.up, .right, .down, .left] {
        if let back = Untouched.fit(upright.oriented(way), like: upright), back.extent.height > back.extent.width { good += 1 }
    }
    let other = upright.applyingFilter("CIColorInvert")
    print("unedited photo: turned back", good, "of 4, refuses a different picture:", Untouched.fit(other, like: upright) == nil)
}
// Photos must survive a full phone, refused access and the app closing halfway
do {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let box = Outbox(folder: dir)
    let photo = Data((0..<500_000).map { UInt8($0 % 251) })
    var jobs: [Outbox.Job] = []
    for i in 0..<20 { jobs.append(.init(id: "p\(i)", look: "Flash", strength: 1, dated: false, taken: Date(timeIntervalSince1970: Double(1000 - i)))) }
    let stored = jobs.allSatisfy { box.add(photo, $0) }
    let again = Outbox(folder: dir)  // As after a restart
    let back = again.waiting()
    let same = back.count == 20 && back.first?.id == "p19" && again.original(back[0]) == photo
    for j in back.prefix(19) { again.remove(j) }
    try! Data("half".utf8).write(to: dir.appendingPathComponent("broken.json"))
    let left = again.waiting()
    print("photo safety: stored", stored, "all 20 back after restart, oldest first", same, "left after saving 19:", left.count, "broken file cleaned:", !FileManager.default.fileExists(atPath: dir.appendingPathComponent("broken.json").path))
    let bad = Outbox(folder: URL(fileURLWithPath: "/nowhere/at/all"))
    print("photo safety: full phone is noticed:", !bad.add(photo, jobs[0]))
    let day = Date(timeIntervalSince1970: 1_799_300_000)
    let plist = try! PropertyListSerialization.data(fromPropertyList: ["ExpirationDate": day], format: .xml, options: 0)
    print("expiry read:", Expiry.date(in: Data([48, 130, 1, 2]) + plist + Data([1, 2, 3])) == day, Expiry.text(day) ?? "", "| no profile:", Expiry.date(in: Data([1, 2])) == nil)
}
print("shots that work:", good, "of", all)
