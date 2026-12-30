import UIKit

enum Theme {
    /// The one tint: ice. For what is switched on.
    static let accent = UIColor(red: 0.66, green: 0.88, blue: 1.0, alpha: 1)
    /// Take the photo now: icy white.
    static let good = UIColor(red: 0.94, green: 0.98, blue: 1.0, alpha: 1)
    static let quiet = UIColor.white.withAlphaComponent(0.62)
    static let panel = UIColor(white: 0.16, alpha: 1)
    static let name = "burgerbooth"

    /// The lettering of the logo and of the one guide sentence.
    static func font(_ size: CGFloat) -> UIFont {
        return UIFont(name: "Redaction20-Bold", size: size) ?? .systemFont(ofSize: size, weight: .semibold)
    }
}
