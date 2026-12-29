import CoreGraphics
import Foundation

enum Move { case stay, left, right, up, down }

/// What the screen shows: the shot, the one next step and how close it is.
struct Advice {
    var score: Int               // 85 and up only when ready
    var title: String
    var text: String
    var ready: Bool
    var move: Move
    var plan: Plan?
    var parts: [Part]
    var subject: CGPoint?        // Where the head or subject is now
    var aim: CGPoint? = nil      // Scenes: bring the middle of the frame here
    var thing: String? = nil     // Scenes: what the shot is about, such as "lamp"
    var look = ""                // Name of the look that suits this view
    var side = 0                 // -1 or 1 when the phone is on its side
}

// MARK: - Recipes

extension Recipe {
    /// Body angle on the real picture. Plus means the head is right of the feet.
    static func angle(head: CGRect, feet: CGPoint, wide: Bool = false) -> Double {
        let unitX = wide ? 4.0 : 3.0
        let unitY = wide ? 3.0 : 4.0
        let across = Double(head.midX - feet.x) * unitX
        let down = max(0.1, Double(feet.y - head.midY) * unitY)
        return atan2(across, down) * 180 / Double.pi
    }

    private static func person(_ kind: ShotKind, _ title: String, _ pose: String, _ head: CGRect, _ feet: CGPoint,
                               _ tilt: ClosedRange<Double>, _ look: String, wide: Bool = false) -> Recipe {
        let lean = angle(head: head, feet: feet, wide: wide)
        return Recipe(kind: kind, title: title, pose: pose, head: head, feet: feet,
                      lean: lean, tilt: tilt, look: look, wide: wide)
    }

    private static func scene(_ kind: ShotKind, _ title: String, _ tip: String,
                              _ tilt: ClosedRange<Double>, _ look: String, wide: Bool = false) -> Recipe {
        return Recipe(kind: kind, title: title, pose: tip, head: nil, feet: nil, lean: 0, tilt: tilt, look: look, wide: wide)
    }

    // One recipe per kind in each list. For a pair or a seated group, `head` is one person's head, not the whole group.

    /// Phone upright, 3:4.
    static let all: [Recipe] = [
        person(.halfBody, "Half body, flash", "Hand in pocket, look down",
               CGRect(x: 0.42, y: 0.12, width: 0.22, height: 0.23), CGPoint(x: 0.50, y: 1.0), 0...8, "Flash"),
        person(.wallLean, "Lean on the wall", "Lean on wall, look down",
               CGRect(x: 0.39, y: 0.045, width: 0.26, height: 0.25), CGPoint(x: 0.13, y: 1.0), 3...22, "Flash"),
        person(.lookAway, "Look away, flash", "Hand near chin, look away",
               CGRect(x: 0.32, y: 0.10, width: 0.23, height: 0.22), CGPoint(x: 0.40, y: 1.0), 0...10, "Flash"),
        person(.fullBody, "Full body", "Hand in pocket, look away",
               CGRect(x: 0.44, y: 0.20, width: 0.12, height: 0.12), CGPoint(x: 0.50, y: 0.92), 0...6, "Low light"),
        person(.tiltedFull, "Full body, tilted", "One foot out, look away",
               CGRect(x: 0.19, y: 0.16, width: 0.13, height: 0.14), CGPoint(x: 0.65, y: 0.97), 10...20, "Flash"),
        person(.doorway, "Stand in a doorway", "Stand still, arms down",
               CGRect(x: 0.60, y: 0.31, width: 0.10, height: 0.08), CGPoint(x: 0.52, y: 0.92), 0...5, "Night lights"),
        person(.fromAbove, "Shot from above", "Kneel down, look at phone",
               CGRect(x: 0.40, y: 0.08, width: 0.28, height: 0.30), CGPoint(x: 0.58, y: 0.92), 0...10, "Flash"),
        person(.closeUp, "Close up of the face", "Tilt your head, no smile",
               CGRect(x: 0.21, y: 0.20, width: 0.41, height: 0.37), CGPoint(x: 0.46, y: 1.0), 0...10, "Warm light"),
        person(.seated, "Sit on the steps", "Sit close, hands on knees",
               CGRect(x: 0.43, y: 0.32, width: 0.16, height: 0.15), CGPoint(x: 0.55, y: 0.97), 0...5, "Old phone"),
        person(.sitAlone, "Sit down, one person", "Arms on knees, look away",
               CGRect(x: 0.31, y: 0.09, width: 0.30, height: 0.29), CGPoint(x: 0.50, y: 1.0), 0...10, "Low light"),
        person(.pair, "Two people, close up", "Heads close, one higher",
               CGRect(x: 0.44, y: 0.15, width: 0.30, height: 0.28), CGPoint(x: 0.55, y: 1.0), 0...8, "Old phone"),
        person(.railing, "Lean on the railing", "Lean on rail, look away",
               CGRect(x: 0.53, y: 0.15, width: 0.13, height: 0.13), CGPoint(x: 0.63, y: 0.97), 0...6, "Old phone"),
        person(.hood, "Hood up", "Hold hood with both hands",
               CGRect(x: 0.36, y: 0.11, width: 0.25, height: 0.22), CGPoint(x: 0.45, y: 1.0), 0...8, "Flash"),
        person(.crouch, "Crouch down", "Hug your knees, look away",
               CGRect(x: 0.57, y: 0.425, width: 0.15, height: 0.13), CGPoint(x: 0.67, y: 0.88), 0...5, "Old phone"),
        person(.sitStep, "Sit on a doorstep", "Arms on knees, look up",
               CGRect(x: 0.46, y: 0.16, width: 0.23, height: 0.24), CGPoint(x: 0.45, y: 0.98), 0...8, "Flash"),

        scene(.shelves, "Shop shelves", "Only shelves, no gaps", 4...12, "Old phone"),
        scene(.shopWindow, "Shop window at night", "Shop in middle, dark sides", 0...8, "Night lights"),
        scene(.trainWindow, "Train door window", "Bright window, dark door", 3...8, "Hazy"),
        scene(.sign, "Glowing sign", "Sign up high, dark below", 2...15, "Night lights"),
        scene(.treat, "Food shot", "Hold it low, lights behind", 4...15, "Warm light"),
        scene(.station, "Empty station", "Show lots of empty floor", 0...6, "Low light"),
        scene(.corridor, "Long hallway", "Far end in the top half", 0...5, "Old phone"),
        scene(.street, "Street after sunset", "Sky only in the top third", 0...6, "Low light"),
        scene(.view, "Dark view", "Keep most of it black", 0...5, "Dark"),
        scene(.mirror, "Mirror, no face", "Show outfit, not your face", 0...6, "Flash")
    ]

    /// Phone sideways, 4:3.
    static let allWide: [Recipe] = [
        person(.halfBody, "Half body, flash", "Hand in pocket, look down",
               CGRect(x: 0.49, y: 0.16, width: 0.15, height: 0.26), CGPoint(x: 0.60, y: 1.0), 0...15, "Flash", wide: true),
        person(.lookAway, "Eat on the street", "Take a bite, look down",
               CGRect(x: 0.51, y: 0.05, width: 0.185, height: 0.32), CGPoint(x: 0.70, y: 1.0), 0...8, "Night lights", wide: true),
        person(.sitAlone, "Sit in an alley", "Hug one knee, look down",
               CGRect(x: 0.65, y: 0.12, width: 0.16, height: 0.25), CGPoint(x: 0.53, y: 0.98), 0...8, "Flash", wide: true),
        person(.pair, "Two people by a gate", "One looks down, one away",
               CGRect(x: 0.45, y: 0.14, width: 0.13, height: 0.205), CGPoint(x: 0.48, y: 1.0), 0...6, "Flash", wide: true),
        person(.wallLean, "Lean on the wall", "Lean on wall, look down",
               CGRect(x: 0.50, y: 0.065, width: 0.155, height: 0.26), CGPoint(x: 0.35, y: 1.0), 0...18, "Flash", wide: true),
        person(.fullBody, "Full body", "Hand in pocket, look away",
               CGRect(x: 0.47, y: 0.18, width: 0.07, height: 0.115), CGPoint(x: 0.50, y: 0.94), 0...6, "Low light", wide: true),
        person(.seated, "Sit on the steps", "Sit close, hands on knees",
               CGRect(x: 0.45, y: 0.27, width: 0.10, height: 0.17), CGPoint(x: 0.52, y: 0.97), 0...5, "Old phone", wide: true),

        person(.railing, "Lean on the railing", "Lean on rail, look down",
               CGRect(x: 0.46, y: 0.07, width: 0.155, height: 0.24), CGPoint(x: 0.58, y: 1.0), 0...10, "Flash", wide: true),

        scene(.shopWindow, "Whole shop at night", "Shop fills the whole photo", 0...6, "Warm light", wide: true),
        scene(.corridor, "Long hallway", "Far end in the top half", 0...4, "Old phone", wide: true),
        scene(.shelves, "Shop shelves", "Only shelves, no gaps", 0...12, "Old phone", wide: true),
        scene(.sign, "Glowing sign", "Sign up high, dark below", 0...12, "Night lights", wide: true),
        scene(.station, "Empty station", "Show lots of empty floor", 0...6, "Low light", wide: true),
        scene(.street, "Street after sunset", "Sky only in the top third", 0...6, "Low light", wide: true),
        scene(.view, "Dark view", "Keep most of it black", 0...5, "Dark", wide: true),
        scene(.treat, "Food shot", "Hold it low, lights behind", 0...15, "Warm light", wide: true)
    ]

    /// The half body shot, fitted to the place. The words are names the camera gives a background.
    static let spots: [(words: [String], recipe: Recipe)] = [
        (words: ["alley", "brick", "graffiti", "tunnel"], recipe:
            person(.halfBody, "Half body in an alley", "Hold bag strap, chin up",
                   CGRect(x: 0.54, y: 0.165, width: 0.18, height: 0.185), CGPoint(x: 0.62, y: 1.0), 0...6, "Flash")),
        (words: ["street", "road", "car", "city", "cityscape", "sign", "neon", "crosswalk", "storefront", "shop", "store"], recipe:
            person(.halfBody, "Half body on a street", "Thumbs in jeans, look down",
                   CGRect(x: 0.42, y: 0.07, width: 0.175, height: 0.235), CGPoint(x: 0.50, y: 1.0), 0...6, "Flash")),
        (words: ["gate", "fence", "ironwork", "lattice"], recipe:
            person(.halfBody, "Half body by a gate", "Tilt your head, no smile",
                   CGRect(x: 0.44, y: 0.155, width: 0.32, height: 0.305), CGPoint(x: 0.47, y: 1.0), 0...6, "Flash")),
        (words: ["balcony", "railing", "terrace", "handrail", "banister"], recipe:
            person(.halfBody, "Half body, balcony", "Hand in hair, look down",
                   CGRect(x: 0.32, y: 0.15, width: 0.27, height: 0.27), CGPoint(x: 0.45, y: 1.0), 0...8, "Night lights"))
    ]

    static let spotsWide: [(words: [String], recipe: Recipe)] = [
        (words: ["street", "road", "city", "cityscape", "sign", "neon", "storefront", "shop", "store", "window", "rain", "umbrella"], recipe:
            person(.halfBody, "Umbrella at night", "Umbrella up, look at phone",
                   CGRect(x: 0.49, y: 0.195, width: 0.15, height: 0.26), CGPoint(x: 0.66, y: 1.0), 8...20, "Flash", wide: true))
    ]

    static func list(wide: Bool) -> [Recipe] { return wide ? allWide : all }

    static func of(_ kind: ShotKind, wide: Bool = false) -> Recipe {
        let from = list(wide: wide)
        return from.first(where: { $0.kind == kind }) ?? from[0]
    }

    /// Usual box for the subject of a scene.
    static func box(_ kind: ShotKind, wide: Bool = false) -> CGRect {
        if wide { return wideBox(kind) }
        switch kind {
        case .shopWindow: return CGRect(x: 0.12, y: 0.20, width: 0.65, height: 0.70)
        case .trainWindow: return CGRect(x: 0.46, y: 0.29, width: 0.34, height: 0.62)
        case .sign: return CGRect(x: 0.42, y: 0.15, width: 0.50, height: 0.45)
        case .treat: return CGRect(x: 0.12, y: 0.52, width: 0.80, height: 0.45)
        case .station: return CGRect(x: 0.08, y: 0.30, width: 0.84, height: 0.62)
        case .view: return CGRect(x: 0.56, y: 0.33, width: 0.22, height: 0.22)
        case .street: return CGRect(x: 0.10, y: 0.33, width: 0.80, height: 0.55)
        default: return CGRect(x: 0.04, y: 0.04, width: 0.92, height: 0.92)
        }
    }

    private static func wideBox(_ kind: ShotKind) -> CGRect {
        switch kind {
        case .shopWindow: return CGRect(x: 0.14, y: 0.08, width: 0.78, height: 0.86)
        case .sign: return CGRect(x: 0.48, y: 0.12, width: 0.38, height: 0.50)
        case .treat: return CGRect(x: 0.20, y: 0.42, width: 0.60, height: 0.54)
        case .view: return CGRect(x: 0.56, y: 0.33, width: 0.20, height: 0.24)
        case .station: return CGRect(x: 0.06, y: 0.28, width: 0.88, height: 0.64)
        case .street: return CGRect(x: 0.08, y: 0.33, width: 0.84, height: 0.57)
        default: return CGRect(x: 0.04, y: 0.04, width: 0.92, height: 0.92)
        }
    }
}

// MARK: - Small helpers

private func unit(_ v: Double) -> Double { return min(1, max(0, v)) }

private func mirror(_ r: CGRect) -> CGRect {
    return CGRect(x: 1 - r.maxX, y: r.minY, width: r.width, height: r.height)
}

private func middle(_ r: CGRect) -> CGPoint { return CGPoint(x: r.midX, y: r.midY) }

/// In shares of the frame, not true distance, so the limits hold for both shapes.
private func far(_ a: CGPoint, _ b: CGPoint) -> Double {
    return Double(hypot(a.x - b.x, a.y - b.y))
}

// MARK: - Reading the background

/// Measures of one frame. People are painted out first, so they never count as background.
private struct Scan {
    static let cols = Coach.cols
    static let rows = Coach.rows

    var v: [Double]
    var hidden: [Bool]
    var median = 0.0
    var low = 0.0
    var high = 0.0
    var cut = 170.0              // Brighter than this counts as a light
    var tone: [Double] = []      // 12 x 16, steady when only the exposure changes
    var toneHidden: [Bool] = []
    var midDetail = 0.0
    var floorDetail = 0.0
    var coverage = 0.0           // Share of the frame with fine detail
    var stripes = 0.0            // Rows of shelves or steps
    var blob: CGRect?            // Largest bright shape
    var opening: CGRect?         // Bright shape closed in by dark
    var openingForce = 0.0
    var wallEdge: Double?        // x of a floor-to-ceiling edge
    var wallRight = true
    var wallForce = 0.0
    private var sum: [Double] = []
    private var squares: [Double] = []
    private var hots: [Double] = []
    private var darks: [Double] = []

    init(luma: [Double], hide: [CGRect]) {
        let cols = Scan.cols
        let rows = Scan.rows
        let n = cols * rows
        v = luma.count == n ? luma : [Double](repeating: 0, count: n)
        hidden = [Bool](repeating: false, count: n)
        for box in hide {
            let b = Scan.cells(box)
            for r in b.r0..<b.r1 {
                for c in b.c0..<b.c1 { hidden[r * cols + c] = true }
            }
        }
        var seen: [Double] = []
        seen.reserveCapacity(n)
        for i in 0..<n where !hidden[i] { seen.append(v[i]) }
        if seen.count < n / 10 { seen = v }
        seen.sort()
        let count = seen.count
        median = seen[count / 2]
        low = seen[count / 20]
        high = seen[min(count - 1, count * 99 / 100)]
        cut = min(235, max(170, 2 * median))
        paintOut()
        buildSums()
        buildTone()
        measureDetail()
        findWall()
        findShape()
    }

    static func cells(_ box: CGRect) -> (c0: Int, c1: Int, r0: Int, r1: Int) {
        let x0 = min(1, max(0, Double(box.minX)))
        let x1 = min(1, max(0, Double(box.maxX)))
        let y0 = min(1, max(0, Double(box.minY)))
        let y1 = min(1, max(0, Double(box.maxY)))
        let c0 = min(cols - 1, Int(x0 * Double(cols)))
        let r0 = min(rows - 1, Int(y0 * Double(rows)))
        let c1 = min(cols, max(c0 + 1, Int((x1 * Double(cols)).rounded())))
        let r1 = min(rows, max(r0 + 1, Int((y1 * Double(rows)).rounded())))
        return (c0, c1, r0, r1)
    }

    /// Fills hidden cells from the background to the left and right.
    private mutating func paintOut() {
        let cols = Scan.cols
        for r in 0..<Scan.rows {
            var c = 0
            while c < cols {
                if !hidden[r * cols + c] { c += 1; continue }
                let start = c
                while c < cols && hidden[r * cols + c] { c += 1 }
                var a = median
                var b = median
                if start > 0 { a = v[r * cols + start - 1] }
                if c < cols { b = v[r * cols + c] }
                if start == 0 && c < cols { a = b }
                if start > 0 && c == cols { b = a }
                let run = Double(c - start + 1)
                for k in start..<c {
                    let t = Double(k - start + 1) / run
                    v[r * cols + k] = a + (b - a) * t
                }
            }
        }
    }

    private mutating func buildSums() {
        let cols = Scan.cols
        let wide = cols + 1
        let size = wide * (Scan.rows + 1)
        sum = [Double](repeating: 0, count: size)
        squares = sum
        hots = sum
        darks = sum
        for r in 0..<Scan.rows {
            var s = 0.0
            var q = 0.0
            var h = 0.0
            var d = 0.0
            for c in 0..<cols {
                let x = v[r * cols + c]
                s += x
                q += x * x
                if x > cut { h += 1 }
                if x < 45 { d += 1 }
                let i = (r + 1) * wide + c + 1
                sum[i] = sum[i - wide] + s
                squares[i] = squares[i - wide] + q
                hots[i] = hots[i - wide] + h
                darks[i] = darks[i - wide] + d
            }
        }
    }

    private func total(_ t: [Double], _ b: (c0: Int, c1: Int, r0: Int, r1: Int)) -> Double {
        let wide = Scan.cols + 1
        let lower = t[b.r1 * wide + b.c1] - t[b.r1 * wide + b.c0]
        let upper = t[b.r0 * wide + b.c1] - t[b.r0 * wide + b.c0]
        return lower - upper
    }

    private func area(_ b: (c0: Int, c1: Int, r0: Int, r1: Int)) -> Double {
        return Double((b.c1 - b.c0) * (b.r1 - b.r0))
    }

    func mean(_ box: CGRect) -> Double {
        let b = Scan.cells(box)
        return total(sum, b) / area(b)
    }

    /// The small spot that is brightest against what is around it. Stays with the last one when it can.
    func spark(near last: CGPoint?, least: Double = 22) -> CGRect? {
        var best: CGRect?
        var top = least
        for i in 0..<17 {
            for j in 0..<15 {
                let x = 0.1 + 0.05 * Double(i)
                let y = 0.1 + 0.05 * Double(j)
                let spot = CGRect(x: x - 0.045, y: y - 0.04, width: 0.09, height: 0.08)
                let around = CGRect(x: x - 0.14, y: y - 0.12, width: 0.28, height: 0.24)
                var force = mean(spot) - mean(around)
                if let p = last, hypot(Double(p.x) - x, Double(p.y) - y) < 0.15 { force = force * 1.5 + 8 }
                if force > top {
                    top = force
                    best = spot
                }
            }
        }
        return best
    }

    func spread(_ box: CGRect) -> Double {
        let b = Scan.cells(box)
        let n = area(b)
        let m = total(sum, b) / n
        return max(0, total(squares, b) / n - m * m).squareRoot()
    }

    func hot(_ box: CGRect) -> Double {
        let b = Scan.cells(box)
        return total(hots, b) / area(b)
    }

    func dark(_ box: CGRect) -> Double {
        let b = Scan.cells(box)
        return total(darks, b) / area(b)
    }

    /// How good the background is for a head in this box, 0...1.
    func spot(_ head: CGRect) -> Double {
        let near = head.insetBy(dx: -head.width * 0.15, dy: -head.height * 0.15)
        let even = 1 - unit(spread(near) / (0.6 * (mean(near) + 30)))
        let clean = 1 - unit(hot(near) * 5)
        // A lamp beside or above the head is welcome
        let around = CGRect(x: head.minX - 0.25, y: head.minY - 0.25, width: head.width + 0.5, height: head.height + 0.25)
        let a = Scan.cells(around)
        let b = Scan.cells(near)
        let lights = max(0, total(hots, a) - total(hots, b))
        let beside = unit(lights / 20)
        var value = 0.4 * even
        value += 0.45 * clean
        value += 0.15 * beside
        return value
    }

    private mutating func buildTone() {
        let base = median + 40
        tone.reserveCapacity(192)
        toneHidden.reserveCapacity(192)
        for r in 0..<16 {
            for c in 0..<12 {
                let b = (c0: c * 4, c1: c * 4 + 4, r0: r * 4, r1: r * 4 + 4)
                let m = total(sum, b) / 16
                tone.append(m / (m + base))
                toneHidden.append(hidden[(r * 4 + 2) * Scan.cols + c * 4 + 2])
            }
        }
    }

    /// Share of the view that differs from an older one, after allowing for a small camera move.
    func change(from old: [Double], oldHidden: [Bool], skip: CGRect?) -> Double {
        if old.count != 192 || tone.count != 192 { return 1 }
        var best = 1.0
        for dy in -4...4 {
            for dx in -3...3 {
                var used = 0.0
                var off = 0.0
                for r in 0..<16 {
                    let rr = r + dy
                    if rr < 0 || rr > 15 { continue }
                    for c in 0..<12 {
                        let cc = c + dx
                        if cc < 0 || cc > 11 { continue }
                        let i = r * 12 + c
                        let j = rr * 12 + cc
                        if toneHidden[i] || oldHidden[j] { continue }
                        if let s = skip {
                            let p = CGPoint(x: (Double(c) + 0.5) / 12, y: (Double(r) + 0.5) / 16)
                            if s.contains(p) { continue }
                        }
                        used += 1
                        if abs(tone[i] - old[j]) > 0.18 { off += 1 }
                    }
                }
                if used >= 24 { best = min(best, off / used) }
            }
        }
        return best
    }

    private mutating func measureDetail() {
        let cols = Scan.cols
        let rows = Scan.rows
        let all = mean(CGRect(x: 0, y: 0, width: 1, height: 1)) + 25
        var tiles = [Double](repeating: 0, count: 48)
        var mid = 0.0
        var midCount = 0.0
        var floor = 0.0
        var floorCount = 0.0
        for r in 0..<(rows - 1) {
            for c in 0..<(cols - 1) {
                let i = r * cols + c
                let g = min(1, (abs(v[i + 1] - v[i]) + abs(v[i + cols] - v[i])) / all)
                tiles[(r / 8) * 6 + c / 8] += g / 64
                if r >= 13 && r < 39 { mid += g; midCount += 1 }
                if r >= 46 { floor += g; floorCount += 1 }
            }
        }
        midDetail = mid / midCount
        floorDetail = floor / floorCount
        coverage = Double(tiles.filter { $0 > 0.12 }.count) / 48

        // Count bright-dark turns down the rows
        var turns = 0
        var last = mean(CGRect(x: 0.1, y: 0, width: 0.8, height: 1.0 / Double(rows)))
        var way = 0
        let step = 0.12 * all
        for r in 1..<rows {
            let m = mean(CGRect(x: 0.1, y: (Double(r) + 0.01) / Double(rows), width: 0.8, height: 0.9 / Double(rows)))
            if m > last + step {
                if way != 1 { turns += 1 }
                way = 1
                last = m
            } else if m < last - step {
                if way != -1 { turns += 1 }
                way = -1
                last = m
            } else if (way == 1 && m > last) || (way == -1 && m < last) {
                last = m
            }
        }
        stripes = unit(Double(turns - 3) / 5)
    }

    /// Looks for a lit wall on one side with a straight edge from top to bottom.
    private mutating func findWall() {
        let cols = Scan.cols
        for c in 9...(cols - 9) {
            let x = Double(c) / Double(cols)
            if x > 0.46 && x < 0.54 { continue }
            var signed = 0.0
            var plus = 0.0
            for r in 0..<16 {
                let left = total(sum, (c0: c - 4, c1: c - 1, r0: r * 4, r1: r * 4 + 4)) / 12
                let right = total(sum, (c0: c + 1, c1: c + 4, r0: r * 4, r1: r * 4 + 4)) / 12
                let d = right - left
                signed += d / 16
                if d > 8 { plus += 1.0 / 16 }
                if d < -8 { plus -= 1.0 / 16 }
            }
            let onRight = signed > 0
            // The wall is the lit part and takes the smaller side
            if onRight != (x > 0.5) { continue }
            if abs(plus) < 0.8 { continue }
            let all = mean(CGRect(x: 0, y: 0, width: 1, height: 1)) + 20
            let force = unit((abs(signed) / all - 0.15) / 0.45)
            if force > wallForce {
                wallForce = force
                wallEdge = x
                wallRight = onRight
            }
        }
    }

    /// Splits the frame into bright and dark and boxes the largest bright shape.
    private mutating func findShape() {
        let cols = Scan.cols
        let rows = Scan.rows
        let n = cols * rows
        var bins = [Double](repeating: 0, count: 256)
        var all = 0.0
        for x in v {
            bins[min(255, max(0, Int(x)))] += 1
            all += x
        }
        var count = 0.0
        var part = 0.0
        var best = 0.0
        var split = 128.0
        var darkMean = 0.0
        var brightMean = 0.0
        for i in 0..<255 {
            count += bins[i]
            part += bins[i] * (Double(i) + 0.5)
            let rest = Double(n) - count
            if count < 1 || rest < 1 { continue }
            let a = part / count
            let b = max(0, all - part) / rest
            let gain = count * rest * (a - b) * (a - b)
            if gain > best {
                best = gain
                split = Double(i + 1)
                darkMean = a
                brightMean = b
            }
        }
        if brightMean < 1.7 * darkMean + 20 { return }

        // Widen by one cell so plants or bars do not break a window into pieces
        var on = [Bool](repeating: false, count: n)
        for r in 0..<rows {
            for c in 0..<cols where v[r * cols + c] >= split {
                on[r * cols + c] = true
                if c + 1 < cols { on[r * cols + c + 1] = true }
                if r + 1 < rows { on[(r + 1) * cols + c] = true }
            }
        }
        var seen = [Bool](repeating: false, count: n)
        var top: [Int] = []
        for i in 0..<n where on[i] && !seen[i] {
            var group: [Int] = []
            var stack: [Int] = [i]
            seen[i] = true
            while let k = stack.popLast() {
                group.append(k)
                let c = k % cols
                let r = k / cols
                if c > 0 && on[k - 1] && !seen[k - 1] { seen[k - 1] = true; stack.append(k - 1) }
                if c + 1 < cols && on[k + 1] && !seen[k + 1] { seen[k + 1] = true; stack.append(k + 1) }
                if r > 0 && on[k - cols] && !seen[k - cols] { seen[k - cols] = true; stack.append(k - cols) }
                if r + 1 < rows && on[k + cols] && !seen[k + cols] { seen[k + cols] = true; stack.append(k + cols) }
            }
            if group.count > top.count { top = group }
        }
        if top.count < 8 { return }
        let xs = top.map { $0 % cols }.sorted()
        let ys = top.map { $0 / cols }.sorted()
        let trim = top.count / 50
        let x0 = Double(xs[trim]) / Double(cols)
        let x1 = Double(xs[xs.count - 1 - trim]) / Double(cols)
        let y0 = Double(ys[trim]) / Double(rows)
        let y1 = Double(ys[ys.count - 1 - trim]) / Double(rows)
        let wide = max(0.03, x1 - x0)
        let tall = max(0.03, y1 - y0)
        let box = CGRect(x: x0, y: y0, width: wide, height: tall)
        blob = box
        let fill = Double(top.count) / Double(n) / (wide * tall)
        let closed = x0 > 0.04 && x1 < 0.96 && tall < 0.93
        if closed && wide >= 0.16 && tall >= 0.25 && fill > 0.45 {
            opening = box
            let contrast = (brightMean - darkMean) / (brightMean + darkMean + 10)
            openingForce = unit((contrast - 0.25) / 0.4)
        }
    }

    var depth: Double {
        let busy = unit((midDetail - 0.06) / 0.14)
        let clear = unit(1.5 * (midDetail - floorDetail) / (midDetail + 0.02))
        return busy * (0.6 + 0.4 * clear)
    }
}

// MARK: - Director

/// Picks a shot for the background, then gives one step at a time.
/// Not safe across threads: always call it on the same queue.
final class Director {
    private struct Choice {
        var plan: Plan
        var fit: Double
        var spot: Double
        var flipped: Bool
    }

    /// One thing to get right. The loose test applies once it has been met.
    private struct Check {
        let id: String
        let tight: Bool
        let loose: Bool
        let text: String
        let move: Move
    }

    private var locked: Choice?
    private var mode = GuideMode.any
    private var guest = false        // Someone stays in view, though the user did not ask for poses
    private var guestAtLock = false
    private var wantsPose = false    // The next shot must have a person in it
    private var manual = false
    private var used: Set<ShotKind> = []
    private var wantsAnother = false
    private var baseTone: [Double] = []
    private var baseHidden: [Bool] = []
    private var steep = false
    private var baseSteep = false
    private var baseGroup = 1
    private var changeSince: Double?
    private var changeLast = 0.0
    private var worse = false
    private var tick = 0
    private var hadLabels = false
    private var recent: [ShotKind] = []  // Kept over resets, so ideas stay fresh
    private var lastTime: Double?
    private var wide = false     // Shape of the last reading

    private var personSince: Double?
    private var personLast: Double?
    private var groupSince: Double?
    private var groupSize = 1
    private var head: CGRect?
    private var headLast = 0.0
    private var heads: [CGRect] = []
    private var thing: CGRect?
    private var thingLast = 0.0

    private var met: Set<String> = []
    private var poseStart: Double?
    private var posed = false
    private var ready = false
    private var badSince: Double?
    private var failing = ""     // The step on screen
    private var lightSince: Double?

    init() {}

    /// True while the shot on screen has a person in it.
    var directing: Bool { return locked?.plan.head != nil }

    func reset() {
        locked = nil
        mode = .any
        guest = false
        guestAtLock = false
        wantsPose = false
        manual = false
        used = []
        wantsAnother = false
        baseTone = []
        baseHidden = []
        steep = false
        baseSteep = false
        baseGroup = 1
        changeSince = nil
        worse = false
        tick = 0
        hadLabels = false
        lastTime = nil
        personSince = nil
        personLast = nil
        groupSince = nil
        groupSize = 1
        head = nil
        heads = []
        thing = nil
        clearSteps()
    }

    /// The phone was turned: nothing measured in the old frame counts any more.
    private func turned() {
        locked = nil
        manual = false
        used = []
        wantsAnother = false
        baseTone = []
        baseHidden = []
        changeSince = nil
        worse = false
        head = nil
        heads = []
        thing = nil
        groupSince = nil
        clearSteps()
    }

    /// The next reading gets the next best shot for this background.
    func another() { wantsAnother = true }

    func next(_ r: Reading) -> Advice {
        if let t = lastTime, r.time < t || r.time - t > 5 {
            let keep = wantsAnother
            reset()
            wantsAnother = keep
        }
        lastTime = r.time
        tick += 1
        if r.wide != wide {
            wide = r.wide
            turned()
        }

        readPeople(r)
        let scan = Scan(luma: r.luma, hide: hiding(r))
        if let p = r.pitch, !r.solo {
            if p > 30 { steep = true }
            if p < 22 { steep = false }
        } else {
            steep = false
        }
        // The first guess is made before the place is recognised, so choose once more
        if !hadLabels && !r.labels.isEmpty {
            hadLabels = true
            if !manual && head == nil { locked = nil }
        }
        updatePlan(r, scan)
        guard let choice = locked else {
            return Advice(score: 0, title: "", text: "Getting ready", ready: false, move: .stay, plan: nil, parts: [], subject: nil)
        }
        if choice.plan.head != nil { return guidePerson(r, scan, choice) }
        return guideScene(r, scan, choice)
    }

    // MARK: People in the frame

    /// Vision boxes a face from brow to chin and square, so it is grown to a whole head.
    private func wholeHead(_ f: CGRect) -> CGRect {
        if f.width <= 0 { return f }
        // A square is 3:4 in upright shares and 4:3 in sideways ones
        if f.height / f.width >= (wide ? 1.51 : 0.85) { return f }
        return CGRect(x: f.minX - f.width * 0.075, y: f.minY - f.height * 0.45, width: f.width * 1.15, height: f.height * 1.55)
    }

    private func headOf(body b: CGRect) -> CGRect {
        let w = b.width * 0.42
        return CGRect(x: b.midX - w / 2, y: b.minY, width: w, height: min(b.height, w * (wide ? 1.95 : 1.1)))
    }

    private func readPeople(_ r: Reading) {
        var now = GuideMode.any
        if r.people || r.solo { now = .pose } else if r.scenes { now = .scene }
        if now != mode {
            mode = now
            locked = nil
            manual = false
            used = []
            groupSize = 1
        }
        if mode == .scene {
            head = nil
            heads = []
            personSince = nil
            personLast = nil
            groupSince = nil
            guest = false
            return
        }
        // Many faces without bodies are magazine covers or posters
        let covers = mode != .pose && r.bodies.isEmpty && r.faces.count >= 4
        var found: [CGRect] = []
        let near: CGFloat = wide ? 0.0375 : 0.05  // The same face takes a smaller share of a wide frame
        if !covers {
            let big = r.faces.map { $0.width }.max() ?? 0
            for f in r.faces where f.width >= near && f.width >= big * 0.5 { found.append(wholeHead(f)) }
            if found.isEmpty, mode == .pose || directing {
                // Far away faces are small
                for f in r.faces where f.width >= near / 2 && f.width >= big * 0.5 { found.append(wholeHead(f)) }
            }
            if found.isEmpty {
                for b in r.bodies where b.width >= near * 2 { found.append(headOf(body: b)) }
            }
        }

        if found.isEmpty {
            // A person who looks away can lose the face for a moment
            let hold = ready || poseStart != nil ? 1.6 : 1.0
            if head != nil && r.time - headLast > hold {
                head = nil
                heads = []
            }
            if let last = personLast, r.time - last > 0.6 { personSince = nil }
        } else {
            if personSince == nil { personSince = r.time }
            personLast = r.time
            headLast = r.time
            heads = found
            var main = found[0]
            var best = -10.0
            for h in found {
                var value = Double(h.width)
                if let old = head { value -= 0.5 * far(middle(h), middle(old)) }
                if value > best {
                    best = value
                    main = h
                }
            }
            head = blend(head, main)
        }

        // The group must hold for a moment before it counts
        if found.count >= 2 {
            if groupSince == nil { groupSince = r.time }
            if let s = groupSince, r.time - s >= 0.6 { groupSize = max(2, min(4, found.count)) }
        } else if found.count == 1 {
            groupSince = nil
        }

        // A passing face does not count, one that stays for a second does
        if let s = personSince, let last = personLast, last - s >= 1 { guest = true }
        if guest {
            var gone = true
            if let last = personLast, r.time - last < 4 { gone = false }
            if gone {
                guest = false
                groupSize = 1
            }
        }
    }

    private func blend(_ old: CGRect?, _ new: CGRect) -> CGRect {
        guard let o = old, far(middle(o), middle(new)) < 0.15 else { return new }
        return CGRect(x: (o.minX + new.minX) / 2, y: (o.minY + new.minY) / 2,
                      width: (o.width + new.width) / 2, height: (o.height + new.height) / 2)
    }

    private func hiding(_ r: Reading) -> [CGRect] {
        if !directing && personSince == nil { return [] }
        var out: [CGRect] = r.bodies
        for h in heads {
            out.append(h.insetBy(dx: -h.width * 0.15, dy: -h.height * 0.15))
            out.append(CGRect(x: h.midX - h.width * 1.4, y: h.maxY, width: h.width * 2.8, height: max(0.01, 1 - h.maxY)))
        }
        return out
    }

    // MARK: Choosing the shot

    private func updatePlan(_ r: Reading, _ scan: Scan) {
        if wantsAnother, let old = locked {
            wantsAnother = false
            used.insert(old.plan.recipe.kind)
            let every = wantsPose ? peopleChoices(r, scan) : ideas(r, scan)
            wantsPose = false
            var list = every.filter { !used.contains($0.plan.recipe.kind) }
            if list.isEmpty {
                used = [old.plan.recipe.kind]
                list = every.filter { !used.contains($0.plan.recipe.kind) }
            }
            // Poses and pictures without people take turns when they are about as good
            let wasPose = old.plan.head != nil
            for i in list.indices where (list[i].plan.head != nil) != wasPose { list[i].fit += 0.25 }
            if let pick = top(list) { lock(pick, scan, byHand: true) }
            return
        }
        wantsAnother = false
        guard let now = locked else {
            if let pick = top(fresh(choices(r, scan))) { lock(pick, scan, byHand: false) }
            return
        }

        // Someone stepped in and stayed, so give them a pose
        if guest && now.plan.head == nil && now.plan.recipe.kind != .mirror && !(manual && guestAtLock) {
            if let pick = top(peopleChoices(r, scan)) { lock(pick, scan, byHand: false) }
            return
        }

        // A shot picked by hand may need a new angle first, so follow the view until then
        if manual && now.plan.recipe.kind == .fromAbove && !steep && r.pitch != nil {
            baseTone = scan.tone
            baseHidden = scan.toneHidden
            changeSince = nil
            return
        }

        var skip: CGRect?
        if let h = now.plan.head {
            skip = CGRect(x: h.midX - h.width * 1.4, y: h.minY, width: h.width * 2.8, height: 1 - h.minY)
        }
        let share = scan.change(from: baseTone, oldHidden: baseHidden, skip: skip)
        let someone = head != nil || (guest && now.plan.head != nil)
        var changed = share > 0.5
        if !manual {
            if steep != baseSteep { changed = true }
            if directing && groupSize >= 2 && baseGroup < 2 { changed = true }
            if !someone {
                if share > 0.42 { changed = true }
                if tick % 3 == 0 { worse = isWorse(now, choices(r, scan), scan, share) }
                if worse { changed = true }
            }
        }
        if changed {
            if changeSince == nil { changeSince = r.time }
            changeLast = r.time
        } else if r.time - changeLast > 0.4 {
            changeSince = nil
        }
        if changed, let since = changeSince, r.time - since > 1.5 {
            used = []
            var list = choices(r, scan)
            // Stay with the same shot when it is about as good
            for i in list.indices where list[i].plan.recipe.kind == now.plan.recipe.kind { list[i].fit += 0.03 }
            guard let pick = top(list) else { return }
            if same(pick, now) {
                // Only the light changed, so keep the spot and the steps already done
                baseTone = scan.tone
                baseHidden = scan.toneHidden
                baseSteep = steep
                baseGroup = groupSize
                changeSince = nil
                worse = false
            } else {
                lock(pick, scan, byHand: false)
            }
        }
    }

    private func same(_ a: Choice, _ b: Choice) -> Bool {
        guard a.plan.recipe.kind == b.plan.recipe.kind, a.plan.recipe.title == b.plan.recipe.title else { return false }
        guard let p = a.plan.head, let q = b.plan.head else { return false }
        return far(middle(p), middle(q)) < 0.08
    }

    private func isWorse(_ now: Choice, _ list: [Choice], _ scan: Scan, _ share: Double) -> Bool {
        guard let best = top(list) else { return false }
        guard let same = list.first(where: { $0.plan.recipe.kind == now.plan.recipe.kind }) else { return true }
        var fit = same.fit
        if now.plan.recipe.kind == .doorway {
            // The lit opening is meant to be behind the head, so only its place counts
            if let a = now.plan.head, let b = same.plan.head, far(middle(a), middle(b)) > 0.12 { fit -= 0.3 }
        } else if let h = now.plan.head {
            fit -= 0.35 * max(0, same.spot - scan.spot(h))
        }
        let gain = best.fit - fit
        // From a pose to a picture without people, or back, only when it is clearly better
        if (best.plan.head == nil) != (now.plan.head == nil) { return gain > 0.2 }
        if gain > 0.2 { return true }
        return share > 0.10 && gain > 0.04 && best.plan.recipe.kind != now.plan.recipe.kind
    }

    private func top(_ list: [Choice]) -> Choice? {
        return list.max(by: { $0.fit < $1.fit })
    }

    private func lock(_ c: Choice, _ scan: Scan, byHand: Bool) {
        recent.removeAll { $0 == c.plan.recipe.kind }
        recent.append(c.plan.recipe.kind)
        if recent.count > 2 { recent.removeFirst() }
        locked = c
        manual = byHand
        baseTone = scan.tone
        baseHidden = scan.toneHidden
        baseSteep = steep
        baseGroup = groupSize
        guestAtLock = guest
        changeSince = nil
        worse = false
        thing = nil
        clearSteps()
    }

    private func clearSteps() {
        met = []
        poseStart = nil
        posed = false
        ready = false
        badSince = nil
        failing = ""
        lightSince = nil
    }

    /// Marks down the last two shots a little, so the same one does not come up everywhere.
    private func fresh(_ list: [Choice]) -> [Choice] {
        var out = list
        for i in out.indices where recent.contains(out[i].plan.recipe.kind) && out[i].plan.head != nil { out[i].fit -= 0.07 }
        return out
    }

    private func choices(_ r: Reading, _ scan: Scan) -> [Choice] {
        if mode == .any && guest { return peopleChoices(r, scan) }
        return ideas(r, scan)
    }

    /// Everything the mode allows, best for this background first in fit.
    private func ideas(_ r: Reading, _ scan: Scan) -> [Choice] {
        if mode == .pose { return peopleChoices(r, scan) }
        var scenes = sceneChoices(r, scan)
        if mode == .scene { return scenes }
        for i in scenes.indices {
            // A clear subject such as food or a view beats a pose, a guess does not
            let kind = scenes[i].plan.recipe.kind
            if kind == .street {
                scenes[i].fit -= 0.12
            } else {
                let sure = label(r, proof(kind))
                scenes[i].fit += 0.45 * unit((sure - 0.15) / 0.25) - 0.05
                // Fine texture alone is not a shelf, a bright shape alone is not a train door
                let guess = kind == .shelves || kind == .trainWindow
                if guess && sure < 0.15 { scenes[i].fit -= 0.30 }
            }
        }
        return peopleChoices(r, scan) + scenes
    }

    /// Names that make a picture without people the clear choice.
    private func proof(_ kind: ShotKind) -> [String] {
        switch kind {
        case .shelves: return ["shelf", "shelves", "bookshelf", "bookcase", "magazine", "library", "bookstore", "newsstand"]
        case .shopWindow: return ["shop", "store", "storefront", "florist", "market"]
        case .trainWindow: return ["train", "subway", "metro", "tram"]
        case .sign: return ["signage", "neon", "billboard", "sign"]
        case .treat: return Director.foods
        case .station: return ["station", "platform", "airport", "terminal", "escalator"]
        case .corridor: return ["corridor", "hallway", "tunnel", "aisle"]
        case .view: return Director.views
        case .mirror: return ["mirror"]
        default: return []
        }
    }

    private static let foods = ["dessert", "food", "cake", "ice", "icecream", "cream", "pastry", "donut", "doughnut", "cookie",
                                "candy", "chocolate", "drink", "bread", "crepe", "waffle", "burger", "hamburger", "fruit"]
    private static let views = ["waterfall", "forest", "mountain", "river", "lake", "ocean", "beach", "cliff", "canyon", "valley",
                                "jungle", "landscape", "creek", "cave", "hill", "shore", "sea"]

    /// Highest confidence of any label holding one of these words.
    private func label(_ r: Reading, _ words: [String]) -> Double {
        var best = 0.0
        for (name, sure) in r.labels where sure > best {
            let bits = name.lowercased().split(whereSeparator: { !$0.isLetter }).map { String($0) }
            for bit in bits {
                if words.contains(bit) || (bit.hasSuffix("s") && words.contains(String(bit.dropLast()))) {
                    best = sure
                    break
                }
            }
        }
        return unit(best)
    }

    // MARK: Shots of people

    private func peopleChoices(_ r: Reading, _ scan: Scan) -> [Choice] {
        let whole = CGRect(x: 0, y: 0, width: 1, height: 1)
        let leftDark = scan.dark(CGRect(x: 0, y: 0, width: 0.5, height: 1))
        let rightDark = scan.dark(CGRect(x: 0.5, y: 0, width: 0.5, height: 1))
        let darkest = max(leftDark, rightDark)
        let sideGap = unit(abs(leftDark - rightDark) / 0.4)
        let group = groupSize
        let depth = scan.depth
        let roll = abs(r.roll ?? 0)
        let night = 1 - unit((scan.median - 45) / 45)
        let day = unit((scan.median - 70) / 40)
        let alley = label(r, ["alley"])
        let lit = scan.mean(CGRect(x: 0, y: 0, width: 0.5, height: 1)) - scan.mean(CGRect(x: 0.5, y: 0, width: 0.5, height: 1))

        var out: [Choice] = []
        for usual in Recipe.list(wide: r.wide) {
            guard usual.head != nil else { continue }
            // Nobody holds the phone, so it can not point down or be held crooked
            if r.solo && (usual.kind == .fromAbove || usual.kind == .tiltedFull) { continue }
            let recipe = usual.kind == .halfBody ? halfBody(r, usual) : usual
            var kind = 0.0
            switch recipe.kind {
            case .halfBody:
                kind = 0.50 + 0.25 * unit((scan.dark(whole) - 0.5) / 0.4)
                kind += 0.10 * night
                kind += 0.30 * label(r, ["alley", "street", "road", "city", "gate", "fence", "neon", "graffiti", "storefront"])
                if !r.wide { kind = max(kind, 0.62 + 0.30 * label(r, ["balcony"])) }
            case .wallLean:
                // A dark-to-light edge is only a guess at a wall, and the names of the place may say otherwise
                let named = label(r, ["brick", "shutter", "wall"])
                let trust = r.labels.isEmpty || named > 0.12 ? 0.80 : 0.40
                kind = 0.15 + trust * scan.wallForce
                // In an alley there is brick on both sides, so stand in the middle instead
                let brick = (0.25 + 0.80 * label(r, ["brick"])) * (1 - 0.6 * alley)
                kind = max(kind, brick)
                kind = max(kind, 0.15 + 0.50 * label(r, ["shutter", "wall"]))
                kind += 0.08 * night
            case .lookAway:
                kind = 0.30 + 0.55 * unit((darkest - 0.6) / 0.35) * (0.3 + 0.7 * sideGap)
                if r.wide {
                    kind = 0.45 + 0.70 * label(r, ["restaurant", "cafe", "bakery", "food", "bicycle", "plant", "flower"])
                }
            case .fullBody:
                kind = 0.22 + 0.22 * depth
                kind += 0.15 * label(r, ["street", "road", "alley", "gate", "path", "corridor", "hallway", "plant", "tree"])
            case .tiltedFull:
                kind = 0.18 + 0.26 * depth + (roll >= 10 ? 0.10 : 0)
                kind += 0.20 * label(r, ["arch", "archway", "bridge", "tunnel"])
            case .doorway:
                kind = 0.10
                if let o = scan.opening, o.maxY > 0.70 {
                    kind = 0.30 + 0.68 * scan.openingForce
                    // Glaring sky or a lamp fills the top: a window, not a doorway
                    let top = CGRect(x: o.minX, y: o.minY, width: o.width, height: o.height * 0.35)
                    if scan.mean(top) > 205 { kind *= 0.6 }
                }
            case .fromAbove:
                kind = steep ? 1.0 : 0.05
            case .closeUp:
                let soft = scan.median > 55 && scan.median < 160 ? 1.0 : 0.0
                let plain = 1 - unit(scan.midDetail / 0.12)
                let left = scan.mean(CGRect(x: 0, y: 0, width: 0.35, height: 1))
                let right = scan.mean(CGRect(x: 0.65, y: 0, width: 0.35, height: 1))
                let side = unit(abs(left - right) / (left + right + 20) * 2.5)
                kind = 0.28 + 0.22 * soft * plain + 0.18 * side * soft
                kind += 1.0 * label(r, ["window", "cafe", "restaurant", "interior", "indoor", "room"])
            case .seated:
                kind = 0.15 + 0.15 * scan.stripes
                kind += 0.50 * label(r, ["stair", "stairs", "staircase", "step", "couch", "sofa", "bench", "bleacher"])
                if group == 2 {
                    kind = max(kind, 0.65) + 0.15 * scan.stripes
                    kind += 0.30 * label(r, ["stair", "stairs", "staircase", "step", "bleacher"])
                }
                if group >= 3 { kind = 0.98 }
            case .sitAlone:
                kind = 0.32 + 0.78 * label(r, ["stair", "stairs", "staircase", "step", "couch", "sofa", "bench", "chair", "bed"])
            case .pair:
                kind = group == 2 ? 0.92 : 0.15
            case .railing:
                kind = (r.wide ? 0.45 : 0.25) + 0.15 * day
                kind += 0.80 * label(r, ["railing", "handrail", "guardrail", "bridge", "pier"])
            case .hood:
                kind = 0.42 + 0.08 * night
                kind += 0.20 * label(r, ["door", "wall"])
                kind += 0.50 * label(r, ["hood", "hoodie", "jacket", "coat", "sweatshirt"])
            case .crouch:
                kind = 0.15 + 0.20 * day
                kind += 0.90 * label(r, ["flower", "petal", "blossom", "sidewalk", "pavement", "garden"])
            case .sitStep:
                kind = 0.25 + 0.15 * night
                kind += 0.60 * label(r, ["door", "doorstep", "porch", "patio"])
                kind += 0.30 * label(r, ["stair", "stairs", "step"])
            default:
                kind = 0
            }
            if group >= 2 && recipe.kind != .pair && recipe.kind != .seated { kind *= 0.5 }
            if steep && recipe.kind != .fromAbove && recipe.kind != .sitStep { kind *= 0.6 }
            // Upright the empty side is the dark one. Sideways the person looks out at the lights
            let emptyRight = r.wide ? lit < 0 : rightDark > leftDark
            out.append(place(recipe, unit(kind), scan, emptyRight: emptyRight))
        }
        return out
    }

    /// The half body shot made for this kind of place, if the camera knows it.
    private func halfBody(_ r: Reading, _ usual: Recipe) -> Recipe {
        var best = usual
        var sure = 0.25
        for spot in r.wide ? Recipe.spotsWide : Recipe.spots {
            let value = label(r, spot.words)
            if value > sure {
                sure = value
                best = spot.recipe
            }
        }
        return best
    }

    /// Slides the head box around its usual place and keeps the best background.
    private func place(_ recipe: Recipe, _ kind: Double, _ scan: Scan, emptyRight: Bool) -> Choice {
        let usual = recipe.head ?? CGRect(x: 0.4, y: 0.1, width: 0.2, height: 0.2)
        let feet = recipe.feet ?? CGPoint(x: 0.5, y: 1)

        if recipe.kind == .doorway, let door = scan.opening, door.maxY > 0.70 {
            let tall = Double(door.height) * 0.85
            let grow = min(1.6, max(0.9, tall / 0.61))
            let w = usual.width * CGFloat(grow)
            let h = usual.height * CGFloat(grow)
            let low = min(0.98, door.maxY - 0.01)
            let y = max(door.minY + 0.02, low - CGFloat(tall))
            let box = keepIn(CGRect(x: door.midX - w / 2, y: y, width: w, height: h))
            return make(recipe, box, CGPoint(x: door.midX - 0.02, y: low), kind, 0.9, false)
        }

        var best = usual
        var bestFeet = feet
        var bestValue = -10.0
        var bestSpot = 0.0
        var bestFlip = false
        for flip in [false, true] {
            var base = flip ? mirror(usual) : usual
            var foot = flip ? CGPoint(x: 1 - feet.x, y: feet.y) : feet
            var reach = 3
            var favour = flip ? 0.0 : 0.02
            if recipe.kind == .wallLean, let edge = scan.wallEdge {
                // Stand on the dark side with the head by the wall
                if scan.wallRight == flip { continue }
                let x = scan.wallRight ? CGFloat(edge) - 0.05 - base.width : CGFloat(edge) + 0.05
                foot.x += x - base.minX
                base.origin.x = x
                reach = 1
            }
            if recipe.kind == .lookAway {
                // Leave the dark side empty
                let onLeft = base.midX < 0.5
                if onLeft == emptyRight { favour += 0.15 }
            }
            for ix in -reach...reach {
                for iy in -2...2 {
                    let dx = CGFloat(ix) * 0.05
                    let dy = CGFloat(iy) * 0.03
                    let box = keepIn(base.offsetBy(dx: dx, dy: dy))
                    let spot = scan.spot(box)
                    var value = spot + favour
                    value -= 0.8 * Double(abs(dx))
                    value -= 0.8 * Double(abs(dy))
                    if abs(box.midX - 0.5) < 0.04 && abs(box.midY - 0.5) < 0.06 { value -= 0.1 }
                    if value > bestValue {
                        bestValue = value
                        bestSpot = spot
                        best = box
                        bestFeet = CGPoint(x: min(0.95, max(0.05, foot.x + box.minX - base.minX)), y: foot.y)
                        bestFlip = flip
                    }
                }
            }
        }
        return make(recipe, best, bestFeet, kind, bestSpot, bestFlip)
    }

    private func make(_ r: Recipe, _ head: CGRect, _ feet: CGPoint, _ kind: Double, _ spot: Double, _ flip: Bool) -> Choice {
        let turned = Recipe(kind: r.kind, title: r.title, pose: r.pose, head: r.head, feet: r.feet,
                            lean: Recipe.angle(head: head, feet: feet, wide: r.wide),
                            tilt: r.tilt, look: r.look, wide: r.wide)
        let plan = Plan(recipe: turned, head: head, feet: feet, target: nil)
        return Choice(plan: plan, fit: 0.65 * kind + 0.35 * spot, spot: spot, flipped: flip)
    }

    private func keepIn(_ b: CGRect) -> CGRect {
        let x = min(0.97 - b.width, max(0.03, b.minX))
        let y = min(0.97 - b.height, max(0.03, b.minY))
        return CGRect(x: x, y: y, width: b.width, height: b.height)
    }

    // MARK: Shots of scenes

    private func sceneChoices(_ r: Reading, _ scan: Scan) -> [Choice] {
        let upper = scan.mean(CGRect(x: 0, y: 0, width: 1, height: 0.25))
        let rest = scan.mean(CGRect(x: 0, y: 0.35, width: 1, height: 0.65))
        let lower = scan.mean(CGRect(x: 0, y: 0.6, width: 1, height: 0.4))
        let topLit = unit((upper / (rest + 10) - 1.2) / 1.2)
        let topEven = 1 - unit(scan.spread(CGRect(x: 0, y: 0, width: 1, height: 0.25)) / (0.5 * (upper + 20)))
        let clearFloor = 1 - unit(scan.floorDetail / 0.12)

        var out: [Choice] = []
        for recipe in Recipe.list(wide: r.wide) where recipe.head == nil {
            var fit = 0.0
            switch recipe.kind {
            case .shelves:
                fit = 0.10 + 0.55 * label(r, ["shelf", "shelves", "bookshelf", "bookcase", "book", "magazine", "library", "bookstore", "newsstand"])
                fit += 0.45 * scan.coverage * (0.5 + 0.5 * scan.stripes)
            case .shopWindow:
                fit = 0.10 + 0.60 * label(r, ["shop", "store", "storefront", "window", "plant", "florist", "flower", "market", "restaurant", "cafe"])
                if let o = scan.opening, o.maxY > 0.70 {
                    fit += o.width >= 0.38 ? 0.30 + 0.25 * scan.openingForce : 0.10
                } else if let b = scan.blob, b.width > 0.35, b.width < 0.92, b.height > 0.5 {
                    // Open at the top or bottom, but dark on both sides
                    let left = scan.mean(CGRect(x: 0, y: 0, width: 0.1, height: 1))
                    let right = scan.mean(CGRect(x: 0.9, y: 0, width: 0.1, height: 1))
                    let inside = scan.mean(b) + 10
                    fit += 0.30 * unit((0.95 - max(left, right) / inside) / 0.3)
                }
            case .trainWindow:
                fit = 0.10 + 0.55 * label(r, ["train", "subway", "metro", "tram", "door", "railroad"])
                if let o = scan.opening { fit += o.width < 0.38 ? 0.30 + 0.25 * scan.openingForce : 0.10 }
            case .sign:
                fit = 0.10 + 0.50 * label(r, ["sign", "signage", "neon", "billboard", "logo"])
                if let b = scan.blob, b.midY < 0.5, b.width < 0.75, b.height < 0.5 {
                    let gap = scan.mean(b) / (lower + 10)
                    fit += 0.38 * unit((gap - 1.2) / 1.5)
                }
            case .treat:
                fit = 0.10 + 0.70 * label(r, Director.foods)
                if let s = largest(r.salient), s.midY > 0.6, s.width > 0.3 { fit += 0.15 }
            case .station:
                fit = 0.12 + 0.75 * label(r, ["station", "platform", "airport", "terminal", "escalator", "underground", "subway"])
                fit += 0.20 * topLit * clearFloor
            case .view:
                fit = 0.10 + 0.85 * label(r, Director.views)
                fit += 0.15 * label(r, ["tree", "foliage", "water", "nature", "bridge"])
            case .mirror:
                fit = 0.15 + 0.95 * label(r, ["mirror"])
            case .corridor:
                fit = 0.12 + 0.88 * label(r, ["corridor", "hallway", "tunnel", "passage", "aisle"])
            default:
                fit = 0.42 + 0.40 * label(r, ["street", "road", "city", "cityscape", "building", "skyline", "sky", "sunset", "car", "alley", "streetlight"])
                fit += 0.15 * topLit * topEven
            }
            out.append(aimed(recipe, fit, r, scan))
        }
        return out
    }

    private func largest(_ boxes: [CGRect]) -> CGRect? {
        return boxes.max(by: { $0.width * $0.height < $1.width * $1.height })
    }

    /// What the scene is about, if it can be seen.
    private func subject(_ kind: ShotKind, _ r: Reading, _ scan: Scan) -> CGRect? {
        let salient = largest(r.salient)
        switch kind {
        case .shopWindow, .trainWindow:
            if let o = scan.opening { return o }
            if let b = scan.blob, b.width > 0.15, b.height > 0.2 { return b }
            return salient
        case .street:
            // Something small to aim at: a light, then what stands out, then the brightest spot
            let small: (CGRect) -> Bool = { $0.width < 0.6 && $0.height < 0.6 }
            if let b = scan.blob, small(b) { return b }
            if let s = salient, small(s) { return s }
            return scan.spark(near: thing.map { middle($0) })
        case .view:
            if let s = scan.spark(near: thing.map { middle($0) }, least: 8) { return s }
            if let s = salient, s.width < 0.6, s.height < 0.6 { return s }
            return nil
        case .sign:
            if let b = scan.blob, b.width < 0.9 { return b }
            return salient
        case .treat:
            if let s = salient { return s }
            if let b = scan.blob, b.midY > 0.4 { return b }
            return nil
        default:
            return nil
        }
    }

    private func aimed(_ recipe: Recipe, _ fit: Double, _ r: Reading, _ scan: Scan) -> Choice {
        var box = Recipe.box(recipe.kind, wide: recipe.wide)
        var flip = false
        if let s = subject(recipe.kind, r, scan) {
            if recipe.kind == .view {
                // The bright spot goes a third of the way in
                let x: CGFloat = s.midX < 0.5 ? min(0.38, max(0.28, s.midX)) : min(0.72, max(0.62, s.midX))
                let y: CGFloat = min(0.64, max(0.36, s.midY))
                box = CGRect(x: x - 0.11, y: y - 0.11, width: 0.22, height: 0.22)
            } else if recipe.kind == .street {
                if s.width < 0.6 && s.height < 0.6 {
                    // Put the light a third of the way in
                    let w = max(0.12, s.width)
                    let h = max(0.10, s.height)
                    let x: CGFloat = s.midX < 0.5 ? 0.35 : 0.65
                    let y: CGFloat = s.midY < 0.5 ? 0.36 : 0.62
                    box = keepIn(CGRect(x: x - w / 2, y: y - h / 2, width: w, height: h))
                }
            } else if far(middle(mirror(box)), middle(s)) + 0.02 < far(middle(box), middle(s)) {
                box = mirror(box)
                flip = true
            }
        }
        let plan = Plan(recipe: recipe, head: nil, feet: nil, target: box)
        return Choice(plan: plan, fit: unit(fit), spot: 0, flipped: flip)
    }

    // MARK: Guiding

    private func angleChecks(_ r: Reading, _ recipe: Recipe) -> (checks: [Check], value: Double) {
        var checks: [Check] = []
        var value = 1.0
        if r.solo { return (checks, value) }  // The phone stands still
        if recipe.kind == .fromAbove, let p = r.pitch {
            checks.append(Check(id: "pitch", tight: p >= 30 && p <= 65, loose: p >= 25 && p <= 70,
                                text: p < 45 ? "Hold phone up, point down" : "Point phone down less", move: .stay))
            value = 1 - unit(max(30 - p, p - 65) / 30)
        }
        // Roll means little when the phone points at the floor
        if let roll = r.roll, abs(r.pitch ?? 0) < 60 {
            let a = abs(roll)
            let lowEnd = recipe.tilt.lowerBound
            let highEnd = recipe.tilt.upperBound
            let off = max(0, max(lowEnd - a, a - highEnd))
            checks.append(Check(id: "roll", tight: off <= 0.5, loose: off <= 3,
                                text: a < lowEnd ? "Lean phone to one side" : "Hold phone straighter", move: .stay))
            value = min(value, 1 - unit(off / 20))
        }
        return (checks, value)
    }

    private func turn(_ now: CGPoint, _ aim: CGPoint, front: Bool) -> (text: String, move: Move) {
        if front { return (text: "Put your head in the box", move: Move.stay) }
        if now.x < aim.x { return (text: "Move phone left", move: Move.left) }
        return (text: "Move phone right", move: Move.right)
    }

    /// For someone who poses alone: their own left or right. A back camera faces them, a front one shows a mirror.
    private func stepAside(_ now: CGPoint, _ aim: CGPoint, front: Bool) -> (text: String, move: Move) {
        let rightInPicture = now.x < aim.x
        if rightInPicture == front { return (text: "Step to your right", move: Move.right) }
        return (text: "Step to your left", move: Move.left)
    }

    private func turnUp(_ now: CGPoint, _ aim: CGPoint, front: Bool) -> (text: String, move: Move) {
        if front { return (text: "Put your head in the box", move: Move.stay) }
        if now.y < aim.y { return (text: "Move phone up", move: Move.up) }
        return (text: "Move phone down", move: Move.down)
    }

    /// Share of bright cells right beside and above the head, in the untouched frame.
    private func glare(_ h: CGRect, _ r: Reading, cut: Double) -> Double {
        if r.luma.count != Scan.cols * Scan.rows { return 0 }
        let ring = CGRect(x: h.minX - h.width * 0.35, y: h.minY - h.height * 0.35,
                          width: h.width * 1.7, height: h.height * 1.15)
        let b = Scan.cells(ring)
        var used = 0.0
        var lit = 0.0
        for row in b.r0..<b.r1 {
            for col in b.c0..<b.c1 {
                let p = CGPoint(x: (Double(col) + 0.5) / Double(Scan.cols), y: (Double(row) + 0.5) / Double(Scan.rows))
                if h.contains(p) || heads.contains(where: { $0.contains(p) }) { continue }
                used += 1
                if r.luma[row * Scan.cols + col] > cut { lit += 1 }
            }
        }
        return used > 0 ? lit / used : 0
    }

    private func guidePerson(_ r: Reading, _ scan: Scan, _ choice: Choice) -> Advice {
        let plan = choice.plan
        let goal = plan.head ?? CGRect(x: 0.4, y: 0.1, width: 0.2, height: 0.2)
        let angle = angleChecks(r, plan.recipe)
        let background = unit(0.25 + 0.75 * choice.spot)

        guard let h = head else {
            let parts = [Part(name: "Position", value: 0), Part(name: "Size", value: 0),
                         Part(name: "Background", value: background), Part(name: "Angle", value: angle.value)]
            let step = Check(id: "person", tight: false, loose: false,
                             text: r.solo ? "Stand in front of the phone" : (r.front ? "Put your head in the box" : "Put their head in the box"), move: .stay)
            return finish([step], parts, [35, 20, 25, 20], plan, nil, r.time)
        }

        var now = middle(h)
        var aim = middle(goal)
        var size = (Double(h.width / goal.width) + Double(h.height / goal.height)) / 2
        if heads.count >= 2 {
            // Frame the group: its middle for the place, one average head for the size
            var all = heads[0]
            var sum = 0.0
            for one in heads {
                all = all.union(one)
                sum += (Double(one.width / goal.width) + Double(one.height / goal.height)) / 2
            }
            now = middle(all)
            size = sum / Double(heads.count)
            if plan.recipe.kind == .pair {
                // The outline puts the other head on the side with more room
                let shift: CGFloat = plan.recipe.wide ? 0.07 : 0.11
                aim.x += goal.midX < 0.5 ? shift : -shift
                aim.y += plan.recipe.wide ? 0.12 : 0.10
            } else if plan.recipe.kind == .seated {
                aim.x = min(0.58, max(0.42, aim.x))
            }
        }

        var checks: [Check] = []
        // The top of the head must stay in the frame
        let crop = plan.recipe.kind == .closeUp ? 0.10 : 0.0
        let topEdge = Double(heads.map { $0.minY }.min() ?? h.minY)
        let tooBig = size > 1.28
        var cutText = tooBig ? "You step back" : (r.front ? "Put your head in the box" : "Move phone up")
        if r.solo && !tooBig { cutText = "Bend your knees a little" }
        checks.append(Check(id: "cut", tight: topEdge >= 0.015 - crop, loose: topEdge >= -crop,
                            text: cutText, move: tooBig || r.front || r.solo ? .stay : .up))
        let nearer = r.solo ? "Come closer to the phone" : "You step closer"
        checks.append(Check(id: "size", tight: size >= 0.78 && size <= 1.28, loose: size >= 0.68 && size <= 1.45,
                            text: size < 1 ? nearer : "You step back", move: .stay))
        let dx = Double(abs(now.x - aim.x))
        let dy = Double(abs(now.y - aim.y))
        let extra = plan.recipe.kind == .closeUp || heads.count >= 2 ? 0.03 : 0.0
        // One direction at a time, so the arrow does not jump between turn and tilt
        let across = r.solo ? stepAside(now, aim, front: r.front) : turn(now, aim, front: r.front)
        var along = turnUp(now, aim, front: r.front)
        if r.solo { along = (text: now.y < aim.y ? "Bend your knees a little" : "Stand up taller", move: Move.stay) }
        let slack = r.solo ? 0.14 : 0.0
        checks.append(Check(id: "across", tight: dx <= 0.05 + extra, loose: dx <= 0.10 + extra, text: across.text, move: across.move))
        checks.append(Check(id: "along", tight: dy <= 0.06 + extra + slack, loose: dy <= 0.11 + extra + slack, text: along.text, move: along.move))
        // A lit doorway is fine behind the head, a bare lamp is not
        let behind = glare(h, r, cut: plan.recipe.kind == .doorway ? 235 : scan.cut)
        // Lit windows above the steps belong to the group shot,
        // and signs behind belong to the half body one, where the flash lights the face
        var glow = 0.0
        if plan.recipe.kind == .seated { glow = 0.30 }
        if plan.recipe.kind == .halfBody { glow = 0.35 }
        if plan.recipe.kind == .lookAway || plan.recipe.kind == .sitAlone { glow = 0.18 }
        if plan.recipe.kind == .closeUp { glow = 0.45 }  // Lit from behind on purpose
        checks.append(Check(id: "light", tight: behind <= 0.12 + glow, loose: behind <= 0.22 + glow,
                            text: r.solo ? "Step away from the light" : "Move head away from light", move: .stay))
        checks += angle.checks
        if !r.solo {
            checks.append(Check(id: "shake", tight: r.shake <= 0.45, loose: r.shake <= 0.7, text: "Hold phone still", move: .stay))
        }

        let spotValue = 1 - unit(max(0, far(now, aim) - 0.03) / 0.40)
        let ratio = max(0.05, size)
        let sizeValue = 1 - unit((max(ratio, 1 / ratio) - 1.1) / 1.4)
        let parts = [Part(name: "Position", value: spotValue), Part(name: "Size", value: sizeValue),
                     Part(name: "Background", value: unit(background - 1.5 * behind)), Part(name: "Angle", value: angle.value)]
        let advice = finish(checks, parts, [35, 20, 25, 20], plan, now, r.time)
        if failing == "light" {
            if lightSince == nil { lightSince = r.time }
            if let since = lightSince, r.time - since >= 2 {
                lightSince = nil
                moveSpot(r, scan, choice)
            }
        } else {
            lightSince = nil
        }
        return advice
    }

    /// The light will not go away, so find a darker place for the head in the same shot.
    private func moveSpot(_ r: Reading, _ scan: Scan, _ old: Choice) {
        let kind = old.plan.recipe.kind
        guard let new = peopleChoices(r, scan).first(where: { $0.plan.recipe.kind == kind }) else { return }
        guard let a = old.plan.head, let b = new.plan.head else { return }
        if far(middle(a), middle(b)) > 0.04 && new.spot > scan.spot(a) + 0.02 {
            lock(new, scan, byHand: manual)
        } else if groupSize < 2 {
            wantsAnother = true
            wantsPose = true
        }
    }

    private func guideScene(_ r: Reading, _ scan: Scan, _ choice: Choice) -> Advice {
        let plan = choice.plan
        let kind = plan.recipe.kind
        let goal = plan.target ?? Recipe.box(kind, wide: plan.recipe.wide)
        let angle = angleChecks(r, plan.recipe)

        if let s = subject(kind, r, scan) {
            thing = blend(thing, s)
            thingLast = r.time
        } else if r.time - thingLast > 0.8 {
            thing = nil
        }

        var checks: [Check] = []
        let gap = scan.high - scan.low
        var light = unit(gap / 110)
        // A view may be nearly black
        let view = kind == .view
        let tooDark = scan.high < (view ? 25 : 60)
        let flat = gap < (view ? 10 : 25)
        if view { light = max(light, tooDark ? 0 : 0.8) }
        checks.append(Check(id: "dark", tight: !tooDark, loose: scan.high >= (view ? 20 : 50), text: "Too dark. Find a light", move: .stay))
        checks.append(Check(id: "flat", tight: !flat, loose: gap >= (view ? 7 : 18), text: "Point phone at a light", move: .stay))
        let burnt = scan.low > 200
        checks.append(Check(id: "burnt", tight: !burnt, loose: !burnt, text: "Too bright. Find a dark spot", move: .stay))
        if tooDark || burnt { light = min(light, 0.2) }

        var subjectValue = 0.8
        var now: CGPoint?
        // Sideways the shop fills the frame, unless one clear window can be aimed at
        let fills = kind == .shopWindow && r.wide && scan.opening == nil
        if kind == .shelves || fills {
            checks.append(Check(id: "fill", tight: scan.coverage >= 0.55, loose: scan.coverage >= 0.45, text: "You step closer", move: .stay))
            subjectValue = unit(scan.coverage / 0.7)
        } else if kind == .shopWindow || kind == .trainWindow || kind == .sign || kind == .treat {
            if let t = thing {
                let size = Double(max(t.width / goal.width, t.height / goal.height))
                checks.append(Check(id: "size", tight: size >= 0.7 && size <= 1.45, loose: size >= 0.6 && size <= 1.6,
                                    text: size < 1 ? "You step closer" : "You step back", move: .stay))
                now = middle(t)
                let ratio = max(0.05, size)
                let sizeOff = unit((max(ratio, 1 / ratio) - 1.2) / 2)
                subjectValue = (1 - unit(max(0, far(middle(t), middle(goal)) - 0.04) / 0.45)) * (1 - 0.5 * sizeOff)
            } else {
                var words = "Put the window in the box"
                if kind == .sign { words = "Put the sign in the box" }
                if kind == .treat { words = "Put the food in the box" }
                checks.append(Check(id: "find", tight: false, loose: false, text: words, move: .stay))
                subjectValue = 0.2
            }
        } else if kind == .street && (scan.blob == nil || (scan.blob?.width ?? 0) >= 0.6) && label(r, ["street", "road", "city", "cityscape", "building", "skyline", "sky", "sunset", "car", "alley", "streetlight", "crosswalk"]) < 0.15 {
            checks.append(Check(id: "view", tight: false, loose: false, text: "Point phone at a street", move: .stay))
            subjectValue = 0.4
        } else if kind == .street, let t = thing, t.width < 0.6, t.height < 0.6, goal.width < 0.7 {
            now = middle(t)
            subjectValue = 1 - unit(max(0, far(middle(t), middle(goal)) - 0.06) / 0.5)
        }
        if view, let t = thing {
            now = middle(t)
            subjectValue = 1 - unit(max(0, far(middle(t), middle(goal)) - 0.06) / 0.5)
        }
        if let n = now {
            let aim = middle(goal)
            let dx = Double(abs(n.x - aim.x))
            let dy = Double(abs(n.y - aim.y))
            let room = kind == .street || view ? 0.12 : 0.09
            let seen = r.front ? CGPoint(x: 2 * aim.x - n.x, y: n.y) : n
            let across = turn(seen, aim, front: false)
            let along = turnUp(n, aim, front: false)
            let sides = across.move == .left ? "left" : "right"
            let ends = along.move == .up ? "up" : "down"
            var words = "Move phone " + (dx >= dy ? sides : ends)
            if min(dx, dy) > 0.06 { words = "Move phone " + sides + " and " + ends }
            checks.append(Check(id: "aim", tight: dx <= room && dy <= room, loose: dx <= room + 0.05 && dy <= room + 0.05,
                                text: words, move: dx >= dy ? across.move : along.move))
        }
        checks += angle.checks
        checks.append(Check(id: "shake", tight: r.shake <= 0.45, loose: r.shake <= 0.7, text: "Hold phone still", move: .stay))

        let parts = [Part(name: "Subject", value: subjectValue), Part(name: "Light", value: light),
                     Part(name: "Angle", value: angle.value), Part(name: "Steady", value: 1 - unit(r.shake))]
        var advice = finish(checks, parts, [40, 25, 20, 15], plan, now, r.time)
        if let n = now, !tooDark, !flat, !burnt {
            let g = middle(goal)
            advice.aim = CGPoint(x: 0.5 + n.x - g.x, y: 0.5 + n.y - g.y)
            advice.thing = thingName(kind, n, r)
        }
        return advice
    }

    /// Names the subject. The camera's own name counts only when it belongs to the same spot.
    private func thingName(_ kind: ShotKind, _ n: CGPoint, _ r: Reading) -> String {
        if let s = largest(r.salient), s.contains(n), let name = r.salientName { return name }
        switch kind {
        case .shopWindow, .trainWindow: return "window"
        case .sign: return "sign"
        case .treat: return "food"
        case .view: return "bright spot"
        default: return "light"
        }
    }

    /// Finds the first step not met, then shows the pose line, then turns ready.
    private func finish(_ checks: [Check], _ parts: [Part], _ weights: [Double], _ plan: Plan,
                        _ subject: CGPoint?, _ time: Double) -> Advice {
        var fail: Check?
        for c in checks {
            let ok = met.contains(c.id) ? c.loose : c.tight
            if ok {
                met.insert(c.id)
            } else {
                met.remove(c.id)
                if fail == nil { fail = c }
            }
        }

        failing = fail?.id ?? ""
        var text = plan.recipe.pose
        var move = Move.stay
        if let f = fail {
            text = f.text
            move = f.move
            if ready {
                // One bad frame does not end a good shot
                if badSince == nil { badSince = time }
                if let b = badSince, time - b >= 0.5 { ready = false }
                if f.id == "person" { ready = false }
            }
            if !ready {
                badSince = nil
                poseStart = nil
            }
        } else {
            badSince = nil
            if !ready {
                if poseStart == nil { poseStart = time }
                let wait = posed ? 0.3 : 1.5
                if let p = poseStart, time - p >= wait {
                    posed = true
                    ready = true
                    poseStart = nil
                }
            }
        }

        var total = 0.0
        for i in 0..<min(parts.count, weights.count) { total += parts[i].value * weights[i] }
        let whole = Int(unit(total / 100) * 100 + 0.5)
        if ready {
            return Advice(score: max(85, whole), title: "Looks good", text: "Take the photo", ready: true, move: .stay,
                          plan: plan, parts: parts, subject: subject)
        }
        return Advice(score: min(84, whole), title: plan.recipe.title, text: text, ready: false, move: move,
                      plan: plan, parts: parts, subject: subject)
    }
}
