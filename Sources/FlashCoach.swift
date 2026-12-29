import CoreGraphics
import Foundation

/// Scores a live view for direct flash portraits at night: a person close enough
/// for the flash, dark surroundings and no strong light behind them.
/// The view is judged before the flash fires, so a dim picture is good here.
extension Coach {
    /// `face` is the face box, 0...1 from the top left of the frame.
    /// `last` is the target this function returned for the frame before, or nil. A target
    /// means that frame passed the light and distance checks, so this one gets a little slack.
    static func judgeFlash(luma: [Double], face: CGRect?, front: Bool, last: CGPoint?) -> Advice {
        let sorted: [Double] = luma.sorted()
        let median: Double = sorted.isEmpty ? 0 : sorted[sorted.count / 2]
        let darkPart: Double = flashBand(median, -2, -1, 45, 130)

        guard let f = face else {
            let empty: Int = Int((25 * darkPart).rounded())
            return Advice(score: empty, text: "Get someone in the frame", ready: false, move: .stay,
                          subject: nil, target: nil, median: median,
                          light: darkPart, mood: darkPart, framing: 0, style: nil)
        }

        let passed: Bool = last != nil
        let tooBright: Double = passed ? 96 : 90
        let tooSmall: Double = passed ? 0.082 : 0.09
        let tooBig: Double = passed ? 0.435 : 0.42
        let tooLit: Double = passed ? 0.032 : 0.025

        let tall: Double = Double(f.height)
        let x: Double = Double(f.midX)
        let y: Double = Double(f.midY)
        let behind: Double = lightBehind(luma, face: f)

        // A big face needs its centre lower, or the top of the head is cut off
        let left: Double = 0.33
        let right: Double = 0.67
        let top: Double = max(0.18, tall / 2 + 0.03)
        let bottom: Double = 0.42
        let inset: Double = 0.03

        // Hints aim a little inside the good area. A last target outside that inner area
        // can only come from a ready frame near the edge, so hold it through small shakes.
        var slackX: Double = 0
        var slackY: Double = 0
        if let l = last {
            let lx: Double = Double(l.x)
            let ly: Double = Double(l.y)
            if lx < left + inset - 0.001 || lx > right - inset + 0.001 { slackX = 0.03 }
            if ly < top + inset - 0.001 || ly > bottom - inset + 0.001 { slackY = 0.03 }
        }
        let offX: Double = max(0, max(left - x, x - right))
        let offY: Double = max(0, max(top - y, y - bottom))
        let framed: Bool = offX <= slackX && offY <= slackY

        let sizePart: Double = flashBand(tall, 0.03, 0.15, 0.32, 0.55)
        let cleanPart: Double = max(0, 1 - behind / 0.06)
        let off: Double = (offX * offX + offY * offY).squareRoot()
        let framePart: Double = max(0, 1 - off / 0.35)

        var total: Double = 30 * darkPart
        total += 25 * sizePart
        total += 15 * cleanPart
        total += 30 * framePart

        var text: String = "Take it now"
        var ready: Bool = false
        var move: Move = .stay
        var aiming: Bool = false
        // Coach.blend can turn a still frame of 74 or more into a ready one, so faults stay under that
        var cap: Double = 73
        if median > tooBright {
            text = "Find somewhere darker"
            total *= 0.7
        } else if tall < tooSmall {
            text = "Step closer"
            total *= 0.8
        } else if tall > tooBig {
            text = "Step back"
            total *= 0.8
        } else if behind > tooLit {
            text = "Move away from the light behind"
            total *= 0.8
        } else if !framed {
            aiming = true
            total -= 10
            if front {
                text = "Move the dot into the circle"
            } else if offX > offY {
                cap = 84
                move = x < left ? .left : .right
                text = x < left ? "Turn a little left" : "Turn a little right"
            } else {
                cap = 84
                move = y < top ? .up : .down
                text = y < top ? "Tilt up" : "Tilt down"
            }
        } else {
            aiming = true
            ready = true
        }

        // Ready frames spread over 85...100
        var points: Double = min(cap, max(0, total))
        if ready { points = min(100, max(85, 85 + (total - 70) / 2)) }

        var subject: CGPoint?
        var target: CGPoint?
        if aiming {
            let edge: Double = ready ? 0 : inset
            let tx: Double = min(right - edge, max(left + edge, x))
            let ty: Double = min(bottom - edge, max(top + edge, y))
            subject = CGPoint(x: x, y: y)
            target = CGPoint(x: tx, y: ty)
        }
        return Advice(score: Int(points.rounded()), text: text, ready: ready, move: move,
                      subject: subject, target: target, median: median,
                      light: min(darkPart, cleanPart), mood: darkPart,
                      framing: min(sizePart, framePart), style: nil)
    }

    /// Share of the frame taken by bright cells that are not the person.
    /// Cells close to the head count double.
    private static func lightBehind(_ luma: [Double], face: CGRect) -> Double {
        if luma.count < cols * rows { return 0 }
        let w: Double = Double(face.width)
        let h: Double = Double(face.height)
        let midX: Double = Double(face.midX)
        let midY: Double = Double(face.midY)
        var sum: Double = 0
        for row in 0..<rows {
            let y: Double = (Double(row) + 0.5) / Double(rows)
            let dy: Double = abs(y - midY)
            for col in 0..<cols {
                let v: Double = luma[row * cols + col]
                if v <= 180 { continue }
                let x: Double = (Double(col) + 0.5) / Double(cols)
                let dx: Double = abs(x - midX)
                let head: Bool = dx < 0.65 * w && dy < 0.75 * h
                let body: Bool = dx < 1.5 * w && y > midY + 0.5 * h
                if head || body { continue }
                let bright: Double = min(1, (v - 180) / 40)
                let near: Bool = dx < 1.5 * w && dy < 1.5 * h
                sum += near ? 2 * bright : bright
            }
        }
        return sum / Double(cols * rows)
    }

    /// 0 outside a...d, 1 inside b...c, sloped between.
    private static func flashBand(_ v: Double, _ a: Double, _ b: Double, _ c: Double, _ d: Double) -> Double {
        if v <= a || v >= d { return 0 }
        if v < b { return (v - a) / (b - a) }
        if v > c { return (d - v) / (d - c) }
        return 1
    }
}
