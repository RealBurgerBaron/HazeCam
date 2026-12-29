import UIKit

/// Circle = where the subject should go. Dot = where it is now.
final class GuideView: UIView {
    private let ring = CAShapeLayer()
    private let dot = CAShapeLayer()
    private let line = CAShapeLayer()

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        ring.path = UIBezierPath(ovalIn: CGRect(x: -26, y: -26, width: 52, height: 52)).cgPath
        ring.fillColor = UIColor.clear.cgColor
        ring.lineWidth = 2
        dot.path = UIBezierPath(ovalIn: CGRect(x: -5, y: -5, width: 10, height: 10)).cgPath
        line.lineWidth = 1.5
        line.strokeColor = UIColor.white.withAlphaComponent(0.7).cgColor
        for l in [line, ring, dot] {
            l.contentsScale = UIScreen.main.scale
            l.shadowOpacity = 0.4
            l.shadowRadius = 3
            l.shadowOffset = .zero
            l.isHidden = true
            layer.addSublayer(l)
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func update(_ a: Advice) {
        guard let s = a.subject, let t = a.target else {
            for l in [line, ring, dot] { l.isHidden = true }
            return
        }
        let from = CGPoint(x: s.x * bounds.width, y: s.y * bounds.height)
        let to = CGPoint(x: t.x * bounds.width, y: t.y * bounds.height)
        let color = (a.ready ? Theme.accent : UIColor.white).cgColor
        ring.isHidden = false
        dot.isHidden = false
        ring.strokeColor = color
        dot.fillColor = color
        ring.position = to
        dot.position = from
        let d = hypot(to.x - from.x, to.y - from.y)
        line.isHidden = d < 40
        if d >= 40 {
            let p = UIBezierPath()
            p.move(to: CGPoint(x: from.x + (to.x - from.x) * 10 / d, y: from.y + (to.y - from.y) * 10 / d))
            p.addLine(to: CGPoint(x: to.x - (to.x - from.x) * 28 / d, y: to.y - (to.y - from.y) * 28 / d))
            line.path = p.cgPath
        }
    }
}
