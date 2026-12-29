import CoreImage
import CoreGraphics

/// The haze look. Values run 0...1; cool may go below 0 for a warm tint. Works in display (gamma) space, so use Look.context.
struct Look {
    let name: String
    var haze, glow, streak, soft, cool, fade, grain: CGFloat
    /// Brighter above 0, darker below.
    var light: CGFloat = 0
    var contrast: CGFloat = 0
    /// Darkens the corners, as phone flash does.
    var falloff: CGFloat = 0
    var mono = false
    var flash = false

    static let all: [Look] = [
        Look(name: "Night", haze: 0.24, glow: 0.60, streak: 0.24, soft: 0.28, cool: -0.03, fade: 0.17, grain: 0.05),
        Look(name: "Dusk", haze: 0.34, glow: 0.42, streak: 0.12, soft: 0.22, cool: 0.04, fade: 0.24, grain: 0.06),
        Look(name: "Window", haze: 0.55, glow: 0.55, streak: 0.16, soft: 0.28, cool: 0.12, fade: 0.26, grain: 0.06),
        Look(name: "Warm", haze: 0.32, glow: 0.55, streak: 0.18, soft: 0.26, cool: -0.10, fade: 0.18, grain: 0.08),
        Look(name: "Faded", haze: 0.45, glow: 0.36, streak: 0.10, soft: 0.24, cool: 0.04, fade: 0.55, grain: 0.06),
        Look(name: "Flash", haze: 0.10, glow: 0.26, streak: 0.05, soft: 0.22, cool: 0.0, fade: 0.20, grain: 0.05, contrast: 0.16, falloff: 0.22, flash: true),
        Look(name: "Mono", haze: 0.10, glow: 0.28, streak: 0.05, soft: 0.12, cool: 0.05, fade: 0.06, grain: 0.30, contrast: 0.46, falloff: 0.40, mono: true, flash: true),
        Look(name: "Mist", haze: 0.95, glow: 0.45, streak: 0.50, soft: 0.30, cool: 0.36, fade: 0.85, grain: 0.04, flash: true),
        Look(name: "Deep", haze: 0.04, glow: 0.10, streak: 0.03, soft: 0.06, cool: 0.16, fade: 0.14, grain: 0.03, light: -0.40, falloff: 0.14)
    ]

    static let options: [CIContextOption: Any] = [
        .workingColorSpace: NSNull(), .cacheIntermediates: false
    ]
    static let context = CIContext(options: options)

    func scaled(_ s: CGFloat) -> Look {
        Look(name: name, haze: haze * s, glow: glow * s, streak: streak * s, soft: soft * s,
             cool: cool * s, fade: fade * s, grain: grain * s, light: light,
             contrast: contrast * s, falloff: falloff * s, mono: mono, flash: flash)
    }

    func apply(to source: CIImage) -> CIImage {
        let placed = source.transformed(by: CGAffineTransform(translationX: -source.extent.minX, y: -source.extent.minY))
        let rect = placed.extent
        guard rect.width > 1, rect.height > 1, !rect.isInfinite else { return source }
        let w = rect.width

        // Brightness, then soft detail
        var base = placed
        if abs(light) > 0.01 {
            base = base.applyingFilter("CIGammaAdjust", parameters: ["inputPower": pow(2, -light)]).cropped(to: rect)
        }
        var img = base
        if soft > 0.01 {
            let blurred = base.clampedToExtent()
                .applyingFilter("CIGaussianBlur", parameters: ["inputRadius": soft * w * 0.005])
                .cropped(to: rect)
            img = Look.mix(base, blurred, min(1, 0.35 + soft))
        }

        // Muted colour, a slight contrast pull, and a tint that leaves white alone
        let saturation: CGFloat = mono ? 0 : 1 - 0.25 * fade - 0.08 * haze
        img = img.applyingFilter("CIColorControls", parameters: [
            "inputSaturation": saturation, "inputContrast": 1 + 0.4 * contrast, "inputBrightness": 0.0
        ])
        let pull: CGFloat = 0.06 * haze
        let lift: CGFloat = 0.13 * fade
        func curve(_ tint: CGFloat, _ base: CGFloat) -> CIVector {
            let k: CGFloat = 1 / (1 - pull)
            let s: CGFloat = 1 - lift
            let t: CGFloat = tint * cool
            let kp: CGFloat = k * pull
            let c0: CGFloat = base - s * kp * (1 + t * (1 + kp))
            let c1: CGFloat = s * k * (1 + t * (1 + 2 * kp))
            let c2: CGFloat = -s * t * k * k
            return CIVector(x: c0, y: c1, z: c2, w: 0)
        }
        img = Look.clamp(img.applyingFilter("CIColorPolynomial", parameters: [
            "inputRedCoefficients": curve(-0.22, lift),
            "inputGreenCoefficients": curve(-0.02, lift),
            "inputBlueCoefficients": curve(0.28, lift + 0.06 * cool),
            "inputAlphaCoefficients": CIVector(x: 0, y: 1, z: 0, w: 0)
        ])).cropped(to: rect)

        if falloff > 0.01, let shade = CIFilter(name: "CIRadialGradient", parameters: [
            "inputCenter": CIVector(x: rect.midX, y: rect.midY + rect.height * 0.06),
            "inputRadius0": 0.28 * rect.height, "inputRadius1": 0.72 * rect.height,
            "inputColor0": CIColor(red: 1, green: 1, blue: 1),
            "inputColor1": CIColor(red: 1 - 0.85 * falloff, green: 1 - 0.85 * falloff, blue: 1 - 0.85 * falloff)
        ])?.outputImage {
            img = shade.cropped(to: rect).applyingFilter("CIMultiplyBlendMode", parameters: ["inputBackgroundImage": img])
        }

        // Glow is built from a small copy, which keeps older phones fast
        let small = min(1, 260 / w)
        let shrink = CGAffineTransform(scaleX: small, y: small)
        let tinyRect = CGRect(x: 0, y: 0, width: floor(rect.width * small), height: floor(rect.height * small))
        let tiny = img.transformed(by: shrink, highQualityDownsample: true).cropped(to: tinyRect)
        let k: CGFloat = 5
        let lights = Look.linear(img, r: k, g: k, b: k, bias: (-0.8 * k, -0.8 * k, -0.8 * k)).cropped(to: rect)
            .transformed(by: shrink, highQualityDownsample: true).cropped(to: tinyRect)

        func grown(_ i: CIImage) -> CIImage {
            i.cropped(to: tinyRect)
                .clampedToExtent()
                .transformed(by: CGAffineTransform(scaleX: 1 / small, y: 1 / small))
                .cropped(to: rect)
        }
        func blur(_ i: CIImage, _ r: CGFloat) -> CIImage {
            i.clampedToExtent().applyingFilter("CIGaussianBlur", parameters: ["inputRadius": r])
        }
        let line = lights.clampedToExtent().applyingFilter("CIMotionBlur", parameters: [
            "inputRadius": 18.0, "inputAngle": 1.75
        ])
        img = Look.screen(img, grown(blur(tiny, 14)), 0.3 * haze)
        img = Look.screen(img, grown(blur(lights, 1.3)), 2.2 * glow)
        img = Look.screen(img, grown(blur(lights, 4)), 2.2 * glow)
        img = Look.screen(img, grown(blur(lights, 11)), 1.1 * glow)
        img = Look.screen(img, grown(line), 1.5 * streak)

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
        clamp(i.applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": CIVector(x: r, y: 0, z: 0, w: 0),
            "inputGVector": CIVector(x: 0, y: g, z: 0, w: 0),
            "inputBVector": CIVector(x: 0, y: 0, z: b, w: 0),
            "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 1),
            "inputBiasVector": CIVector(x: bias.0, y: bias.1, z: bias.2, w: 0)
        ]))
    }

    private static func clamp(_ i: CIImage) -> CIImage {
        i.applyingFilter("CIColorClamp", parameters: [
            "inputMinComponents": CIVector(x: 0, y: 0, z: 0, w: 0),
            "inputMaxComponents": CIVector(x: 1, y: 1, z: 1, w: 1)
        ])
    }
}
