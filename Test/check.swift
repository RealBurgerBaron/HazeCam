import Vision
import AppKit
func cg(_ n: String) -> CGImage { NSImage(contentsOfFile: "Test/\(n).jpg")!.cgImage(forProposedRect: nil, context: nil, hints: nil)! }
for rev in [1, 2] {
    func fp(_ n: String) -> VNFeaturePrintObservation? {
        let r = VNGenerateImageFeaturePrintRequest(); r.revision = rev; r.imageCropAndScaleOption = .scaleFill
        do { try VNImageRequestHandler(cgImage: cg(n), options: [:]).perform([r]) } catch { print("error", error) }
        return r.results?.first
    }
    func dist(_ a: VNFeaturePrintObservation, _ b: VNFeaturePrintObservation) -> Float { var d: Float = 0; try! a.computeDistance(&d, to: b); return d }
    func near(_ p: VNFeaturePrintObservation, _ s: [VNFeaturePrintObservation]) -> Float { let d = s.map { dist(p, $0) }.sorted().prefix(3); return d.reduce(0, +) / Float(d.count) }
    let learned = (0..<8).compactMap { fp("good\($0)") }
    let inner = learned.indices.map { i -> Float in var r = learned; r.remove(at: i); return near(learned[i], r) }.sorted()
    let mid = inner[inner.count / 2]
    print("revision", rev, "inner", inner, "far", mid * 1.45)
    for n in ["good8", "good9", "bad0", "bad1", "bad2", "bad3", "bad4"] {
        let c = near(fp(n)!, learned); print(n, c, "match", min(1, max(0, (mid * 1.45 - c) / (mid * 0.45))))
    }
}
for n in ["good4", "bad0", "bad1", "bad3", "bad4"] {
    let r = VNClassifyImageRequest(); try? VNImageRequestHandler(cgImage: cg(n), options: [:]).perform([r])
    print(n, (r.results ?? []).filter { $0.confidence > 0.1 }.prefix(9).map { "\($0.identifier) \($0.confidence)" })
}
let known = Set((try! VNClassifyImageRequest().supportedIdentifiers()).flatMap { $0.split(separator: "_").map(String.init) })
let mine = ["night","lamp","light","lighting","candle","lantern","neon","flower","plant","bouquet","storefront","sky","sunset","street","building","cityscape","people","person","adult","portrait","road","tree","outdoor","skyscraper","train","bus","airplane","window","vehicle","subway","railroad","station","windshield","food","dessert","cake","cream","drink","coffee","bakery","restaurant","bread","fruit","cookie","meal","book","bookshelf","shelf","magazine","library","document","newspaper","toy","poster","store"]
print("unknown words:", mine.filter { !known.contains($0) })
