import CoreGraphics
import Foundation
import Vision

/// Knows the filler scenes from Apple's own picture features together with labels, things and writing.
/// The small classifier was trained on public photos (Test/see/train.py). Without its file the hand-made rules in Evidence are used.
final class Sense {
    static let shared = Sense(file: Bundle.main.bundleURL.appendingPathComponent("Sense.bin"))

    private struct Head: Decodable { let layers: [[Int]]; let from: Int; let part: Double } // layers: numbers in, numbers out
    private struct Header: Decodable {
        let kinds: [String], names: [String], size: Int, sure: [Double], usual: [Double]
        let heads: [Head]                               // Each looks at the numbers from `from` on
    }
    private struct Layer { let ins: Int, outs: Int; var scale: [Float], bias: [Float], weights: [Int8] }

    private let header: Header
    private let place: [String: Int]                    // Where each label or thing goes
    private var middle: [Float] = [], spread: [Float] = []
    private var heads: [[Layer]] = []

    /// Nil when the file is missing or broken.
    init?(file: URL) {
        guard let d = try? Data(contentsOf: file), d.count > 8, d.prefix(4) == Data("SEN1".utf8) else { return nil }
        let bytes = [UInt8](d)
        var at = 8
        func int(_ i: Int) -> Int { return Int(bytes[i]) | Int(bytes[i + 1]) << 8 | Int(bytes[i + 2]) << 16 | Int(bytes[i + 3]) << 24 }
        let long = int(4)
        guard long > 0, bytes.count >= 8 + long, let h = try? JSONDecoder().decode(Header.self, from: Data(bytes[8..<(8 + long)])) else { return nil }
        at += long
        func floats(_ n: Int) -> [Float]? {
            guard n >= 0, at + n * 4 <= bytes.count else { return nil }
            defer { at += n * 4 }
            return (0..<n).map { Float(bitPattern: UInt32(truncatingIfNeeded: int(at + $0 * 4))) }
        }
        let all = h.size + h.names.count
        guard h.kinds.count == h.sure.count, h.usual.count == 2, let m = floats(all), let s = floats(all) else { return nil }
        var made: [[Layer]] = []
        for head in h.heads {
            var layers: [Layer] = [], ins = all - head.from
            for l in head.layers {
                guard l.count == 2, l[0] == ins, let scale = floats(l[1]), let bias = floats(l[1]), at + l[0] * l[1] <= bytes.count else { return nil }
                layers.append(Layer(ins: l[0], outs: l[1], scale: scale, bias: bias, weights: bytes[at..<(at + l[0] * l[1])].map { Int8(bitPattern: $0) }))
                at += l[0] * l[1]
                ins = l[1]
            }
            guard ins == h.kinds.count else { return nil }
            made.append(layers)
        }
        guard made.count == 2 else { return nil }
        header = h
        middle = m
        spread = s
        heads = made
        place = Dictionary(uniqueKeysWithValues: h.names.enumerated().map { ($1, $0) })
    }

    // MARK: Asking Vision

    /// The same features on iOS 13 and later. The whole picture is squeezed into Vision's square, in training too.
    static func request() -> VNGenerateImageFeaturePrintRequest {
        let r = VNGenerateImageFeaturePrintRequest()
        r.revision = VNGenerateImageFeaturePrintRequestRevision1
        r.imageCropAndScaleOption = .scaleFill
        #if targetEnvironment(simulator)
        r.usesCPUOnly = true
        #endif
        return r
    }

    /// The plain numbers of a finished request.
    static func numbers(_ r: VNGenerateImageFeaturePrintRequest) -> [Float]? {
        guard let p = (r.results as [Any]?)?.first as? VNFeaturePrintObservation, p.elementType == .float, p.data.count == p.elementCount * 4 else { return nil }
        var out = [Float](repeating: 0, count: p.elementCount)
        _ = out.withUnsafeMutableBytes { p.data.copyBytes(to: $0) }
        return out
    }

    // MARK: Scoring

    /// Probability of each kind, `none` included. Without a usable print, labels, things and writing decide alone.
    func chances(print: [Float]?, labels: [String: Double], things: [Found], texts: [CGRect], wide: Bool) -> [Double] {
        var x = [Float](repeating: 0, count: header.size + header.names.count)
        var whole = false
        if let p = print, p.count == header.size {
            let length = Double(p.reduce(0) { $0 + $1 * $1 }).squareRoot()
            // Features unlike any seen in training mean another version of Vision: do not trust them
            if length > header.usual[0] && length < header.usual[1] {
                whole = true
                for i in 0..<p.count { x[i] = p[i] / Float(length) }
            }
        }
        func put(_ name: String, _ v: Double) { if let i = place[name] { x[header.size + i] = max(x[header.size + i], Float(v)) } }
        for (k, v) in labels { put("l:" + k, v) }
        for t in things { put("t:" + t.name, t.confidence * min(1, Double(max(t.box.width, t.box.height)) / 0.35)) }
        put("x:area", min(1, texts.map { Double($0.width * $0.height) }.reduce(0, +) * 5))
        put("x:count", min(1, Double(texts.count) / 10))
        put("x:widest", texts.map { Double($0.width) }.max() ?? 0)
        put("x:wide", wide ? 1 : 0)
        for i in (whole ? 0 : header.size)..<x.count { x[i] = min(6, max(-6, (x[i] - middle[i]) * spread[i])) }

        var sum = [Double](repeating: 0, count: header.kinds.count), parts = 0.0
        for (h, layers) in zip(header.heads, heads) where whole || h.from >= header.size {
            let p = Sense.run(layers, Array(x[h.from...]))
            for i in 0..<p.count { sum[i] += p[i] * h.part }
            parts += h.part
        }
        return sum.map { $0 / max(parts, 0.0001) }
    }

    private static func run(_ layers: [Layer], _ input: [Float]) -> [Double] {
        var v = input
        for (n, l) in layers.enumerated() {
            var next = l.bias
            l.weights.withUnsafeBufferPointer { w in
                v.withUnsafeBufferPointer { a in
                    for o in 0..<l.outs {
                        var s: Float = 0
                        let row = o * l.ins
                        for i in 0..<l.ins where a[i] != 0 { s += a[i] * Float(w[row + i]) }
                        next[o] += s * l.scale[o]
                    }
                }
            }
            if n < layers.count - 1 { for i in 0..<next.count { next[i] = max(0, next[i]) } }
            v = next
        }
        let top = v.max() ?? 0, e = v.map { exp(Double($0 - top)) }, all = e.reduce(0, +)
        return e.map { $0 / all }
    }

    /// The same as `Evidence.fit`: 0...1 for each shot. 0.58 is where being sure starts, so the director's rules keep their meaning.
    func fits(print: [Float]?, labels: [String: Double], things: [Found], texts: [CGRect], wide: Bool) -> [ShotKind: Double] {
        let p = chances(print: print, labels: labels, things: things, texts: texts, wide: wide)
        var out: [ShotKind: Double] = [:]
        for (i, name) in header.kinds.enumerated() {
            guard let kind = ShotKind(rawValue: name) else { continue }
            let t = header.sure[i]
            out[kind] = p[i] < t ? p[i] / t * 0.58 : 0.58 + (p[i] - t) / max(0.01, 1 - t) * 0.42
        }
        return out
    }
}
