import CoreGraphics
import Foundation
import ImageIO
import Vision

// Runs the app's own Vision requests on each photo and writes down what they saw, not the photo.
let folder = CommandLine.arguments[1], models = CommandLine.arguments[2], out = CommandLine.arguments[3]
let all = try! VNClassifyImageRequest.knownClassifications(forRevision: VNClassifyImageRequestRevision1)
try! all.map { $0.identifier }.joined(separator: "\n").write(toFile: out + "/labels.txt", atomically: true, encoding: .utf8)
UserDefaults.standard.set(0, forKey: "finderTries")
let finder = Finder(folder: URL(fileURLWithPath: models))
func run(_ cg: CGImage, _ r: [VNRequest]) { do { try VNImageRequestHandler(cgImage: cg, options: [:]).perform(r) } catch { print("vision error", error) } }
func list(_ b: CGRect) -> [Double] { [b.minX, b.minY, b.width, b.height].map { (Double($0) * 1000).rounded() / 1000 } }
func short(_ l: [String: Double]) -> [String: Double] { l.mapValues { ($0 * 1000).rounded() / 1000 } }
let rows = try! JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: folder + "/photos.json"))) as! [[String: Any]]
var done: [[String: Any]] = [], spent: [String: Double] = [:]
func timed(_ n: String, _ f: () -> Void) { let t = Date(); f(); spent[n, default: 0] += Date().timeIntervalSince(t) }
for var row in rows {
    autoreleasepool {
        let url = URL(fileURLWithPath: "\(folder)/\(row["id"]!).jpg")
        guard let s = CGImageSourceCreateWithURL(url as CFURL, nil), let whole = CGImageSourceCreateImageAtIndex(s, 0, nil) else { return }
        // The camera's frame: 3:4, or 4:3 on its side
        let W = Double(whole.width), H = Double(whole.height), wide = W > H, want = wide ? 4.0 / 3 : 0.75
        let w = min(W, H * want), h = w / want
        guard let cg = whole.cropping(to: CGRect(x: (W - w) / 2, y: (H - h) / 2, width: w, height: h).integral) else { return }
        let face = VNDetectFaceRectanglesRequest(), body = VNDetectHumanRectanglesRequest(), attention = VNGenerateAttentionBasedSaliencyImageRequest()
        let scene = Scene.request(), text = Finder.textRequest(), things = finder.request()
        timed("faces, bodies") { run(cg, [face, body]) }
        timed("labels") { run(cg, [scene]) }
        timed("saliency") { run(cg, [attention]) }
        timed("text") { run(cg, [text]) }
        if let t = things { timed("things") { run(cg, [t]) } } else { print("no model") }
        row["wide"] = wide
        row["luma"] = Coach.sample(cg).luma.map { Int($0) }
        row["labels"] = short(Scene.labels(from: scene))
        row["faces"] = (face.results ?? []).map { list(Finder.flip($0.boundingBox)) }
        row["bodies"] = (body.results ?? []).map { list(Finder.flip($0.boundingBox)) }
        row["salient"] = (attention.results?.first?.salientObjects ?? []).map { list(Finder.flip($0.boundingBox)) }
        row["texts"] = Finder.texts(text).map(list)
        row["things"] = finder.things(things).map { ["name": $0.name, "sure": ($0.confidence * 1000).rounded() / 1000, "box": list($0.box)] as [String: Any] }
        var inside: [String: Any] = [:]
        for x in Recipe.all where x.wide == wide && x.head == nil {
            guard let b = x.box else { continue }
            let close = Scene.request()
            close.regionOfInterest = Finder.flip(b)
            timed("labels in the box (per photo, 9 boxes)") { run(cg, [close]) }
            inside[x.kind.rawValue] = short(Scene.labels(from: close))
        }
        row["inBox"] = inside
        done.append(row)
    }
}
try! JSONSerialization.data(withJSONObject: done, options: [.sortedKeys]).write(to: URL(fileURLWithPath: out + "/seen.json"))
print("photos", done.count, "of", rows.count)
for (n, t) in spent.sorted(by: { $0.value > $1.value }) { print(n, Int(t / Double(max(1, done.count)) * 1000), "ms each on this runner") }
