import CoreGraphics
import Foundation

// Shows each photo to the shot director for some seconds and compares its choice with what the photo was searched for.
// Usage: study folder, Sense.bin or "-" for the old rules, part of the photos, and a file for the classifier's numbers
let study = CommandLine.arguments[1]
let whole = try! JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: study + "/seen.json"))) as! [String: Any]
let size = (whole["size"] as! NSNumber).intValue, prints = try! Data(contentsOf: URL(fileURLWithPath: study + "/prints.f16"))
let sense = CommandLine.arguments[2] == "-" ? nil : Sense(file: URL(fileURLWithPath: CommandLine.arguments[2]))
var everything = whole["rows"] as! [[String: Any]]
for i in 0..<everything.count { everything[i]["at"] = i }
func full(_ h: UInt16) -> Float {
    let sign: Float = h & 0x8000 == 0 ? 1 : -1, e = UInt32(h >> 10) & 31, m = UInt32(h & 1023)
    return sign * (e == 0 ? Float(m) / 16_777_216 : Float(bitPattern: (e + 112) << 23 | m << 13))
}
func numbers(_ p: [String: Any]) -> [Float] {
    let i = p["at"] as! Int
    return prints[(i * size * 2)..<((i + 1) * size * 2)].withUnsafeBytes { b in (0..<size).map { full(b.loadUnaligned(fromByteOffset: $0 * 2, as: UInt16.self)) } }
}
let rows = everything.filter { $0["part"] as! String == CommandLine.arguments[3] && $0["luma"] != nil && $0["kind"] as! String != "none" }
print("classifier:", sense != nil, "photos:", rows.count)
struct Rand { var s: UInt64 = 7; mutating func next() -> Double { s = s &* 6364136223846793005 &+ 1442695040888963407; return Double(s >> 33) / Double(1 << 31) } }
var rnd = Rand()
func box(_ a: Any) -> CGRect {
    let n = (a as! [Any]).map { ($0 as! NSNumber).doubleValue }
    return CGRect(x: n[0] + (rnd.next() - 0.5) * 0.02, y: n[1] + (rnd.next() - 0.5) * 0.02, width: n[2], height: n[3])
}
func exact(_ a: Any) -> CGRect { let n = (a as! [Any]).map { ($0 as! NSNumber).doubleValue }; return CGRect(x: n[0], y: n[1], width: n[2], height: n[3]) }
func boxes(_ a: Any?) -> [CGRect] { ((a as? [Any]) ?? []).map(box) }
/// A live camera is less steady than a photo: confidence wobbles and names drop out now and then
func shaky(_ a: Any?) -> [String: Double] {
    var o: [String: Double] = [:]
    for (k, v) in ((a as? [String: Any]) ?? [:]).sorted(by: { $0.key < $1.key }) where rnd.next() > 0.08 { o[k] = min(1, max(0, (v as! NSNumber).doubleValue * (0.85 + 0.3 * rnd.next()))) }
    return o
}
func fill(_ r: inout Reading, _ p: [String: Any], _ step: Int, _ kind: String?) {
    r.wide = p["wide"] as! Bool
    r.luma = (p["luma"] as! [Any]).map { ($0 as! NSNumber).doubleValue }
    if step % 8 == 0 { // The slow look
        r.labels = shaky(p["labels"])
        r.salient = boxes(p["salient"])
        r.texts = boxes(p["texts"])
        r.inBox = kind.flatMap { (p["inBox"] as! [String: Any])[$0] }.map(shaky)
    }
    if step % 3 == 0 {
        r.things = (p["things"] as! [[String: Any]]).filter { _ in rnd.next() > 0.08 }.map { Found(name: $0["name"] as! String, box: box($0["box"]!), confidence: ($0["sure"] as! NSNumber).doubleValue) }
    }
    if step % 8 == 0, let s = sense {
        r.fits = s.fits(print: numbers(p), labels: r.labels, things: r.things, texts: r.texts, wide: r.wide)
        r.boxFits = r.inBox.map { s.fits(print: nil, labels: $0, things: [], texts: [], wide: r.wide) }
    }
}
struct Result { var want = "", got = "", ready = false, sure = false, boxes = 0, row: [String: Any] = [:] }
var results: [Result] = []
for p in (0..<4).flatMap({ _ in rows }) { // Four tries each, with different wobble
    let d = Director()
    var r = Reading(luma: []); r.scenes = true
    var a = Advice(), seen: [String] = []
    for i in 0..<50 {
        r.time += 0.2
        fill(&r, p, i, a.plan?.recipe.kind.rawValue)
        a = d.next(r)
        if let k = a.plan?.recipe.kind.rawValue, seen.last != k { seen.append(k) }
    }
    let sure = a.sure
    results.append(Result(want: p["kind"] as! String, got: a.plan?.recipe.kind.rawValue ?? "none", ready: a.ready, sure: sure, boxes: seen.count, row: p))
}
func percent(_ a: Int, _ b: Int) -> String { b == 0 ? "-" : "\(a) of \(b) (\(Int((Double(a) / Double(b) * 100).rounded()))%)" }
func sums(_ name: String, _ s: [Result]) {
    let right = s.filter { $0.want == $0.got }, sure = s.filter { $0.sure }
    print("\(name): right shot \(percent(right.count, s.count)); green as sure \(percent(sure.count, s.count)), of those right \(percent(sure.filter { $0.want == $0.got }.count, sure.count)); photo allowed \(percent(s.filter { $0.ready }.count, s.count)); box changed on \(s.filter { $0.boxes > 1 }.count)")
}
let tuning = results
sums(CommandLine.arguments[3], tuning)
var kinds: [String] = []
for r in results where !kinds.contains(r.want) { kinds.append(r.want) }
func table(_ s: [Result]) {
    for k in kinds {
        let mine = s.filter { $0.want == k }
        var n: [String: Int] = [:]
        for r in mine { n[r.got, default: 0] += 1 }
        let sure = mine.filter { $0.sure }.count, bad = mine.filter { $0.sure && $0.got != k }.count
        let other = n.filter { $0.key != k }.sorted { $0.value > $1.value }.map { $0.key + " " + String($0.value) }.joined(separator: ", ")
        let name = k.padding(toLength: 12, withPad: " ", startingAt: 0)
        print("\(name) right \(n[k] ?? 0)/\(mine.count)  sure \(sure)  sure but wrong \(bad)  | \(other)")
    }
}
print("\nExpected | chosen instead"); table(tuning)
// Point at one photo, then at another of a different kind
var times: [Double] = [], never = 0, wrongGreen = 0.0, asked = 0
for (i, p) in tuning.enumerated() {
    guard p.want == p.got else { continue }
    let wide = p.row["wide"] as! Bool
    var other: Result?
    for step in 1..<tuning.count {
        let t = tuning[(i + 11 * step) % tuning.count]
        if t.want == t.got && t.sure && t.want != p.want && (t.row["wide"] as! Bool) == wide { other = t; break }
    }
    guard let q = other else { continue }
    let d = Director()
    var r = Reading(luma: []); r.scenes = true
    var a = Advice()
    for i in 0..<40 { r.time += 0.2; fill(&r, p.row, i, a.plan?.recipe.kind.rawValue); a = d.next(r) }
    asked += 1
    var took = -1.0
    for i in 0..<50 {
        r.time += 0.2; fill(&r, q.row, i, a.plan?.recipe.kind.rawValue); a = d.next(r)
        if a.plan?.recipe.kind.rawValue == q.want { took = Double(i + 1) * 0.2; break }
        if a.sure { wrongGreen += 0.2 }
    }
    if took < 0 { never += 1 } else { times.append(took) }
}
times.sort()
if !times.isEmpty { print("\nNew scene, \(asked) pairs: switched after \(times[times.count / 2]) s in the middle, \(times[times.count * 9 / 10]) s for nine in ten, slowest \(times.last!), never \(never); wrongly green for \(wrongGreen / Double(max(1, asked))) s on average") }
if CommandLine.arguments[3] != "test" { print("\nMistakes and unsure")
for r in tuning.prefix(tuning.count / 4) where r.got != r.want || !r.sure { print(r.got == r.want ? "unsure" : r.sure ? "WRONG+SURE" : "wrong", r.want, "->", r.got, "|", r.row["title"] as! String) } }
// The numbers themselves, to compare with Python
if CommandLine.arguments.count > 4, let s = sense {
    let began = Date()
    let some = everything.prefix(400).map { p -> [Double] in
        let things = (p["things"] as! [[String: Any]]).map { Found(name: $0["name"] as! String, box: exact($0["box"]!), confidence: ($0["sure"] as! NSNumber).doubleValue) }
        return s.chances(print: numbers(p), labels: (p["labels"] as! [String: Any]).mapValues { ($0 as! NSNumber).doubleValue }, things: things, texts: (p["texts"] as! [Any]).map(exact), wide: p["wide"] as! Bool)
    }
    print("classifier:", Date().timeIntervalSince(began) / Double(some.count) * 1000, "ms each on this runner")
    try! JSONSerialization.data(withJSONObject: some).write(to: URL(fileURLWithPath: CommandLine.arguments[4]))
}
