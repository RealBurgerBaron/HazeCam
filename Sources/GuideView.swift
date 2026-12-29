import UIKit

/// Ring = where the subject should go. Dot = where it is now.
final class GuideView: UIView {
    private let ring = CAShapeLayer()
    private let dot = CAShapeLayer()

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        ring.path = UIBezierPath(ovalIn: CGRect(x: -30, y: -30, width: 60, height: 60)).cgPath
        ring.fillColor = UIColor.clear.cgColor
        ring.lineWidth = 3
        dot.path = UIBezierPath(ovalIn: CGRect(x: -8, y: -8, width: 16, height: 16)).cgPath
        for l in [ring, dot] {
            l.contentsScale = UIScreen.main.scale
            l.shadowOpacity = 0.6
            l.shadowRadius = 3
            l.shadowOffset = .zero
            l.isHidden = true
            layer.addSublayer(l)
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func update(_ a: Advice) {
        guard let s = a.subject, let t = a.target else {
            ring.isHidden = true
            dot.isHidden = true
            return
        }
        let color = (a.ready ? Theme.pink : UIColor.white).cgColor
        ring.isHidden = false
        dot.isHidden = false
        ring.strokeColor = color
        dot.fillColor = color
        ring.position = CGPoint(x: t.x * bounds.width, y: t.y * bounds.height)
        dot.position = CGPoint(x: s.x * bounds.width, y: s.y * bounds.height)
    }
}
