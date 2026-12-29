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

        // Brightest area
        var sx = 0.0, sy = 0.0, sw = 0.0
        let cut = max(170, high * 0.9)
        for y in 0..<rows {
            for x in 0..<cols {
                let v = luma[y * cols + x]
                if v >= cut {
                    let k = v - cut + 1
                    sx += k * (Double(x) + 0.5) / Double(cols)
                    sy += k * (Double(y) + 0.5) / Double(rows)
                    sw += k
                }
            }
        }
        let light: CGPoint? = sw > 0 ? CGPoint(x: sx / sw, y: sy / sw) : nil

        var subject: CGPoint?
        var target: CGPoint?
        if let f = face {
            subject = f
            target = CGPoint(x: min(0.62, max(0.38, f.x)), y: 0.42)
        } else if let p = interest ?? light {
            subject = p
            // Stick with the last ring unless the subject clearly crosses the middle
            let cx: CGFloat = last.map { $0.x < 0.5 ? 0.58 : 0.42 } ?? 0.5
            let cy: CGFloat = last.map { $0.y < 0.5 ? 0.58 : 0.42 } ?? 0.5
            let third: CGFloat = 1.0 / 3
            let twoThirds: CGFloat = 2.0 / 3
            let tx: CGFloat = p.x < cx ? third : twoThirds
            let ty: CGFloat = p.y < cy ? third : twoThirds
            target = CGPoint(x: tx, y: ty)
        }
        var gap = 0.3
        if let s = subject, let t = target {
            gap = Double(hypot(s.x - t.x, s.y - t.y))
        }

        let lightPart = band(hot, 0.0, 0.004, 0.14, 0.40)
        let moodPart = band(median, 8, 30, 130, 190)
        let rangePart = min(1, max(0, (high - low - 70) / 100))
        let framePart = min(1, max(0, 1 - (gap - 0.09) / 0.22))
        var total: Double = 35 * lightPart
        total += 25 * moodPart
        total += 15 * rangePart
        total += 25 * framePart
        let score = Int(total.rounded())

        var text = "stay there. snap it"
        var ready = false
        var move = Move.stay
        if median < 12 && high < 170 {
            text = "too dark, find a light"
        } else if hot < 0.0015 {
            text = "find a lamp or a sign"
        } else if median > 165 {
            text = "too bright here, find shade"
        } else if hot > 0.30 {
            text = "too much white, step back"
        } else if gap > 0.13, let s = subject, let t = target {
            if front || face != nil {
                text = "put the dot on the heart"
            } else if abs(s.x - t.x) > abs(s.y - t.y) {
                move = s.x < t.x ? .left : .right
                text = s.x < t.x ? "a little left" : "a little right"
            } else {
                move = s.y < t.y ? .up : .down
                text = s.y < t.y ? "tilt it up" : "tilt it down"
            }
        } else if score >= 72 {
            ready = true
        } else {
            text = "get more dark around the light"
        }
        return Advice(score: score, text: text, ready: ready, move: move, subject: subject, target: target, median: median)
    }

    /// 0 outside a...d, 1 inside b...c, sloped between.
    private static func band(_ v: Double, _ a: Double, _ b: Double, _ c: Double, _ d: Double) -> Double {
        if v <= a || v >= d { return 0 }
        if v < b { return (v - a) / (b - a) }
        if v > c { return (d - v) / (d - c) }
        return 1
    }
}
