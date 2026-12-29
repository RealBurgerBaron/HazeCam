import UIKit

/// Heart = where the subject should go. Dot = where it is now. Arrow = which way to move.
final class GuideView: UIView {
    private let heart = CAShapeLayer()
    private let dot = CAShapeLayer()
    private let arrow = CAShapeLayer()
    private var wasReady = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        heart.path = Theme.heart(38).cgPath
        heart.lineWidth = 3
        dot.path = UIBezierPath(ovalIn: CGRect(x: -9, y: -9, width: 18, height: 18)).cgPath
        dot.fillColor = Theme.pink.cgColor
        dot.strokeColor = Theme.black.cgColor
        dot.lineWidth = 2
        let a = UIBezierPath()
        for x in [CGFloat(-9), CGFloat(9)] {
            a.move(to: CGPoint(x: x - 7, y: -15))
            a.addLine(to: CGPoint(x: x + 7, y: 0))
            a.addLine(to: CGPoint(x: x - 7, y: 15))
        }
        arrow.path = a.cgPath
        arrow.fillColor = UIColor.clear.cgColor
        arrow.strokeColor = Theme.pink.cgColor
        arrow.lineWidth = 7
        arrow.lineCap = .round
        for l in [heart, dot, arrow] {
            l.lineJoin = .round
            l.contentsScale = UIScreen.main.scale
            l.shadowOpacity = 0.45
            l.shadowRadius = 4
            l.shadowOffset = .zero
            l.isHidden = true
            layer.addSublayer(l)
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func update(_ a: Advice) {
        guard let s = a.subject, let t = a.target else {
            for l in [heart, dot, arrow] { l.isHidden = true }
            wasReady = false
            return
        }
        let w = bounds.width, h = bounds.height
        heart.isHidden = false
        dot.isHidden = false
        heart.fillColor = (a.ready ? Theme.pink : UIColor.white.withAlphaComponent(0.15)).cgColor
        heart.strokeColor = (a.ready ? Theme.black : UIColor.white).cgColor
        heart.position = CGPoint(x: t.x * w, y: t.y * h)
        dot.position = CGPoint(x: s.x * w, y: s.y * h)
        arrow.isHidden = a.move == .stay
        switch a.move {
        case .left: place(CGPoint(x: 34, y: h / 2), .pi)
        case .right: place(CGPoint(x: w - 34, y: h / 2), 0)
        case .up: place(CGPoint(x: w / 2, y: 84), -.pi / 2)
        case .down: place(CGPoint(x: w / 2, y: h - 92), .pi / 2)
        case .stay: break
        }
        if a.ready && !wasReady && !UIAccessibility.isReduceMotionEnabled { burst(at: heart.position) }
        wasReady = a.ready
    }

    private func place(_ p: CGPoint, _ angle: CGFloat) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        arrow.position = p
        arrow.transform = CATransform3DMakeRotation(angle, 0, 0, 1)
        CATransaction.commit()
    }

    private func burst(at p: CGPoint) {
        for i in 0..<8 {
            let l = CAShapeLayer()
            l.path = Theme.heart(CGFloat(8 + (i % 3) * 4)).cgPath
            l.fillColor = (i % 2 == 0 ? Theme.cream : Theme.pink).cgColor
            let angle = CGFloat(i) * .pi / 4
            let end = CGPoint(x: p.x + cos(angle) * 88, y: p.y + sin(angle) * 88)
            l.position = end
            l.opacity = 0
            layer.addSublayer(l)
            let move = CABasicAnimation(keyPath: "position")
            move.fromValue = NSValue(cgPoint: p)
            move.toValue = NSValue(cgPoint: end)
            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = 1
            fade.toValue = 0
            let g = CAAnimationGroup()
            g.animations = [move, fade]
            g.duration = 0.6
            CATransaction.begin()
            CATransaction.setCompletionBlock { l.removeFromSuperlayer() }
            l.add(g, forKey: "burst")
            CATransaction.commit()
        }
    }
}
