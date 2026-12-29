import UIKit

/// The one box over the camera. White: go here. Yellow: nearly, follow the dots. Green: take it.
final class GuideView: UIView {
    private let shade = CAShapeLayer()   // Darkens what is outside a person's box
    private let line = CAShapeLayer()    // Dots from here to there
    private let frameBox = CAShapeLayer()
    private let pill = PillLabel()
    private var advice: Advice?
    private var kind: ShotKind?

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        clipsToBounds = true
        shade.fillRule = .evenOdd
        shade.fillColor = UIColor.black.withAlphaComponent(0.32).cgColor
        shade.opacity = 0
        line.fillColor = UIColor.clear.cgColor
        line.strokeColor = Theme.accent.cgColor
        line.lineWidth = 4
        line.lineCap = .round
        line.lineDashPattern = [0.1, 10]
        frameBox.fillColor = UIColor.clear.cgColor
        frameBox.lineWidth = 3.5
        for l in [line, frameBox] {
            l.shadowColor = UIColor.black.cgColor
            l.shadowOpacity = 0.35
            l.shadowRadius = 3
            l.shadowOffset = .zero
        }
        for l in [shade, line, frameBox] {
            l.contentsScale = UIScreen.main.scale
            layer.addSublayer(l)
        }
        line.isHidden = true
        frameBox.isHidden = true
        pill.isHidden = true
        addSubview(pill)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func layoutSubviews() {
        super.layoutSubviews()
        if let a = advice { show(a, moving: false) }
    }

    func update(_ a: Advice) {
        advice = a
        show(a, moving: true)
    }

    // MARK: Where the box goes

    /// Bottom of the free space above the popup.
    private var floorY: CGFloat { bounds.height - 92 }

    /// From the top of the head to the lowest part that shows, as wide as the shoulders.
    private func personBox(_ plan: Plan, _ head: CGRect) -> CGRect {
        let w = bounds.width, h = bounds.height
        let near = plan.recipe.kind == .closeUp
        let side = head.width * (near ? 0.22 : 0.85)
        let feet = plan.feet ?? CGPoint(x: head.midX, y: 1)
        var left = head.minX - side
        var right = head.maxX + side
        if feet.y < 0.97 || abs(feet.x - head.midX) > head.width {
            left = min(left, feet.x - head.width * 0.8)
            right = max(right, feet.x + head.width * 0.8)
        }
        if plan.recipe.kind == .pair { // The second head sits beside this one, on the roomier side
            if head.midX < 0.5 { right += head.width * 0.9 } else { left -= head.width * 0.9 }
        }
        let x0 = max(left * w, 10)
        let x1 = min(right * w, w - 10)
        let y0 = max((head.minY - head.height * 0.10) * h, 10)
        let y1 = min((feet.y + 0.01) * h, floorY)
        return CGRect(x: x0, y: y0, width: max(60, x1 - x0), height: max(80, y1 - y0))
    }

    /// Bring the middle of the picture into this box.
    private func aimBox(_ p: CGPoint) -> CGRect {
        let w = bounds.width * 0.27
        let h = w * bounds.height / max(bounds.width, 1)
        let x = min(max(p.x * bounds.width - w / 2, 10), bounds.width - w - 10)
        let y = min(max(p.y * bounds.height - h / 2, 10), floorY - h - 32)
        return CGRect(x: x, y: y, width: w, height: h)
    }

    // MARK: Drawing

    private func show(_ a: Advice, moving: Bool) {
        guard bounds.width > 0, bounds.height > 0, let plan = a.plan else {
            for l in [line, frameBox] { l.isHidden = true }
            shade.opacity = 0
            pill.isHidden = true
            return
        }
        var box: CGRect?
        var from: CGPoint?
        var to: CGPoint?
        var color = UIColor.white
        var words: String?
        let person = plan.head != nil
        if let head = plan.head {
            box = personBox(plan, head)
            if let s = a.subject {
                color = Theme.accent
                from = CGPoint(x: s.x * bounds.width, y: s.y * bounds.height)
                to = CGPoint(x: head.midX * bounds.width, y: head.midY * bounds.height)
            } else {
                words = "Head here"
            }
        } else if let p = a.aim {
            let b = aimBox(a.ready ? CGPoint(x: 0.5, y: 0.5) : p)
            box = b
            color = Theme.accent
            words = a.thing.map { "Aim here for the " + $0 } ?? "Aim here"
            from = CGPoint(x: bounds.midX, y: bounds.midY)
            to = CGPoint(x: b.midX, y: b.midY)
        } else if a.ready {
            box = CGRect(x: 14, y: 14, width: bounds.width - 28, height: floorY - 24)
        }
        if a.ready {
            color = Theme.good
            words = "Perfect"
        }

        let same = kind == plan.recipe.kind && !frameBox.isHidden
        kind = plan.recipe.kind
        let slide = moving && same && !UIAccessibility.isReduceMotionEnabled
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if let b = box {
            let outline = UIBezierPath(roundedRect: b, cornerRadius: 22)
            put(outline.cgPath, on: frameBox, slide: slide)
            frameBox.strokeColor = color.cgColor
            frameBox.isHidden = false
            let hole = UIBezierPath(rect: bounds)
            hole.append(outline)
            put(hole.cgPath, on: shade, slide: slide)
            shade.opacity = person && !a.ready ? 1 : 0
        } else {
            frameBox.isHidden = true
            shade.opacity = 0
        }
        if !a.ready, let p = from, let q = to, hypot(q.x - p.x, q.y - p.y) > 26 {
            let path = CGMutablePath()
            path.move(to: p)
            path.addLine(to: q)
            put(path, on: line, slide: slide && !line.isHidden)
            line.isHidden = false
        } else {
            line.isHidden = true
        }
        CATransaction.commit()
        label(words, box, inside: person && !a.ready, color: a.ready ? Theme.good : color, ready: a.ready)
    }

    private func put(_ path: CGPath, on l: CAShapeLayer, slide: Bool) {
        if slide, let old = l.presentation()?.path ?? l.path {
            let m = CABasicAnimation(keyPath: "path")
            m.fromValue = old
            m.toValue = path
            m.duration = 0.2
            l.add(m, forKey: "path")
        } else {
            l.removeAnimation(forKey: "path")
        }
        l.path = path
    }

    private func label(_ words: String?, _ box: CGRect?, inside: Bool, color: UIColor, ready: Bool) {
        guard let t = words, let b = box else {
            pill.isHidden = true
            return
        }
        pill.show(t, back: ready ? Theme.good : UIColor.black.withAlphaComponent(0.55), ink: ready ? .black : color)
        let half = pill.bounds.width / 2 + 8
        let x = min(max(inside ? headX(b) : b.midX, half), bounds.width - half)
        // The head label hangs on the top edge. The others sit on the lower edge.
        let y = inside ? max(b.minY + 2, 18) : min(b.maxY + 20, floorY - 6)
        pill.center = CGPoint(x: x, y: y)
        pill.isHidden = false
    }

    private func headX(_ b: CGRect) -> CGFloat {
        guard let head = advice?.plan?.head else { return b.midX }
        return head.midX * bounds.width
    }
}

/// A short line of text on a rounded back.
final class PillLabel: UILabel {
    override init(frame: CGRect) {
        super.init(frame: frame)
        font = .systemFont(ofSize: 14, weight: .semibold)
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
        bounds = CGRect(x: 0, y: 0, width: ceil(s.width) + 24, height: 29)
        layer.cornerRadius = 14.5
    }
}
