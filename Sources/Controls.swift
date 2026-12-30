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
        fill.backgroundColor = Theme.good
        fill.alpha = 0
        label.font = .systemFont(ofSize: 20, weight: .semibold)
        label.textColor = .white
        label.numberOfLines = 2
        label.adjustsFontSizeToFitWidth = true
        label.minimumScaleFactor = 0.7
        another.setTitle("New idea", for: .normal)
        another.titleLabel?.font = .systemFont(ofSize: 15, weight: .semibold)
        another.setTitleColor(.white, for: .normal)
        another.backgroundColor = UIColor.white.withAlphaComponent(0.2)
        another.layer.cornerRadius = 18
        for v in [blur, fill, label, another] as [UIView] { addSubview(v) }
        show("Looking for a good shot", ready: false, ideas: false)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func layoutSubviews() {
        super.layoutSubviews()
        blur.frame = bounds
        fill.frame = bounds
        another.frame = CGRect(x: bounds.width - 104, y: bounds.midY - 18, width: 90, height: 36)
        let room = another.isHidden ? bounds.width - 36 : bounds.width - 136
        label.frame = CGRect(x: 18, y: 6, width: room, height: bounds.height - 12)
        label.textAlignment = another.isHidden ? .center : .left
    }

    func show(_ text: String, ready: Bool, ideas: Bool) {
        label.text = text
        label.textColor = ready ? .black : .white
        if another.isHidden == ideas {
            another.isHidden = !ideas
            setNeedsLayout()
        }
        if ready != self.ready {
            self.ready = ready
            another.backgroundColor = (ready ? UIColor.black : UIColor.white).withAlphaComponent(ready ? 0.75 : 0.2)
            UIView.animate(withDuration: 0.2) { self.fill.alpha = ready ? 1 : 0 }
        }
    }
}
