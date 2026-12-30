import UIKit

/// One box that stays still. Thin line: put it in here. Thick glowing line: take the photo.
final class GuideView: UIView {
    private let shade = CAShapeLayer()
    private let wash = CAGradientLayer()
    private let glow = CALayer()
    private let under = CAShapeLayer()
    private let edge = CAShapeLayer()
    private var shown: CGRect?
    private var key = ""

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        clipsToBounds = true
        shade.fillRule = .evenOdd
        shade.fillColor = UIColor.black.withAlphaComponent(0.38).cgColor
        // White haze that starts well outside the middle of the picture
        wash.type = .radial
        wash.startPoint = CGPoint(x: 0.5, y: 0.5)
        wash.endPoint = CGPoint(x: 1.08, y: 1.08)
        wash.colors = [Theme.good.withAlphaComponent(0).cgColor, Theme.good.withAlphaComponent(0).cgColor,
                       Theme.good.withAlphaComponent(0.42).cgColor]
        wash.locations = [0, 0.62, 1]
        glow.shadowColor = Theme.good.cgColor
        glow.shadowOpacity = 1
        glow.shadowRadius = 14
        glow.shadowOffset = .zero
        // A faint dark rim keeps the white line visible on a white sky
        under.fillColor = UIColor.clear.cgColor
        under.strokeColor = UIColor.black.withAlphaComponent(0.3).cgColor
        under.lineWidth = 6
        edge.fillColor = UIColor.clear.cgColor
        edge.strokeColor = UIColor.white.cgColor
        edge.lineWidth = 3
        for l in [shade, wash, glow, under, edge] as [CALayer] {
            l.opacity = 0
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
        guard bounds.width > 0 else { return }
        var r = bounds.insetBy(dx: 10, dy: 10)  // No box: the whole picture is the box
        if let b = shown {
            r = CGRect(x: b.minX * bounds.width, y: b.minY * bounds.height, width: b.width * bounds.width, height: b.height * bounds.height)
        }
        let outline = UIBezierPath(roundedRect: r, cornerRadius: 26)
        let hole = UIBezierPath(rect: bounds)
        hole.append(outline)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        wash.frame = bounds
        glow.frame = bounds
        glow.shadowPath = outline.cgPath.copy(strokingWithWidth: 12, lineCap: .round, lineJoin: .round, miterLimit: 10)
        edge.path = outline.cgPath
        under.path = outline.cgPath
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
            for l in [shade, wash, glow, under, edge] as [CALayer] { l.opacity = 0 }
            CATransaction.commit()
            draw()
        }
        let ready = a.ready && a.plan != nil
        let sure = ready && a.sure
        let line: Float = box != nil || ready ? 1 : 0
        CATransaction.begin()
        CATransaction.setAnimationDuration(0.25)
        edge.opacity = line
        under.opacity = line
        edge.lineWidth = sure ? 8 : ready ? 6 : 3
        under.lineWidth = sure ? 11 : ready ? 9 : 6
        glow.opacity = sure ? 1 : ready ? 0.45 : 0
        wash.opacity = sure ? 1 : 0
        shade.opacity = box == nil || ready ? 0 : 1
        CATransaction.commit()
    }
}
