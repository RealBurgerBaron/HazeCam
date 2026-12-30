import UIKit

/// One sentence at the bottom of the picture, and a way to get another idea.
final class HintBar: UIView {
    let another = UIButton(type: .custom)
    private let blur = UIVisualEffectView(effect: UIBlurEffect(style: .systemThinMaterialDark))
    private let fill = UIView()
    private let label = UILabel()
    private var ready = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        layer.cornerRadius = 22
        clipsToBounds = true
        layer.borderColor = Theme.good.cgColor
        fill.backgroundColor = Theme.good
        fill.alpha = 0
        label.font = UIFontMetrics(forTextStyle: .body).scaledFont(for: Theme.font(20), maximumPointSize: 28)
        label.textColor = .white
        label.numberOfLines = 2
        label.accessibilityTraits = .updatesFrequently
        label.adjustsFontSizeToFitWidth = true
        label.minimumScaleFactor = 0.7
        another.setTitle("New idea", for: .normal)
        another.titleLabel?.font = .systemFont(ofSize: 15, weight: .semibold)
        another.setTitleColor(.white, for: .normal)
        another.backgroundColor = UIColor.white.withAlphaComponent(0.12)
        another.layer.cornerRadius = 22
        for v in [blur, fill, label, another] as [UIView] { addSubview(v) }
        show("Looking for a good shot", ready: false, ideas: false)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func layoutSubviews() {
        super.layoutSubviews()
        blur.frame = bounds
        fill.frame = bounds
        another.frame = CGRect(x: bounds.width - 102, y: bounds.midY - 22, width: 90, height: 44)
        let room = another.isHidden ? bounds.width - 36 : bounds.width - 130
        label.frame = CGRect(x: 18, y: 6, width: room, height: bounds.height - 12)
        label.textAlignment = another.isHidden ? .center : .left
    }

    /// Ready and sure fills the bar with white. Ready but not sure only gets a white rim.
    func show(_ text: String, ready isReady: Bool, sure: Bool = true, ideas: Bool) {
        let ready = isReady && sure
        layer.borderWidth = isReady && !sure ? 2 : 0
        label.text = text
        label.textColor = ready ? .black : .white
        if another.isHidden == ideas {
            another.isHidden = !ideas
            setNeedsLayout()
        }
        if ready != self.ready {
            self.ready = ready
            another.backgroundColor = (ready ? UIColor.black : UIColor.white).withAlphaComponent(ready ? 0.75 : 0.12)
            UIView.animate(withDuration: 0.25) { self.fill.alpha = ready ? 1 : 0 }
        }
    }
}
