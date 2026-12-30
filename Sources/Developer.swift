import UIKit
import Photos
import CoreImage

/// Turns a photo plus a look into a finished JPEG, and saves it.
enum Developer {
    static let stampColor = UIColor(red: 1, green: 0.62, blue: 0.25, alpha: 1)

    static func open(_ data: Data, longest: CGFloat) -> CIImage? {
        guard let img = CIImage(data: data, options: [.applyOrientationProperty: true]) else { return nil }
        let k = min(1, longest / max(img.extent.width, img.extent.height))
        guard k < 1 else { return img }
        let size = CGRect(x: 0, y: 0, width: floor(img.extent.width * k), height: floor(img.extent.height * k))
        return img.clampedToExtent()
            .applyingFilter("CILanczosScaleTransform", parameters: ["inputScale": k, "inputAspectRatio": 1.0])
            .cropped(to: size)
    }

    static func render(_ source: CIImage, look: Look, angle: CGFloat = 0, dated: Bool = false, taken: Date = Date()) -> UIImage? {
        var img = source
        if abs(angle) > 0.05 {
            img = img.applyingFilter("CIStraightenFilter", parameters: ["inputAngle": angle * .pi / 180])
            img = img.cropped(to: img.extent.insetBy(dx: 1, dy: 1).integral)
        }
        let out = look.apply(to: img)
        // Phones refuse graphics work from apps in the background, so use the processor there.
        var away = false
        if Thread.isMainThread {
            away = UIApplication.shared.applicationState == .background
        } else {
            DispatchQueue.main.sync { away = UIApplication.shared.applicationState == .background }
        }
        let ctx = away ? CIContext(options: Look.options.merging([.useSoftwareRenderer: true]) { $1 }) : Look.context
        guard let cg = ctx.createCGImage(out, from: out.extent, format: .RGBA8,
                                         colorSpace: CGColorSpace(name: CGColorSpace.sRGB)) else { return nil }
        return dated ? stamped(cg, taken) : UIImage(cgImage: cg)
    }

    /// False when saving would only ask or fail.
    static var maySave: Bool {
        if #available(iOS 14, *) {
            let s = PHPhotoLibrary.authorizationStatus(for: .addOnly)
            return s == .authorized || s == .limited
        }
        return PHPhotoLibrary.authorizationStatus() == .authorized
    }

    static func save(_ jpg: Data, taken: Date = Date(), done: @escaping (_ error: String?) -> Void) {
        let write: (Bool) -> Void = { allowed in
            guard allowed else {
                done("Photos is turned off")
                return
            }
            PHPhotoLibrary.shared().performChanges({
                let new = PHAssetCreationRequest.forAsset()
                new.creationDate = taken
                new.addResource(with: .photo, data: jpg, options: nil)
            }, completionHandler: { ok, _ in done(ok ? nil : "Your iPhone may be full") })
        }
        if #available(iOS 14, *) {
            PHPhotoLibrary.requestAuthorization(for: .addOnly) { write($0 == .authorized || $0 == .limited) }
        } else {
            PHPhotoLibrary.requestAuthorization { write($0 == .authorized) }
        }
    }

    static func stampText(_ day: Date = Date()) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "''yy MM dd"
        return f.string(from: day)
    }

    private static func stamped(_ cg: CGImage, _ day: Date) -> UIImage {
        let size = CGSize(width: cg.width, height: cg.height)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            UIImage(cgImage: cg).draw(in: CGRect(origin: .zero, size: size))
            let glow = NSShadow()
            glow.shadowColor = UIColor(red: 1, green: 0.3, blue: 0.1, alpha: 0.9)
            glow.shadowBlurRadius = size.width * 0.012
            let text = NSAttributedString(string: stampText(day), attributes: [
                .font: UIFont.monospacedDigitSystemFont(ofSize: size.width * 0.04, weight: .semibold),
                .foregroundColor: stampColor, .shadow: glow
            ])
            let t = text.size()
            text.draw(at: CGPoint(x: size.width * 0.95 - t.width, y: size.height * 0.95 - t.height))
        }
    }
}
