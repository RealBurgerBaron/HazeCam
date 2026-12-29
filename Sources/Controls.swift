import UIKit

/// The popup: score in a ring, a rating, and one thing to do next.
final class ScoreCard: UIView {
    private let blur = UIVisualEffectView(effect: UIBlurEffect(style: .systemThinMaterialDark))
    private let fill = UIView()
    private let track = CAShapeLayer()
    private let arc = CAShapeLayer()
    private let number = UILabel()
    private let title = UILabel()
    private let detail = UILabel()
    private let arrow = UIImageView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        layer.cornerRadius = 22
        clipsToBounds = true
        fill.backgroundColor = .white
        fill.alpha = 0
        let circle = UIBezierPath(arcCenter: CGPoint(x: 36, y: 34), radius: 21, startAngle: -.pi / 2, endAngle: .pi * 1.5, clockwise: true)
        for l in [track, arc] {
            l.path = circle.cgPath
            l.fillColor = UIColor.clear.cgColor
            l.lineWidth = 3
            l.contentsScale = UIScreen.main.scale
        }
        arc.lineCap = .round
        arc.strokeEnd = 0
        number.font = .monospacedDigitSystemFont(ofSize: 16, weight: .semibold)
        number.textAlignment = .center
        title.font = .systemFont(ofSize: 17, weight: .semibold)
        detail.font = .systemFont(ofSize: 15)
        for l in [title, detail] {
            l.adjustsFontSizeToFitWidth = true
            l.minimumScaleFactor = 0.75
        }
        arrow.contentMode = .center
        arrow.preferredSymbolConfiguration = UIImage.SymbolConfiguration(pointSize: 22, weight: .semibold)
        addSubview(blur)
        addSubview(fill)
        layer.addSublayer(track)
        layer.addSublayer(arc)
        for v in [number, title, detail, arrow] as [UIView] { addSubview(v) }
        isAccessibilityElement = true
        show(score: nil, title: "BurgerBooth", detail: "Point phone at a light", move: .stay, ready: false)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var intrinsicContentSize: CGSize { CGSize(width: UIView.noIntrinsicMetric, height: 68) }

    override func layoutSubviews() {
        super.layoutSubviews()
        blur.frame = bounds
        fill.frame = bounds
        number.frame = CGRect(x: 15, y: 13, width: 42, height: 42)
        let x: CGFloat = track.isHidden ? 20 : 72
        let w = bounds.width - x - 52
        title.frame = CGRect(x: x, y: 12, width: w, height: 22)
        detail.frame = CGRect(x: x, y: 35, width: w, height: 20)
        arrow.frame = CGRect(x: bounds.width - 52, y: 12, width: 44, height: 44)
    }

    static func rating(_ score: Int) -> String {
        score >= 85 ? "Great" : score >= 70 ? "Good" : score >= 45 ? "Okay" : "Could be better"
    }

    func show(score: Int?, title t: String, detail d: String, move: Move, ready: Bool, swap: Bool = false) {
        let ink: UIColor = ready ? .black : .white
        number.text = score.map(String.init)
        track.isHidden = score == nil
        arc.isHidden = score == nil
        setNeedsLayout()
        title.text = t
        detail.text = d
        number.textColor = ink
        title.textColor = ink
        detail.textColor = ink.withAlphaComponent(0.72)
        arrow.tintColor = ink
        track.strokeColor = ink.withAlphaComponent(0.2).cgColor
        arc.strokeColor = ink.cgColor
        arc.strokeEnd = CGFloat(min(100, max(0, score ?? 0))) / 100
        let names: [Move: String] = [.left: "arrow.left", .right: "arrow.right", .up: "arrow.up", .down: "arrow.down"]
        arrow.image = (names[move] ?? (swap ? "arrow.2.circlepath" : nil)).flatMap { UIImage(systemName: $0) }
        let solid: CGFloat = ready ? 1 : 0
        if fill.alpha != solid { UIView.animate(withDuration: 0.2) { self.fill.alpha = solid } }
        accessibilityHint = swap ? "Double tap for another shot idea" : nil
        accessibilityLabel = (score.map { "Score \($0). " } ?? "") + "\(t). \(d)"
    }
}
