import UIKit

/// A word plus five hearts that fill up with the score.
final class MeterView: UIView {
    private let word = UILabel()
    private var stars: [CAShapeLayer] = []

    override init(frame: CGRect) {
        super.init(frame: frame)
        word.font = Theme.font(22, .heavy)
        word.textColor = Theme.black
        word.adjustsFontSizeToFitWidth = true
        word.minimumScaleFactor = 0.7
        addSubview(word)
        for _ in 0..<5 {
            let s = CAShapeLayer()
            s.path = Theme.heart(10).cgPath
            s.strokeColor = Theme.black.cgColor
            s.lineWidth = 1.5
            s.lineJoin = .round
            s.contentsScale = UIScreen.main.scale
            layer.addSublayer(s)
            stars.append(s)
        }
        isAccessibilityElement = true
        show(0, ready: false)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func layoutSubviews() {
        super.layoutSubviews()
        word.frame = CGRect(x: 0, y: 0, width: bounds.width, height: 27)
        for (i, s) in stars.enumerated() { s.position = CGPoint(x: 11 + CGFloat(i) * 23, y: 39) }
    }

    func show(_ score: Int, ready: Bool) {
        let text = ready ? Copy.ready : score >= 70 ? Copy.close : score >= 45 ? Copy.warm : Copy.cold
        if word.text != text { word.text = text }
        let filled = ready ? 5 : min(4, score / 20)
        for (i, s) in stars.enumerated() { s.fillColor = (i < filled ? Theme.cream : UIColor.clear).cgColor }
        accessibilityLabel = "\(text), \(score) out of 100"
    }
}

/// One look, shown as a round swatch.
final class LookButton: UIButton {
    private let swatch = CAGradientLayer()
    private let ring = CAShapeLayer()

    init(name: String, top: UIColor, bottom: UIColor) {
        super.init(frame: .zero)
        swatch.colors = [top.cgColor, bottom.cgColor]
        ring.fillColor = Theme.cream.cgColor
        ring.strokeColor = Theme.black.cgColor
        ring.lineWidth = 2
        layer.addSublayer(ring)
        layer.addSublayer(swatch)
        setTitle(name, for: .normal)
        setTitleColor(Theme.black, for: .normal)
        titleLabel?.textAlignment = .center
        pick(false)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func pick(_ on: Bool) {
        ring.isHidden = !on
        titleLabel?.font = Theme.font(14, on ? .black : .semibold)
        accessibilityTraits = on ? [.button, .selected] : .button
    }

    override func titleRect(forContentRect r: CGRect) -> CGRect {
        CGRect(x: 0, y: r.height - 18, width: r.width, height: 18)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let d: CGFloat = 38
        let box = CGRect(x: (bounds.width - d) / 2, y: 5, width: d, height: d)
        swatch.frame = box
        swatch.cornerRadius = d / 2
        ring.path = UIBezierPath(ovalIn: box.insetBy(dx: -4, dy: -4)).cgPath
    }
}
