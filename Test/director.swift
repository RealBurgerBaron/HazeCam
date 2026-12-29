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
let places: [(String, Double, (Double, Double) -> Double)] = [
    ("dark street, lamp left", 0, { x, y in 28 + (y > 0.6 ? 14 : 0) + lamp(x, y, 0.2, 0.15, 0.06) }),
    ("brick wall right", 0, { x, y in x > 0.66 ? 95 + (Int(y * 32) % 2 == 0 ? 22 : 0) : 18 }),
    ("lit doorway", 0, { x, y in x > 0.35 && x < 0.72 && y > 0.18 && y < 0.95 ? 130 : 8 }),
    ("plain wall", 0, { _, _ in 120 }),
    ("day street", 0, { x, y in y < 0.35 ? 215 : 110 + 50 * sin(x * 40) * cos(y * 33) }),
    ("steps", 0, { _, y in 60 + (Int(y * 14) % 2 == 0 ? 45 : 0) }),
    ("looking down at floor", 45, { _, _ in 35 }),
    ("lamp dead centre", 0, { x, y in 25 + lamp(x, y, 0.5, 0.22, 0.09) })
]
var good = 0
for (name, pitch, f) in places {
    let d = Director()
    var r = Reading(luma: grid(f))
    r.people = true; r.roll = 0; r.pitch = pitch
    var kinds: [String] = []
    var a = d.next(r)
    for _ in 0..<40 {
        r.time += 0.2
        r.luma = grid { x, y in f(x + (rnd.next() - 0.5) * 0.02, y) + (rnd.next() - 0.5) * 12 }
        a = d.next(r)
        let k = a.plan?.recipe.kind.rawValue ?? "none"
        if kinds.last != k { kinds.append(k) }
    }
    let emptyText = a.text, emptyReady = a.ready
    // Walk in from the wrong place at the wrong size
    var cx = 0.8, cy = 0.55, h = 0.07, roll = 0.0, steps = 0, texts: [String] = [], flick = 0, was = false
    while steps < 150 {
        r.time += 0.2
        let w = h * 1.25
        r.faces = [CGRect(x: cx - w / 2 + (rnd.next() - 0.5) * 0.012, y: cy - h / 2 + (rnd.next() - 0.5) * 0.012, width: w, height: h)]
        r.roll = roll
        a = d.next(r)
        if texts.last != a.text { texts.append(a.text) }
        if was && !a.ready { flick += 1 }
        was = a.ready
        if a.ready && steps > 0 { if flick == 0 { break } }
        switch a.move {
        case .left: cx += 0.012
        case .right: cx -= 0.012
        case .up: cy += 0.012
        case .down: cy -= 0.012
        case .stay:
            let t = a.text.lowercased()
            if t.contains("closer") { h += 0.006 }
            if t.contains("back") { h -= 0.006 }
            if t.contains("crooked") { roll -= 1 } else if t.contains("tilt") { roll += 1 }
        }
        steps += 1
    }
    if a.ready { good += 1 }
    var next: [String] = []
    r.faces = []
    for _ in 0..<4 { d.another(); r.time += 2; next.append(d.next(r).plan?.recipe.kind.rawValue ?? "none") }
    let p = a.plan?.head ?? .zero
    print("\(name): plan \(kinds) empty '\(emptyText)' ready \(emptyReady) | \(a.ready ? "READY" : "stuck") after \(steps) score \(a.score) flicker \(flick)")
    print("   head", String(format: "%.2f %.2f %.2f %.2f", p.minX, p.minY, p.width, p.height), "steps", texts)
    print("   another", next, "parts", a.parts.map { "\($0.name) \(Int($0.value * 100))" })
}
// Lamp that stays behind the head wherever the friend goes: must never be ready
do {
    let d = Director(); var r = Reading(luma: grid { x, y in 20 + lamp(x, y, 0.45, 0.2, 0.12) }); r.people = true; r.roll = 8
    var kinds = Set<String>(), bad = 0
    for i in 0..<150 { r.time += 0.2; let a = d.next(r); if let h = a.plan?.head { r.faces = i > 10 ? [h] : [] }; kinds.insert(a.plan?.recipe.kind.rawValue ?? "none"); if a.ready { bad += 1 } }
    print("lamp behind: ideas tried", kinds, "ready frames", bad)
}
// Follow the aim box: a lamp in a dark street, the phone turns towards the box
for start in [(0.8, 0.7), (0.15, 0.2), (0.5, 0.5), (0.85, 0.15)] {
    let d = Director(); var at = start; var said: [String] = []; var done = -1; var name = ""
    for i in 0..<120 {
        let c = at
        var r = Reading(luma: grid { x, y in 18 + lamp(x, y, c.0, c.1, 0.06) }); r.roll = 6; r.time = Double(i) * 0.2
        r.labels = ["street": 0.6]; r.scenes = true
        let a = d.next(r)
        if said.last != a.text { said.append(a.text) }
        name = a.thing ?? name
        if a.ready { done = i; break }
        if let p = a.aim, i > 8 { at = (at.0 - (Double(p.x) - 0.5) * 0.12, at.1 - (Double(p.y) - 0.5) * 0.12) }
    }
    print("aim from", start, done < 0 ? "NOT READY" : "ready after \(done)", "lamp ends at", at, name, said)
}
// Places without people, with and without labels
for (n, l, f) in [("bare brick wall", [String: Double](), { (x: Double, y: Double) -> Double in 90 + (Int(y * 32) % 2 == 0 ? 25 : 0) }),
                  ("lit shop", ["storefront": 0.6], { (x: Double, y: Double) -> Double in x > 0.15 && x < 0.75 && y > 0.2 && y < 0.9 ? 150 + lamp(x, y, 0.4, 0.3, 0.05) : 10 }),
                  ("book shelf", ["bookshelf": 0.8], { (x: Double, y: Double) -> Double in 90 + 70 * sin(x * 60) * (Int(y * 8) % 2 == 0 ? 1 : 0.6) })] as [(String, [String: Double], (Double, Double) -> Double)] {
    let d = Director(); var r = Reading(luma: grid(f)); r.roll = 5; r.scenes = true; var a = d.next(r)
    for i in 0..<30 { r.time += 0.2; if i > 5 { r.labels = l }; a = d.next(r) }
    print("place", n, "->", a.plan?.recipe.title ?? "none", "|", a.title, "|", a.text, a.score, a.ready)
}
// "For you": the background decides between a pose and a filler picture, upright and sideways
let night: (Double, Double) -> Double = { x, y in 20 + lamp(x, y, 0.8, 0.3, 0.05) }
let flatDay: (Double, Double) -> Double = { x, y in 120 + 20 * sin(x * 9) * cos(y * 7) }
for wide in [false, true] {
    for (n, l, f) in [("alley at night", ["street": 0.5, "alley": 0.6], night), ("brick wall", ["brick": 0.7, "wall": 0.5], flatDay), ("food", ["food": 0.8, "dessert": 0.6], flatDay),
                      ("nature", ["waterfall": 0.6, "cliff": 0.5, "forest": 0.5], night), ("shop", ["storefront": 0.6, "flower": 0.5], night),
                      ("steps", ["stairs": 0.7], flatDay), ("hallway", ["corridor": 0.6, "hallway": 0.6], flatDay), ("mirror", ["mirror": 0.7], flatDay)] as [(String, [String: Double], (Double, Double) -> Double)] {
        let d = Director(); var r = Reading(luma: grid(f)); r.wide = wide; r.roll = 4
        var a = d.next(r)
        for i in 0..<25 { r.time += 0.2; if i > 5 { r.labels = l }; a = d.next(r) }
        var ideas: [String] = []
        for _ in 0..<4 { d.another(); r.time += 0.2; let b = d.next(r); ideas.append(b.plan?.recipe.kind.rawValue ?? "none") }
        print("for you", wide ? "wide" : "upright", n, "->", a.plan?.recipe.kind.rawValue ?? "none", a.plan?.recipe.wide == wide ? "" : "WRONG SHAPE", "then", ideas)
    }
}
// Alone: only steps the person can follow
do {
    let d = Director(); var r = Reading(luma: grid(night)); r.people = true; r.solo = true; r.roll = 1
    var face = CGRect(x: 0.1, y: 0.3, width: 0.08, height: 0.08), said: [String] = [], done = -1
    for i in 0..<150 {
        r.time += 0.2; if i > 5 { r.faces = [face] }
        let a = d.next(r); if said.last != a.text { said.append(a.text) }
        if a.ready { done = i; break }
        if i > 5, let h = a.plan?.head {
            face.origin.x += (h.minX - face.minX) * 0.06; face.origin.y += (h.minY - face.minY) * 0.06
            face.size.width += (h.width - face.width) * 0.06; face.size.height += (h.height - face.height) * 0.06
        }
    }
    print("alone: ready after", done, said)
}
print("reached the shot in \(good) of \(places.count) places")
