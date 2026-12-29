import UIKit

/// Circle = where the subject should go. Dot = where it is now.
final class GuideView: UIView {
    private let ring = CAShapeLayer()
    private let dot = CAShapeLayer()

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        ring.path = UIBezierPath(ovalIn: CGRect(x: -26, y: -26, width: 52, height: 52)).cgPath
        ring.fillColor = UIColor.clear.cgColor
        ring.lineWidth = 2
        dot.path = UIBezierPath(ovalIn: CGRect(x: -5, y: -5, width: 10, height: 10)).cgPath
        for l in [ring, dot] {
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
            for l in [ring, dot] { l.isHidden = true }
            return
        }
        let from = CGPoint(x: s.x * bounds.width, y: s.y * bounds.height)
        let to = CGPoint(x: t.x * bounds.width, y: t.y * bounds.height)
        let color = (a.ready ? Theme.accent : UIColor.white).cgColor
        ring.strokeColor = color
        dot.fillColor = color
        CATransaction.begin()
        CATransaction.setDisableActions(ring.isHidden)
        ring.isHidden = false
        dot.isHidden = a.ready
        ring.position = to
        dot.position = from
        CATransaction.commit()
    }
}
