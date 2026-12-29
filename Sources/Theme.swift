import UIKit

enum Theme {
    static let orange = UIColor(red: 1.0, green: 0.40, blue: 0.14, alpha: 1)
    static let pink = UIColor(red: 1.0, green: 0.76, blue: 0.87, alpha: 1)
    static let cream = UIColor(red: 1.0, green: 0.96, blue: 0.90, alpha: 1)
    static let black = UIColor(red: 0.10, green: 0.05, blue: 0.04, alpha: 1)

    static func font(_ size: CGFloat, _ weight: UIFont.Weight) -> UIFont {
        let base = UIFont.systemFont(ofSize: size, weight: weight)
        guard let d = base.fontDescriptor.withDesign(.rounded) else { return base }
        return UIFont(descriptor: d, size: size)
    }

    /// Heart centred on zero, about 2r wide.
    static func heart(_ r: CGFloat) -> UIBezierPath {
        let p = UIBezierPath()
        p.move(to: CGPoint(x: 0, y: r * 0.95))
        p.addCurve(to: CGPoint(x: -r, y: -r * 0.25), controlPoint1: CGPoint(x: -r * 0.35, y: r * 0.65), controlPoint2: CGPoint(x: -r, y: r * 0.3))
        p.addCurve(to: CGPoint(x: 0, y: -r * 0.45), controlPoint1: CGPoint(x: -r, y: -r * 0.95), controlPoint2: CGPoint(x: -r * 0.25, y: -r * 1.05))
        p.addCurve(to: CGPoint(x: r, y: -r * 0.25), controlPoint1: CGPoint(x: r * 0.25, y: -r * 1.05), controlPoint2: CGPoint(x: r, y: -r * 0.95))
        p.addCurve(to: CGPoint(x: 0, y: r * 0.95), controlPoint1: CGPoint(x: r, y: r * 0.3), controlPoint2: CGPoint(x: r * 0.35, y: r * 0.65))
        p.close()
        return p
    }

    static func outline(_ v: UIView, radius: CGFloat) {
        v.layer.cornerRadius = radius
        v.layer.borderWidth = 2
        v.layer.borderColor = black.cgColor
    }
}

/// Every word the app says while you shoot.
enum Copy {
    static let cold = "keep looking"
    static let warm = "warming up"
    static let close = "so close"
    static let ready = "that's the one"
    static let prompts = [
        "a lamp in a shop window", "the view from a train", "a friend looking away",
        "a full magazine shelf", "a sweet treat, up close", "street lights at dusk",
        "flowers at night", "an empty platform", "a glowing sign"
    ]
}

/// Ribbon bow sticker, drawn in code.
final class BowView: UIView {
    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isUserInteractionEnabled = false
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func draw(_ rect: CGRect) {
        let box = bounds.insetBy(dx: 2, dy: 2)
        Theme.pink.setFill()
        Theme.black.setStroke()
        for side in [CGFloat(-1), CGFloat(1)] {
            func s(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
                CGPoint(x: box.midX + side * x * box.width, y: box.minY + y * box.height)
            }
            let tail = UIBezierPath()
            tail.move(to: s(0.03, 0.42))
            tail.addQuadCurve(to: s(0.32, 0.95), controlPoint: s(0.10, 0.75))
            tail.addLine(to: s(0.14, 0.92))
            tail.addQuadCurve(to: s(0, 0.46), controlPoint: s(0.02, 0.70))
            tail.close()
            let loop = UIBezierPath()
            loop.move(to: s(0.02, 0.36))
            loop.addCurve(to: s(0.47, 0.24), controlPoint1: s(0.12, 0.08), controlPoint2: s(0.42, -0.06))
            loop.addCurve(to: s(0.02, 0.46), controlPoint1: s(0.50, 0.62), controlPoint2: s(0.22, 0.68))
            loop.close()
            for p in [tail, loop] {
                p.lineWidth = 2
                p.lineJoinStyle = .round
                p.fill()
                p.stroke()
            }
        }
        let knot = UIBezierPath(roundedRect: CGRect(x: box.midX - box.width * 0.08, y: box.minY + box.height * 0.28,
                                                    width: box.width * 0.16, height: box.height * 0.24), cornerRadius: 4)
        knot.lineWidth = 2
        knot.fill()
        knot.stroke()
    }
}
