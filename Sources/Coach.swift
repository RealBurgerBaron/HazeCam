import CoreGraphics
import Foundation

enum Move { case stay, left, right, up, down }

struct Advice {
    var score: Int
    var text: String
    var ready: Bool
    var move: Move
    /// Points run 0...1 from the top left of the frame.
    var subject: CGPoint?
    var target: CGPoint?
    var median: Double
    /// The pieces of the score, 0...1.
    var light = 0.0
    var mood = 0.0
    var framing = 0.0
    var style: Double?
}

/// Scores a frame against rules measured from soft, dim, glowing photos:
/// a small bright light, a dark middle tone, wide contrast, and a subject off centre.
enum Coach {
    static let cols = 48
    static let rows = 64

    /// `luma` holds cols * rows values, 0...255, top row first.
    static func judge(luma: [Double], face: CGPoint?, interest: CGPoint?, front: Bool, last: CGPoint?) -> Advice {
        let sorted = luma.sorted()
        let n = sorted.count
        let median = sorted[n / 2]
        let low = sorted[n / 20]
        let high = sorted[min(n - 1, n * 99 / 100)]
        let hot = Double(luma.filter { $0 > 225 }.count) / Double(n)
        let clipped = Double(luma.filter { $0 > 245 }.count) / Double(n)
        // A light that stands far above the middle tone counts even in a dim exposure
        let glow = high > 170 && high > 2.2 * median

        var subject: CGPoint?
        var target: CGPoint?
        var dist = 0.7  // subject centre to target
        var gap = 0.3   // the same, less the size of the light
        if let f = face {
            let t = CGPoint(x: min(0.62, max(0.38, f.x)), y: 0.42)
            subject = f
            target = t
            dist = Double(hypot(f.x - t.x, f.y - t.y))
            gap = dist
        } else {
            var found = [Light]()
            found = lights(luma, cut: max(170, high * 0.9))
            if found.isEmpty, let p = interest { found = [Light(center: p, weight: 1, radius: 0)] }
            let top = found.map { $0.weight }.max() ?? 0
            // Of the strong lights, follow the one already nearest a good spot
            for l in found where l.weight >= top * 0.25 {
                let t = aim(l.center, last: last)
                let d = Double(hypot(l.center.x - t.x, l.center.y - t.y))
                let g = max(0, d - l.radius)
                if subject == nil || g < gap {
                    subject = l.center
                    target = t
                    dist = d
                    gap = g
                }
            }
        }

        var lightPart = band(hot, 0.001, 0.012, 0.08, 0.35)
        if glow && hot < 0.012 { lightPart = max(lightPart, 0.75) }
        let moodPart = band(median, 8, 35, 105, 190)
        let rangePart = min(1, max(0, (high - low - 70) / 130))
        let framePart = max(0, 1 - dist / 0.7)
        var total: Double = 30 * lightPart
        total += 30 * moodPart
        total += 15 * rangePart
        total += 25 * framePart

        var text = "Take it now"
        var ready = false
        var move = Move.stay
        if median < 12 && high < 170 {
            text = "Too dark. Find a light"
            total *= 0.5
        } else if hot < 0.006 && !glow {
            text = "Find a lamp or a sign"
            total *= 0.6
        } else if median > 165 {
            text = "Too bright. Find shade"
            total *= 0.6
        } else if hot > 0.30 || clipped > 0.08 {
            text = "Too much light. Step back"
            total *= 0.6
        } else if gap > 0.14, let s = subject, let t = target {
            total -= 40 * gap
            if front || face != nil {
                text = "Move the dot into the circle"
            } else if abs(s.x - t.x) > abs(s.y - t.y) {
                move = s.x < t.x ? .left : .right
                text = s.x < t.x ? "Turn a little left" : "Turn a little right"
            } else {
                move = s.y < t.y ? .up : .down
                text = s.y < t.y ? "Tilt up" : "Tilt down"
            }
        } else if total >= 84.5 {
            ready = true
        } else {
            text = median > 105 ? "Find a darker background" : "Get closer to a light"
        }
        // 85 and up is kept for frames that are ready
        let whole = Int(max(0, total).rounded())
        let score = ready ? max(85, whole) : min(84, whole)
        // The circle only helps when framing is the thing to fix
        let aiming = ready || move != .stay || (face != nil && gap > 0.14)
        return Advice(score: score, text: text, ready: ready, move: move,
                      subject: aiming ? subject : nil, target: aiming ? target : nil, median: median,
                      light: lightPart, mood: 0.67 * moodPart + 0.33 * rangePart, framing: max(0, 1 - gap / 0.5), style: nil)
    }

    private struct Light {
        var center: CGPoint
        var weight: Double
        var radius: Double
    }

    /// Nearest thirds point. Sticks with the last one unless the subject clearly crosses the middle.
    private static func aim(_ p: CGPoint, last: CGPoint?) -> CGPoint {
        let cx: CGFloat = last.map { $0.x < 0.5 ? 0.58 : 0.42 } ?? 0.5
        let cy: CGFloat = last.map { $0.y < 0.5 ? 0.58 : 0.42 } ?? 0.5
        let third: CGFloat = 1.0 / 3
        let twoThirds: CGFloat = 2.0 / 3
        return CGPoint(x: p.x < cx ? third : twoThirds, y: p.y < cy ? third : twoThirds)
    }

    /// Splits cells at or above `cut` into separate touching patches.
    private static func lights(_ luma: [Double], cut: Double) -> [Light] {
        var seen = luma.map { $0 < cut }
        var out = [Light]()
        for i in 0..<(cols * rows) where !seen[i] {
            seen[i] = true
            var stack = [i]
            var sx = 0.0, sy = 0.0, sw = 0.0, count = 0.0
            while let j = stack.popLast() {
                let x = j % cols, y = j / cols
                let k = luma[j] - cut + 1
                sx += k * (Double(x) + 0.5) / Double(cols)
                sy += k * (Double(y) + 0.5) / Double(rows)
                sw += k
                count += 1
                for b in max(0, y - 1)...min(rows - 1, y + 1) {
                    for a in max(0, x - 1)...min(cols - 1, x + 1) where !seen[b * cols + a] {
                        seen[b * cols + a] = true
                        stack.append(b * cols + a)
                    }
                }
            }
            let radius = (count / Double(cols * rows)).squareRoot() / 2
            out.append(Light(center: CGPoint(x: sx / sw, y: sy / sw), weight: sw, radius: radius))
        }
        return out
    }

    /// 0 outside a...d, 1 inside b...c, sloped between.
    private static func band(_ v: Double, _ a: Double, _ b: Double, _ c: Double, _ d: Double) -> Double {
        if v <= a || v >= d { return 0 }
        if v < b { return (v - a) / (b - a) }
        if v > c { return (d - v) / (d - c) }
        return 1
    }

    /// Mixes in how much the view looks like the user's saved photos.
    static func blend(_ a: Advice, style: Double) -> Advice {
        var b = a
        b.style = style
        let mixed = 0.7 * Double(a.score) + 30 * style
        if a.ready {
            if style >= 0.6 { b.text = "Matches your style" }
            b.ready = mixed >= 72
            if !b.ready { b.text = "Good light. Find a view more like your saves" }
        } else if a.move == .stay && a.score >= 74 && style >= 0.75 {
            b.ready = true
            b.text = "Matches your style"
        }
        let whole = Int(mixed.rounded())
        b.score = b.ready ? min(100, max(85, whole)) : min(84, whole)
        return b
    }

    /// Small luma grid and average warmth of a still picture.
    static func sample(_ cg: CGImage) -> (luma: [Double], warmth: Double) {
        var px = [UInt8](repeating: 0, count: cols * rows * 4)
        px.withUnsafeMutableBytes { raw in
            let c = CGContext(data: raw.baseAddress, width: cols, height: rows, bitsPerComponent: 8, bytesPerRow: cols * 4,
                              space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
            c?.interpolationQuality = .high
            c?.draw(cg, in: CGRect(x: 0, y: 0, width: cols, height: rows))
        }
        var warmth = 0.0
        let luma = (0..<(cols * rows)).map { i -> Double in
            let r = Double(px[i * 4]), g = Double(px[i * 4 + 1]), b = Double(px[i * 4 + 2])
            warmth += r - b
            return 0.3 * r + 0.59 * g + 0.11 * b
        }
        return (luma, warmth / Double(cols * rows))
    }
}
