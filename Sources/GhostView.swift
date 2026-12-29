import UIKit

/// Draws where the person or subject should go, as a thin outline over the camera.
final class GhostView: UIView {
    private let canvas = CALayer()       // Holds the outline, faded out behind the popup
    private let fade = CAGradientLayer()
    private let back = CAShapeLayer()    // Second person of a pair
    private let backMask = CAShapeLayer()
    private let front = CAShapeLayer()
    private let dot = CAShapeLayer()
    private let label = UILabel()
    private let line = CAShapeLayer()    // Dots from here to there
    private let aimBox = CAShapeLayer()  // Bring the middle of the frame here
    private let pill = PillLabel()
    private var aimSize = CGSize.zero
    private var advice: Advice?
    private var drawn: Drawn?

    /// What is on screen now, so nothing is rebuilt without need.
    private struct Drawn: Equatable {
        let kind: ShotKind
        let head: CGRect?
        let feet: CGPoint?
        let target: CGRect?
        let size: CGSize
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        isAccessibilityElement = false
        clipsToBounds = true
        let scale = UIScreen.main.scale
        fade.colors = [UIColor.black.cgColor, UIColor.black.cgColor, UIColor.clear.cgColor]
        canvas.mask = fade
        layer.addSublayer(canvas)
        for l in [back, front] {
            l.lineWidth = 2
            l.lineJoin = .round
            l.lineCap = .round
            l.fillColor = UIColor.clear.cgColor
            l.strokeColor = UIColor.white.withAlphaComponent(0.85).cgColor
            canvas.addSublayer(l)
        }
        backMask.fillRule = .evenOdd
        dot.path = UIBezierPath(ovalIn: CGRect(x: -5, y: -5, width: 10, height: 10)).cgPath
        dot.fillColor = UIColor.white.cgColor
        dot.isHidden = true
        layer.addSublayer(dot)
        line.fillColor = UIColor.clear.cgColor
        line.strokeColor = Theme.accent.cgColor
        line.lineWidth = 3
        line.lineCap = .round
        line.lineDashPattern = [1, 8]
        line.isHidden = true
        layer.addSublayer(line)
        aimBox.fillColor = UIColor.clear.cgColor
        aimBox.lineWidth = 3
        aimBox.isHidden = true
        layer.addSublayer(aimBox)
        for l in [back, front, dot, line, aimBox] {
            l.shadowColor = UIColor.black.cgColor
            l.shadowOpacity = 0.45
            l.shadowRadius = 3
            l.shadowOffset = .zero
        }
        for l in [canvas, fade, back, backMask, front, dot, line, aimBox] as [CALayer] { l.contentsScale = scale }
        label.text = "Head here"
        label.font = .systemFont(ofSize: 13, weight: .semibold)
        label.textColor = .white
        label.layer.shadowColor = UIColor.black.cgColor
        label.layer.shadowOpacity = 0.6
        label.layer.shadowRadius = 3
        label.layer.shadowOffset = .zero
        label.isHidden = true
        label.sizeToFit()
        addSubview(label)
        pill.isHidden = true
        addSubview(pill)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func layoutSubviews() {
        super.layoutSubviews()
        quietly {
            for l in [canvas, back, front, backMask] as [CALayer] { l.frame = bounds }
            fade.frame = bounds
            let h = max(bounds.height, 1)
            fade.locations = [0, NSNumber(value: Double(max(0, h - 120) / h)), NSNumber(value: Double(max(0, h - 72) / h))]
        }
        if let a = advice { show(a, animated: false) }
    }

    func update(_ a: Advice) {
        advice = a
        show(a, animated: true)
    }

    // MARK: Drawing

    private func quietly(_ work: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        work()
        CATransaction.commit()
    }

    private func show(_ a: Advice, animated: Bool) {
        guard bounds.width > 0, bounds.height > 0 else { return }
        let motion = animated && !UIAccessibility.isReduceMotionEnabled
        quietly {
            draw(a.plan, motion: motion)
            style(ready: a.ready, person: a.plan?.head != nil)
            canvas.opacity = a.aim == nil ? 1 : 0  // The aim box says enough
            moveDot(a, motion: motion)
            moveAim(a, motion: motion)
        }
        placeLabel(a)
        placePill(a)
    }

    private func draw(_ plan: Plan?, motion: Bool) {
        let next = plan.map { Drawn(kind: $0.recipe.kind, head: $0.head, feet: $0.feet, target: $0.target, size: bounds.size) }
        guard next != drawn else { return }
        let old = drawn
        drawn = next
        let art = plan.map { GhostArt.make($0, in: bounds.size) }
        let first = art?.front
        let second = art?.back
        var cut: CGPath?
        if let hull = art?.hull, second != nil {
            let p = CGMutablePath()
            p.addRect(bounds.insetBy(dx: -40, dy: -40))
            p.addPath(hull)
            cut = p
        }
        if motion {
            if let old = old, let next = next, old.kind == next.kind {
                // The same figure has the same points, so its outline can slide.
                slide(front, to: first)
                slide(back, to: second)
                slide(backMask, to: cut)
            } else {
                let t = CATransition()
                t.type = .fade
                t.duration = 0.25
                canvas.add(t, forKey: "swap")
                for l in [front, back, backMask] { l.removeAnimation(forKey: "path") }
            }
        } else {
            canvas.removeAnimation(forKey: "swap")
            for l in [front, back, backMask] { l.removeAnimation(forKey: "path") }
        }
        front.path = first
        back.path = second
        backMask.path = cut
        back.mask = cut == nil ? nil : backMask
    }

    private func slide(_ l: CAShapeLayer, to path: CGPath?) {
        guard let path = path, let from = l.presentation()?.path ?? l.path else { return }
        let m = CABasicAnimation(keyPath: "path")
        m.fromValue = from
        m.toValue = path
        m.duration = 0.25
        m.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        l.add(m, forKey: "path")
    }

    private func style(ready: Bool, person: Bool) {
        let edge = ready ? Theme.good : UIColor.white.withAlphaComponent(0.85)
        let fill = person ? UIColor.white.withAlphaComponent(0.05) : UIColor.clear
        for l in [front, back] {
            l.strokeColor = edge.cgColor
            l.fillColor = fill.cgColor
            l.lineWidth = ready ? 3 : 2
        }
    }

    private func moveDot(_ a: Advice, motion: Bool) {
        guard a.aim == nil, let s = a.subject, !a.ready, a.move != .stay else {
            dot.isHidden = true
            dot.removeAnimation(forKey: "position")
            return
        }
        let to = CGPoint(x: s.x * bounds.width, y: s.y * bounds.height)
        if motion, !dot.isHidden, dot.position != to {
            let m = CABasicAnimation(keyPath: "position")
            m.fromValue = NSValue(cgPoint: dot.presentation()?.position ?? dot.position)
            m.toValue = NSValue(cgPoint: to)
            m.duration = 0.2
            dot.add(m, forKey: "position")
        }
        dot.isHidden = false
        dot.position = to
    }

    /// The aim box, kept inside the picture and clear of the popup.
    private func aimFrame(_ p: CGPoint) -> CGRect {
        let w = bounds.width * 0.27
        let h = w * 4 / 3
        let x = min(max(p.x * bounds.width - w / 2, 10), bounds.width - w - 10)
        let y = min(max(p.y * bounds.height - h / 2, 10), bounds.height - h - 124)
        return CGRect(x: x, y: y, width: w, height: h)
    }

    /// Dots lead from the middle of the frame to the aim box, or from a head to its place.
    private func moveAim(_ a: Advice, motion: Bool) {
        var from: CGPoint?
        var to: CGPoint?
        if let p = a.aim {
            let f = aimFrame(a.ready ? CGPoint(x: 0.5, y: 0.5) : p)
            let goal = CGPoint(x: f.midX, y: f.midY)
            if aimSize != f.size {
                aimSize = f.size
                aimBox.path = UIBezierPath(roundedRect: CGRect(x: -f.width / 2, y: -f.height / 2, width: f.width, height: f.height),
                                           cornerRadius: 14).cgPath
            }
            aimBox.strokeColor = (a.ready ? Theme.good : Theme.accent).cgColor
            if motion, !aimBox.isHidden, aimBox.position != goal {
                let m = CABasicAnimation(keyPath: "position")
                m.fromValue = NSValue(cgPoint: aimBox.presentation()?.position ?? aimBox.position)
                m.toValue = NSValue(cgPoint: goal)
                m.duration = 0.2
                aimBox.add(m, forKey: "position")
            }
            aimBox.position = goal
            aimBox.isHidden = false
            from = CGPoint(x: bounds.midX, y: bounds.midY)
            to = goal
        } else {
            aimBox.isHidden = true
            aimBox.removeAnimation(forKey: "position")
            if let s = a.subject, let h = a.plan?.head, a.move != .stay {
                from = CGPoint(x: s.x * bounds.width, y: s.y * bounds.height)
                to = CGPoint(x: h.midX * bounds.width, y: h.midY * bounds.height)
            }
        }
        guard !a.ready, let p = from, let q = to, hypot(q.x - p.x, q.y - p.y) > 24 else {
            line.isHidden = true
            line.removeAnimation(forKey: "path")
            return
        }
        let path = CGMutablePath()
        path.move(to: p)
        path.addLine(to: q)
        if motion, !line.isHidden { slide(line, to: path) }
        line.path = path
        line.isHidden = false
    }

    /// Names the target under the aim box, and says when everything fits.
    private func placePill(_ a: Advice) {
        if a.ready {
            pill.show("Perfect", back: Theme.good, ink: .black)
            pill.center = CGPoint(x: bounds.midX, y: bounds.height - 106)
        } else if let p = a.aim {
            let f = aimFrame(p)
            pill.show(a.thing.map { "Aim here for the " + $0 } ?? "Aim here", back: UIColor.black.withAlphaComponent(0.55), ink: Theme.accent)
            let half = pill.bounds.width / 2 + 8
            pill.center = CGPoint(x: min(max(f.midX, half), bounds.width - half), y: f.maxY + 20)
        } else {
            pill.isHidden = true
            return
        }
        pill.isHidden = false
    }

    private func placeLabel(_ a: Advice) {
        guard let plan = a.plan, plan.head != nil, a.subject == nil,
              let head = GhostArt.make(plan, in: bounds.size).topHead else {
            label.isHidden = true
            return
        }
        let s = label.bounds.size
        var y = head.minY - s.height - 5
        if y < 3 { y = head.maxY + head.height * 0.5 } // Below the neck, clear of its lines
        let x = min(max(head.midX - s.width / 2, 8), bounds.width - s.width - 8)
        // Setting the centre outside an animation block does not animate.
        label.center = CGPoint(x: x + s.width / 2, y: y + s.height / 2)
        label.isHidden = false
    }
}

/// A short line of text on a rounded back.
final class PillLabel: UILabel {
    override init(frame: CGRect) {
        super.init(frame: frame)
        font = .systemFont(ofSize: 13, weight: .semibold)
        textAlignment = .center
        clipsToBounds = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func show(_ words: String, back: UIColor, ink: UIColor) {
        backgroundColor = back
        textColor = ink
        guard text != words else { return }
        text = words
        let s = intrinsicContentSize
        bounds = CGRect(x: 0, y: 0, width: ceil(s.width) + 22, height: 27)
        layer.cornerRadius = 13.5
    }
}

/// The outlines. Unit: one head height. Origin: middle of the head, y runs down the body.
/// Each point is x, y, corner (1 = sharp). Points run down the right side and back up the left.
enum GhostArt {
    struct Art {
        var front: CGPath
        var back: CGPath?
        var hull: CGPath?      // Edge of the front person as one shape
        var topHead: CGRect?
    }

    struct Figure {
        let body: [CGFloat]
        let holes: [[CGFloat]] // Gaps between arm and body
        let lines: [[CGFloat]] // Open detail lines
        let height: CGFloat    // From the middle of the head to the soles
    }

    private static let legs: [CGFloat] = [
        0.61, 3.35, 0, 0.59, 3.85, 0, 0.50, 4.50, 0, 0.42, 5.00, 0, 0.44, 5.45, 0, 0.36, 6.10, 0, 0.28, 6.60, 0,
        0.34, 6.80, 0, 0.43, 6.94, 0, 0.36, 7.02, 0, 0.18, 7.02, 0, 0.10, 6.90, 0, 0.14, 6.60, 0, 0.13, 6.10, 0, 0.11, 5.50, 0, 0.14, 5.00, 0, 0.12, 4.40, 0,
        0.02, 3.50, 1,
        -0.11, 4.30, 0, -0.18, 5.00, 0, -0.18, 5.50, 0, -0.27, 6.10, 0, -0.33, 6.60, 0, -0.33, 6.88, 0, -0.44, 7.02, 0, -0.64, 7.00, 0, -0.62, 6.86, 0, -0.49, 6.60, 0,
        -0.52, 6.00, 0, -0.55, 5.45, 0, -0.49, 5.00, 0, -0.55, 4.40, 0, -0.60, 3.80, 0
    ]
    private static let pocketRight: [CGFloat] = [
        0.20, 0.64, 0, 0.27, 0.79, 0, 0.50, 0.89, 0, 0.74, 0.99, 0, 0.88, 1.22, 0, 0.94, 1.60, 0, 1.04, 2.05, 0, 1.09, 2.38, 0, 0.98, 2.66, 0, 0.76, 2.96, 0, 0.61, 3.12, 1
    ]
    private static let armLeft: [CGFloat] = [
        -0.61, 3.52, 1, -0.65, 3.72, 0, -0.75, 3.80, 0, -0.85, 3.62, 0, -0.86, 3.25, 0, -0.91, 2.85, 0, -0.96, 2.40, 0, -0.93, 1.90, 0, -0.91, 1.50, 0, -0.86, 1.20, 0,
        -0.73, 0.99, 0, -0.50, 0.89, 0, -0.27, 0.79, 0, -0.20, 0.64, 0
    ]
    private static let gapRight: [CGFloat] = [0.66, 1.70, 1, 0.76, 2.05, 0, 0.85, 2.38, 0, 0.78, 2.60, 0, 0.62, 2.82, 1, 0.56, 2.50, 0, 0.56, 2.15, 0]
    private static let gapLeft: [CGFloat] = [-0.66, 1.75, 1, -0.56, 2.15, 0, -0.57, 2.55, 0, -0.63, 3.20, 1, -0.71, 2.80, 0, -0.75, 2.40, 0, -0.73, 2.00, 0]

    private static func flip(_ a: [CGFloat]) -> [CGFloat] {
        var out: [CGFloat] = []
        var i = a.count - 3
        while i >= 0 {
            out.append(-a[i])
            out.append(a[i + 1])
            out.append(a[i + 2])
            i -= 3
        }
        return out
    }

    static let standing = Figure(body: pocketRight + legs + armLeft, holes: [gapRight, gapLeft], lines: [], height: 7)
    static let relaxed = Figure(body: flip(armLeft) + legs + armLeft, holes: [flip(gapLeft), gapLeft], lines: [], height: 7)
    static let leaning = Figure(body: pocketRight + legs + flip(pocketRight), holes: [gapRight, flip(gapRight)], lines: [], height: 7)

    /// Head and shoulders, with a shorter neck than the full figures.
    static let bust = Figure(body: shape(relaxed.body, neck: 0.12, squash: 1, taper: 0), holes: [], lines: [], height: 7)

    // Seated: elbows on the knees, hands together between them.
    private static let seatRight: [CGFloat] = [
        0.20, 0.64, 0, 0.27, 0.79, 0, 0.50, 0.89, 0, 0.73, 1.00, 0, 0.86, 1.24, 0, 0.94, 1.65, 0, 1.02, 2.10, 0, 1.03, 2.34, 0,
        1.10, 2.62, 0, 1.09, 2.95, 0, 0.99, 3.55, 0, 0.88, 4.25, 0, 0.85, 4.55, 0, 0.97, 4.80, 0, 0.90, 4.92, 0, 0.66, 4.92, 0, 0.57, 4.78, 0, 0.60, 4.30, 0, 0.62, 3.65, 0, 0.55, 3.32, 0, 0.38, 3.14, 0, 0.13, 3.08, 0
    ]
    private static let seatGap: [CGFloat] = [0.62, 1.55, 1, 0.72, 1.90, 0, 0.78, 2.16, 0, 0.66, 2.32, 0, 0.44, 2.47, 1, 0.50, 2.15, 0]
    private static let seatArm: [CGFloat] = [0.98, 2.44, 0, 0.72, 2.58, 0, 0.36, 2.80, 0, 0.12, 2.90, 0, -0.12, 2.90, 0, -0.36, 2.80, 0, -0.72, 2.58, 0, -0.98, 2.44, 0]
    private static let seatHand: [CGFloat] = [0.44, 2.47, 0, 0.24, 2.60, 0, 0.00, 2.70, 0, -0.24, 2.60, 0, -0.44, 2.47, 0]

    /// Moves the body up to the chin, then shortens and narrows it towards the feet.
    private static func shape(_ a: [CGFloat], neck: CGFloat, squash: CGFloat, taper: CGFloat) -> [CGFloat] {
        var out: [CGFloat] = []
        var i = 0
        while i + 2 < a.count {
            let y: CGFloat = a[i + 1]
            let low: CGFloat = max(0, y - 1)
            let narrow: CGFloat = 1 - taper * low
            let down: CGFloat = min(y, 1) + low * squash - neck
            out.append(a[i] * narrow)
            out.append(down)
            out.append(a[i + 2])
            i += 3
        }
        return out
    }

    static let sitting = Figure(body: seatRight + flip(seatRight), holes: [seatGap, flip(seatGap)], lines: [seatArm, seatHand], height: 4.9)
    /// The same pose seen from above: a short body that narrows towards the feet.
    static let crouching: Figure = {
        let f: ([CGFloat]) -> [CGFloat] = { shape($0, neck: 0.10, squash: 0.62, taper: 0.09) }
        return Figure(body: f(sitting.body), holes: sitting.holes.map(f), lines: sitting.lines.map(f), height: 3.35)
    }()

    static func make(_ plan: Plan, in size: CGSize) -> Art {
        guard let h = plan.head else {
            return Art(front: brackets(plan.target ?? CGRect(x: 0.15, y: 0.15, width: 0.7, height: 0.6), in: size), back: nil, hull: nil, topHead: nil)
        }
        let head = CGRect(x: h.minX * size.width, y: h.minY * size.height, width: h.width * size.width, height: h.height * size.height)
        let feet = plan.feet.map { CGPoint(x: $0.x * size.width, y: $0.y * size.height) }
        let lean = CGFloat(plan.recipe.lean)
        let kind = plan.recipe.kind
        guard kind == .pair else {
            let fig: Figure
            switch kind {
            case .wallLean: fig = leaning
            case .fromAbove: fig = crouching
            case .seated, .sitAlone: fig = sitting
            case .closeUp: fig = bust
            case .lookAway: fig = relaxed
            default: fig = standing
            }
            let p = person(fig, head: head, feet: kind == .closeUp ? nil : feet, lean: lean)
            return Art(front: p.path, back: nil, hull: nil, topHead: head)
        }
        // A pair: the other head touches this one, higher or lower, on the side with more room.
        let lower = head.midY > size.height * 0.42
        let side: CGFloat = (head.midX < size.width * 0.5) ? 1 : -1
        let other = head.offsetBy(dx: side * head.width * 0.70, dy: (lower ? -0.62 : 0.62) * head.height)
        let near = lower ? head : other
        let far = lower ? other : head
        let out: CGFloat = near.midX < far.midX ? 1 : -1
        let a = person(relaxed, head: near, feet: nil, lean: 5 * out)
        let b = person(relaxed, head: far, feet: nil, lean: -4 * out)
        return Art(front: a.path, back: b.path, hull: a.hull, topHead: far)
    }

    static func person(_ f: Figure, head: CGRect, feet: CGPoint?, lean: CGFloat) -> (path: CGPath, hull: CGPath) {
        let u = head.height
        let c = CGPoint(x: head.midX, y: head.midY)
        var angle = lean * .pi / 180          // + turns the feet to the left
        var long: CGFloat = 1
        if let p = feet, p.y > head.maxY {
            angle = atan2(c.x - p.x, p.y - c.y)
            let d = hypot(p.x - c.x, p.y - c.y) / (u * f.height)
            if d > 0.86 { long = min(d, 1.25) } // Otherwise the frame cuts the body off
        }
        angle = min(max(angle, -0.6), 0.6)
        let wide = min(max(head.width / (0.75 * u), 0.85), 1.15) * sqrt(long)
        func body(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            // Only the part below the chin stretches, so the neck keeps its length.
            let yy = (y <= 0.9 ? y : 0.9 + (y - 0.9) * (long * f.height - 0.9) / (f.height - 0.9)) * u
            let xx = x * wide * u
            return CGPoint(x: c.x + xx * cos(angle) - yy * sin(angle), y: c.y + xx * sin(angle) + yy * cos(angle))
        }
        // The head follows half of the lean. Angle t: 0 = crown, 180 = chin.
        func skull(_ t: CGFloat) -> CGPoint {
            let r = t * .pi / 180
            let down = -cos(r)
            let x = sin(r) * (1 - 0.13 * max(0, down) * max(0, down) - 0.03 * down) * head.width / 2
            let y = down * u / 2
            let k = angle / 2
            return CGPoint(x: c.x + x * cos(k) - y * sin(k), y: c.y + x * sin(k) + y * cos(k))
        }
        func points(_ raw: [CGFloat]) -> [(CGPoint, Bool)] {
            stride(from: 0, to: raw.count - 2, by: 3).map { (body(raw[$0], raw[$0 + 1]), raw[$0 + 2] > 0) }
        }
        let jaw: CGFloat = 143
        let outline = [(skull(jaw), true)] + points(f.body) + [(skull(360 - jaw), true)]
        let path = CGMutablePath()
        let ring = stride(from: CGFloat(0), to: 360, by: 20).map { (skull($0), false) }
        curve(ring, closed: true, into: path)
        curve(outline, closed: false, into: path)
        for h in f.holes { curve(points(h).reversed(), closed: true, into: path) } // Reversed, so it cuts a hole
        for l in f.lines { curve(points(l), closed: false, into: path) }
        let hull = CGMutablePath()
        let crown = stride(from: 360 - jaw + 17, to: 360 + jaw - 5, by: 20).map { (skull($0), false) }
        curve(outline + crown, closed: true, into: hull)
        return (path, hull)
    }

    /// A smooth line through the points.
    static func curve(_ p: [(CGPoint, Bool)], closed: Bool, into path: CGMutablePath) {
        let n = p.count
        guard n > 2 else { return }
        func tangent(_ i: Int) -> CGPoint {
            if p[i].1 || (!closed && (i == 0 || i == n - 1)) { return .zero }
            let a = p[(i + n - 1) % n].0, b = p[(i + 1) % n].0
            let d = max(hypot(b.x - a.x, b.y - a.y), 0.001)
            return CGPoint(x: (b.x - a.x) / d, y: (b.y - a.y) / d)
        }
        path.move(to: p[0].0)
        for i in 0..<(closed ? n : n - 1) {
            let j = (i + 1) % n
            let a = p[i].0, b = p[j].0, s = tangent(i), e = tangent(j)
            let d = hypot(b.x - a.x, b.y - a.y) * 0.36
            path.addCurve(to: b, control1: CGPoint(x: a.x + s.x * d, y: a.y + s.y * d), control2: CGPoint(x: b.x - e.x * d, y: b.y - e.y * d))
        }
        if closed { path.closeSubpath() }
    }

    static func brackets(_ t: CGRect, in size: CGSize) -> CGPath {
        let r = CGRect(x: t.minX * size.width, y: t.minY * size.height, width: t.width * size.width, height: t.height * size.height)
            .intersection(CGRect(x: 10, y: 10, width: size.width - 20, height: size.height - 134)) // Clear of the popup and the fade
        let path = CGMutablePath()
        guard !r.isNull else { return path }
        let arm = min(26, min(r.width, r.height) / 3), bend: CGFloat = min(8, arm / 2)
        for (x, y, dx, dy) in [(r.minX, r.minY, 1, 1), (r.maxX, r.minY, -1, 1), (r.maxX, r.maxY, -1, -1), (r.minX, r.maxY, 1, -1)] as [(CGFloat, CGFloat, CGFloat, CGFloat)] {
            path.move(to: CGPoint(x: x, y: y + dy * arm))
            path.addLine(to: CGPoint(x: x, y: y + dy * bend))
            path.addQuadCurve(to: CGPoint(x: x + dx * bend, y: y), control: CGPoint(x: x, y: y))
            path.addLine(to: CGPoint(x: x + dx * arm, y: y))
        }
        return path
    }
}
