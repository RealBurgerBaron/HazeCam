import CoreGraphics
import Foundation

// Shows each photo to the shot director for some seconds and compares its choice with what the photo was searched for.
// Usage: what the scene network said (weigh.py)
let whole = try! JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))) as! [String: Any]
func plain(_ a: Any?) -> [String: Double] { ((a as? [String: Any]) ?? [:]).mapValues { ($0 as! NSNumber).doubleValue } }
let lines = plain(whole["sure"])
let rows = (whole["rows"] as! [[String: Any]]).filter { $0["kind"] as! String != "none" }
let empty = (whole["rows"] as! [[String: Any]]).filter { $0["kind"] as! String == "none" }
struct Rand { var s: UInt64 = 7; mutating func next() -> Double { s = s &* 6364136223846793005 &+ 1442695040888963407; return Double(s >> 33) / Double(1 << 31) } }
var rnd = Rand()
func fill(_ r: inout Reading, _ p: [String: Any], _ step: Int, _ kind: String?) {
    r.wide = p["wide"] as! Bool
    r.luma = (p["luma"] as! [Any]).map { ($0 as! NSNumber).doubleValue }
    guard step % 8 == 0 else { return }   // The slow look. Every one is a little different, as in a hand
    let views = p["views"] as! [Any]
    r.fits = Evidence.fits(plain(views[Int(rnd.next() * Double(views.count)) % views.count]), sure: lines)
    r.labels = ["outdoor": 0.1]
    r.inBox = kind.flatMap { k in (p["boxes"] as! [String: Any])[k] == nil ? nil : [:] }
    r.boxFits = kind.flatMap { (p["boxes"] as! [String: Any])[$0] }.map { Evidence.fits(plain($0), sure: lines) }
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
sums(whole["part"] as! String, tuning)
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
// Walls, floors, faces: nothing here may be green as sure
var fooled = 0
for p in empty {
    let d = Director(); var r = Reading(luma: []); r.scenes = true; var a = Advice()
    for i in 0..<50 { r.time += 0.2; fill(&r, p, i, a.plan?.recipe.kind.rawValue); a = d.next(r) }
    if a.sure { fooled += 1 }
}
print("\nNothing special in view: \(fooled) of \(empty.count) wrongly green as sure")
