import UIKit

/// One box that stays still. White: put it in here. Green: take the photo.
final class GuideView: UIView {
    private let shade = CAShapeLayer()
    private let edge = CAShapeLayer()
    private var shown: CGRect?
    private var key = ""

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        clipsToBounds = true
        shade.fillRule = .evenOdd
        shade.fillColor = UIColor.black.withAlphaComponent(0.38).cgColor
        shade.opacity = 0
        edge.fillColor = UIColor.clear.cgColor
        edge.strokeColor = UIColor.white.cgColor
        edge.lineWidth = 4
        edge.opacity = 0
        for l in [shade, edge] {
            l.contentsScale = UIScreen.main.scale
            layer.addSublayer(l)
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func layoutSubviews() {
        super.layoutSubviews()
        draw()
    }

    private func draw() {
        guard let b = shown, bounds.width > 0 else { return }
        let r = CGRect(x: b.minX * bounds.width, y: b.minY * bounds.height, width: b.width * bounds.width, height: b.height * bounds.height)
        let outline = UIBezierPath(roundedRect: r, cornerRadius: 26)
        let hole = UIBezierPath(rect: bounds)
        hole.append(outline)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        edge.path = outline.cgPath
        shade.path = hole.cgPath
        CATransaction.commit()
    }

    func update(_ a: Advice) {
        let box = a.plan?.recipe.box
        let name = a.plan.map { "\($0.recipe.kind.rawValue)\($0.recipe.wide)" } ?? ""
        if name != key {
            // A new shot fades in at its own place and never slides there
            key = name
            shown = box
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            edge.opacity = 0
            shade.opacity = 0
            CATransaction.commit()
            draw()
        }
        CATransaction.begin()
        CATransaction.setAnimationDuration(0.25)
        edge.opacity = box == nil ? 0 : 1
        edge.strokeColor = (a.ready ? Theme.good : UIColor.white).cgColor
        edge.lineWidth = a.ready ? 7 : 4
        shade.opacity = box == nil || a.ready ? 0 : 1
        CATransaction.commit()
    }
}
