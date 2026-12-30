import CoreGraphics
import CoreImage
import Foundation
import ImageIO
import Vision

// Runs the app's own Vision requests on each photo and writes down what they saw, not the photo.
// Usage: photos folder, model folder, output folder, minutes
let folder = CommandLine.arguments[1], models = CommandLine.arguments[2], out = CommandLine.arguments[3]
let limit = Date().addingTimeInterval((Double(CommandLine.arguments[4]) ?? 20) * 60)
func list(_ b: CGRect) -> [Double] { [b.minX, b.minY, b.width, b.height].map { (Double($0) * 1000).rounded() / 1000 } }
/// Two bytes each. Swift has no Float16 on Intel Macs
func half(_ f: Float) -> UInt16 {
    let b = f.bitPattern, sign = UInt16(b >> 16) & 0x8000, a = abs(f)
    if a < 6.2e-5 { return sign | UInt16((a * 16_777_216).rounded()) }
    if a >= 65504 { return sign | 0x7BFF }
    return sign | UInt16(((b & 0x7FFF_FFFF) - 0x3800_0000 + 0x0FFF) >> 13)
}
func short(_ l: [String: Double]) -> [String: Double] { l.mapValues { ($0 * 1000).rounded() / 1000 } }
var rows: [[String: Any]] = []
for f in try! FileManager.default.contentsOfDirectory(atPath: folder).sorted() where f.hasPrefix("photos-") {
    rows += try! JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: folder + "/" + f))) as! [[String: Any]]
}
func number(_ a: Any?) -> Int { (a as? NSNumber)?.intValue ?? 0 }
rows.sort { (number($0["id"]) &* 7919) % 100_003 < (number($1["id"]) &* 7919) % 100_003 }   // Any part of the work is a fair sample
print("photos", rows.count)
let lock = NSLock()
var done: [[String: Any]] = [], prints = Data(), count = 0, spent: [String: Double] = [:], next = 0, close: [String: Int] = [:]
func timed(_ n: String, _ f: () -> Void) { let t = Date(); f(); let s = Date().timeIntervalSince(t); lock.lock(); spent[n, default: 0] += s; lock.unlock() }

final class Worker {
    let finder: Finder, pen = CIContext()
    init() { UserDefaults.standard.set(0, forKey: "finderTries"); finder = Finder(folder: URL(fileURLWithPath: models)); _ = finder.request() }
    func run(_ cg: CGImage, _ r: [VNRequest]) { do { try VNImageRequestHandler(cgImage: cg, options: [:]).perform(r) } catch { print("vision error", error) } }

    /// The camera's frame from the middle of the photo: 3:4, or 4:3 on its side
    func frame(_ cg: CGImage, wide: Bool) -> CGImage? {
        let W = Double(cg.width), H = Double(cg.height), want = wide ? 4.0 / 3 : 0.75, w = min(W, H * want), h = w / want
        return cg.cropping(to: CGRect(x: (W - w) / 2, y: (H - h) / 2, width: w, height: h).integral)
    }
    /// As a phone in a hand may see it
    func messy(_ cg: CGImage, wide: Bool, seed: Int, dark: Bool) -> CGImage? {
        func dice(_ n: Int) -> Double { Double((seed &* 31 &+ n &* 7919) % 1000) / 1000 }
        guard let c = frame(cg, wide: wide) else { return nil }
        let w = Double(c.width), h = Double(c.height), angle = (dice(1) - 0.5) * 0.16, zoom = 0.72 + dice(2) * 0.16
        var i = CIImage(cgImage: c).clampedToExtent()
            .transformed(by: CGAffineTransform(translationX: CGFloat(w / 2), y: CGFloat(h / 2)).rotated(by: CGFloat(angle)).translatedBy(x: CGFloat(-w / 2), y: CGFloat(-h / 2)))
        i = i.applyingFilter("CIExposureAdjust", parameters: ["inputEV": dark ? -0.8 - dice(3) * 1.2 : dice(3) * 0.6])
        i = i.applyingFilter("CIGaussianBlur", parameters: ["inputRadius": (dark ? 0.0015 : 0.003) * w * (0.5 + dice(4))])
        let r = CGRect(x: w * (1 - zoom) * dice(5), y: h * (1 - zoom) * dice(6), width: w * zoom, height: h * zoom).integral
        return pen.createCGImage(i, from: r)
    }
    func see(_ cg: CGImage, _ row: inout [String: Any]) -> Data? {
        let scene = Scene.request(), print = Sense.request(), text = Finder.textRequest(), things = finder.request()
        timed("labels and print") { run(cg, [scene, print]) }
        timed("text") { run(cg, [text]) }
        if let t = things { timed("things") { run(cg, [t]) } }
        row["labels"] = short(Scene.labels(from: scene))
        row["texts"] = Finder.texts(text).map(list)
        row["things"] = finder.things(things).map { ["name": $0.name, "sure": ($0.confidence * 1000).rounded() / 1000, "box": list($0.box)] as [String: Any] }
        guard let p = Sense.numbers(print) else { return nil }
        lock.lock(); if count == 0 { count = p.count; Swift.print("print: revision", print.revision, "values", p.count, "first", p.prefix(8), "length", p.map { $0 * $0 }.reduce(0, +).squareRoot()) }; lock.unlock()
        return p.map(half).withUnsafeBytes { Data($0) }
    }
    func study(_ given: [String: Any]) {
        var row = given
        let id = number(row["id"]), test = row["part"] as? String != "learn"
        guard let s = CGImageSourceCreateWithURL(URL(fileURLWithPath: "\(folder)/\(id).jpg") as CFURL, nil), let whole = CGImageSourceCreateImageAtIndex(s, 0, nil) else { return }
        let wide = whole.width > whole.height
        guard let cg = frame(whole, wide: wide) else { return }
        row["wide"] = wide; row["way"] = 0
        guard let p = see(cg, &row) else { return }
        // The full look, for the shot director, on some photos
        lock.lock()
        let key = "\(row["kind"]!) \(row["part"]!)", full = test && close[key, default: 0] < 20
        if full { close[key, default: 0] += 1 }
        lock.unlock()
        if full {
            let attention = VNGenerateAttentionBasedSaliencyImageRequest()
            timed("saliency") { run(cg, [attention]) }
            row["luma"] = Coach.sample(cg).luma.map { Int($0) }
            row["salient"] = (attention.results?.first?.salientObjects ?? []).map { list(Finder.flip($0.boundingBox)) }
            var inside: [String: Any] = [:]
            let looks: [(String, VNClassifyImageRequest)] = Recipe.all.filter { $0.wide == wide && $0.head == nil }.compactMap { x in
                guard let b = x.box else { return nil }
                let r = Scene.request(); r.regionOfInterest = Finder.flip(b); return (x.kind.rawValue, r)
            }
            timed("labels in 9 boxes") { run(cg, looks.map { $0.1 }) }
            for (k, r) in looks { inside[k] = short(Scene.labels(from: r)) }
            row["inBox"] = inside
        }
        var more: [([String: Any], Data)] = [(row, p)]
        for way in 1...2 {
            var r = given
            let w = way == 1 ? !wide : wide
            r["way"] = way; r["wide"] = w
            if let c = messy(whole, wide: w, seed: id % 100_000 + way, dark: way == 1), let q = see(c, &r) { more.append((r, q)) }
        }
        lock.lock(); for (r, q) in more { done.append(r); prints.append(q) }; lock.unlock()
    }
}
// The same picture on every machine, to compare the numbers
if let s = CGImageSourceCreateWithURL(URL(fileURLWithPath: "Test/demo.jpg") as CFURL, nil), let cg = CGImageSourceCreateImageAtIndex(s, 0, nil) {
    let r = Sense.request(); Worker().run(cg, [r])
    print("versions of the print here:", VNGenerateImageFeaturePrintRequest.supportedRevisions.map { $0 })
    if let n = Sense.numbers(r) { try! JSONSerialization.data(withJSONObject: n.map { Double($0) }).write(to: URL(fileURLWithPath: out + "/demo.json")) } else { print("no print") }
}
let workers = (0..<3).map { _ in Worker() }
DispatchQueue.concurrentPerform(iterations: 3) { n in
    let w = workers[n]
    while Date() < limit {
        lock.lock(); let i = next; next += 1; lock.unlock()
        guard i < rows.count else { break }
        autoreleasepool { w.study(rows[i]) }
    }
}
try! JSONSerialization.data(withJSONObject: ["size": count, "rows": done], options: [.sortedKeys]).write(to: URL(fileURLWithPath: out + "/seen.json"))
try! prints.write(to: URL(fileURLWithPath: out + "/prints.f16"))
print("looked at", min(next, rows.count), "of", rows.count, "photos,", done.count, "views")
for (n, t) in spent.sorted(by: { $0.value > $1.value }) { print(n, Int(t / Double(max(1, done.count)) * 1000), "ms per view on this runner") }
