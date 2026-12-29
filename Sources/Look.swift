import CoreImage
import CoreGraphics

/// The haze look. All values run 0...1. Works in display (gamma) space, so use Look.context.
struct Look {
    let name: String
    var haze, glow, streak, soft, cool, fade, grain: CGFloat

    static let all: [Look] = [
        Look(name: "shop", haze: 0.35, glow: 0.65, streak: 0.35, soft: 0.35, cool: 0.20, fade: 0.20, grain: 0.20),
        Look(name: "dusk", haze: 0.45, glow: 0.40, streak: 0.20, soft: 0.35, cool: 0.65, fade: 0.30, grain: 0.30),
        Look(name: "train", haze: 0.60, glow: 0.55, streak: 0.15, soft: 0.45, cool: 0.35, fade: 0.35, grain: 0.25),
        Look(name: "sweet", haze: 0.35, glow: 0.55, streak: 0.20, soft: 0.40, cool: 0.00, fade: 0.30, grain: 0.15),
        Look(name: "mag", haze: 0.45, glow: 0.50, streak: 0.20, soft: 0.40, cool: 0.10, fade: 0.40, grain: 0.20)
    ]

    static let options: [CIContextOption: Any] = [
        .workingColorSpace: NSNull(), .cacheIntermediates: false
    ]
    static let context = CIContext(options: options)

    func scaled(_ s: CGFloat) -> Look {
        Look(name: name, haze: haze * s, glow: glow * s, streak: streak * s, soft: soft * s,
             cool: cool * s, fade: fade * s, grain: grain * s)
    }

    func apply(to source: CIImage) -> CIImage {
        let base = source.transformed(by: CGAffineTransform(translationX: -source.extent.minX, y: -source.extent.minY))
        let rect = base.extent
        guard rect.width > 1, rect.height > 1, !rect.isInfinite else { return source }
        let w = rect.width

        // Soft detail
        var img = base
        if soft > 0.01 {
            let blurred = base.clampedToExtent()
                .applyingFilter("CIGaussianBlur", parameters: ["inputRadius": soft * w * 0.005])
                .cropped(to: rect)
            img = Look.mix(base, blurred, min(1, 0.35 + soft))
        }

        // Faded colour and cool tone
        let dim: CGFloat = 1 - 0.07 * fade
        let slope: CGFloat = (1 - 0.25 * fade) * dim
        let lift: CGFloat = 0.125 * fade * dim + 0.05 * fade
        let saturation: CGFloat = 1 - 0.38 * fade - 0.1 * haze
        img = img.applyingFilter("CIColorControls", parameters: [
            "inputSaturation": saturation, "inputContrast": 1.0, "inputBrightness": 0.0
        ])
        img = Look.linear(img, r: slope * (1 - 0.12 * cool), g: slope * (1 - 0.02 * cool), b: slope * (1 + 0.16 * cool),
                          bias: (lift, lift, lift + 0.024 * cool)).cropped(to: rect)

        // Glow is built from a small copy, which keeps older phones fast
        let small = min(1, 260 / w)
        let tiny = img.transformed(by: CGAffineTransform(scaleX: small, y: small), highQualityDownsample: true)
        let tinyRect = CGRect(x: 0, y: 0, width: floor(rect.width * small), height: floor(rect.height * small))
        let k: CGFloat = 1 / 0.28
        let lights = Look.linear(tiny.cropped(to: tinyRect), r: k, g: k, b: k, bias: (-0.66 * k, -0.66 * k, -0.66 * k))
            .cropped(to: tinyRect)

        func grown(_ i: CIImage) -> CIImage {
            i.cropped(to: tinyRect)
                .clampedToExtent()
                .transformed(by: CGAffineTransform(scaleX: 1 / small, y: 1 / small))
                .cropped(to: rect)
        }
        func blur(_ i: CIImage, _ r: CGFloat) -> CIImage {
            i.clampedToExtent().applyingFilter("CIGaussianBlur", parameters: ["inputRadius": r])
        }

        let veil = grown(blur(tiny.cropped(to: tinyRect), 14))
        let near = grown(blur(lights, 3))
        let far = grown(blur(lights, 15))
        let line = grown(lights.clampedToExtent().applyingFilter("CIMotionBlur", parameters: [
            "inputRadius": 22.0, "inputAngle": 1.95
        ]))
        img = Look.screen(img, veil, 0.42 * haze)
        img = Look.screen(img, near, 0.8 * glow)
        img = Look.screen(img, far, 1.0 * glow)
        img = Look.screen(img, line, 0.9 * streak)

        if grain > 0.01, let noise = CIFilter(name: "CIRandomGenerator")?.outputImage {
            let z = max(1, w / 800)
            let a: CGFloat = 0.45 * grain
            let mid: CGFloat = 0.5 - a / 2
            let v = CIVector(x: a, y: 0, z: 0, w: 0)
            let mono = noise.transformed(by: CGAffineTransform(scaleX: z, y: z)).cropped(to: rect)
                .settingAlphaOne(in: rect)
                .applyingFilter("CIColorMatrix", parameters: [
                    "inputRVector": v, "inputGVector": v, "inputBVector": v,
                    "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 0),
                    "inputBiasVector": CIVector(x: mid, y: mid, z: mid, w: 1)
                ])
            img = mono.applyingFilter("CISoftLightBlendMode", parameters: ["inputBackgroundImage": img])
        }
        return img.cropped(to: rect)
    }

    private static func mix(_ a: CIImage, _ b: CIImage, _ t: CGFloat) -> CIImage {
        a.applyingFilter("CIDissolveTransition", parameters: ["inputTargetImage": b, "inputTime": t])
    }

    private static func screen(_ under: CIImage, _ over: CIImage, _ amount: CGFloat) -> CIImage {
        guard amount > 0.005 else { return under }
        return linear(over, r: amount, g: amount, b: amount, bias: (0, 0, 0))
            .applyingFilter("CIScreenBlendMode", parameters: ["inputBackgroundImage": under])
    }

    private static func linear(_ i: CIImage, r: CGFloat, g: CGFloat, b: CGFloat,
                               bias: (CGFloat, CGFloat, CGFloat)) -> CIImage {
        i.applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": CIVector(x: r, y: 0, z: 0, w: 0),
            "inputGVector": CIVector(x: 0, y: g, z: 0, w: 0),
            "inputBVector": CIVector(x: 0, y: 0, z: b, w: 0),
            "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 1),
            "inputBiasVector": CIVector(x: bias.0, y: bias.1, z: bias.2, w: 0)
        ]).applyingFilter("CIColorClamp", parameters: [
            "inputMinComponents": CIVector(x: 0, y: 0, z: 0, w: 0),
            "inputMaxComponents": CIVector(x: 1, y: 1, z: 1, w: 1)
        ])
    }
}
