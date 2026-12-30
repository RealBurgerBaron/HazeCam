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
    /// 1 keeps the colour strength, below 1 mutes it.
    var color: CGFloat = 1
    /// Redder above 0, greener below. White and black stay clean.
    var tint: CGFloat = 0

    static let all: [Look] = [
        Look(name: "Night lights", haze: 0.26, glow: 0.52, streak: 0.36, soft: 0.14, cool: -0.05, fade: 0.10, grain: 0.02, color: 1.08),
        Look(name: "Low light", haze: 0.05, glow: 0.12, streak: 0.05, soft: 0.12, cool: -0.24, fade: 0.17, grain: 0.03, light: -0.18, falloff: 0.08, color: 0.84, tint: -0.22),
        Look(name: "Hazy", haze: 0.85, glow: 0.40, streak: 0.06, soft: 0.28, cool: 0.0, fade: 0.36, grain: 0.02, light: 0.06, color: 0.76, tint: 0.05),
        Look(name: "Warm light", haze: 0.18, glow: 0.36, streak: 0.14, soft: 0.12, cool: -0.44, fade: 0.28, grain: 0.02, tint: 0.35),
        Look(name: "Old phone", haze: 0.20, glow: 0.12, streak: 0.04, soft: 0.10, cool: -0.10, fade: 0.88, grain: 0.06, color: 0.86, tint: 0.30),
        Look(name: "Flash", haze: 0.08, glow: 0.18, streak: 0.05, soft: 0.08, cool: -0.08, fade: 0.40, grain: 0.02, contrast: 0.10, falloff: 0.12, flash: true, color: 0.95, tint: 0.05),
        Look(name: "Black & white", haze: 0.10, glow: 0.22, streak: 0.05, soft: 0.10, cool: 0.05, fade: 0.14, grain: 0.22, contrast: 0.40, falloff: 0.28, mono: true, flash: true),
        Look(name: "Foggy flash", haze: 1.0, glow: 0.36, streak: 0.55, soft: 0.20, cool: 0.52, fade: 1.0, grain: 0.02, light: 0.08, contrast: -0.12, falloff: 0.08, flash: true, color: 1.25, tint: -0.10),
        Look(name: "Dark", haze: 0.10, glow: 0.10, streak: 0.03, soft: 0.04, cool: 0.16, fade: 0.06, grain: 0.02, light: -0.62, falloff: 0.18, color: 0.95, tint: -0.15),
        Look(name: "Cold blue", haze: 0.10, glow: 0.18, streak: 0.10, soft: 0.12, cool: 0.46, fade: 0.14, grain: 0.02, light: 0.06, color: 0.90, tint: -0.15),
        Look(name: "No filter", haze: 0, glow: 0, streak: 0, soft: 0, cool: 0, fade: 0, grain: 0)
    ]

    /// Places in `all`, in the order to show them: no filter first.
    static var order: [Int] { [all.count - 1] + Array(0..<all.count - 1) }

    /// True when nothing is changed.
    private var plain: Bool {
        !mono && color == 1 && [tint, haze, glow, streak, soft, cool, fade, grain, light, contrast, falloff].allSatisfy { abs($0) < 0.001 }
    }

    static let options: [CIContextOption: Any] = [
        .workingColorSpace: NSNull(), .cacheIntermediates: false
    ]
    static let context = CIContext(options: options)

    func scaled(_ s: CGFloat) -> Look {
        Look(name: name, haze: haze * s, glow: glow * s, streak: streak * s, soft: soft * s,
             cool: cool * s, fade: fade * s, grain: grain * s, light: light,
             contrast: contrast * s, falloff: falloff * s, mono: mono, flash: flash, color: 1 + (color - 1) * s, tint: tint * s)
    }

    /// What a look does and when to use it, in plain words.
    static func about(_ name: String) -> String {
        switch name {
        case "No filter": return "Just the photo, nothing added"
        case "Night lights": return "Lights glow. For shops and signs"
        case "Low light": return "Dim and quiet. For evenings"
        case "Hazy": return "Soft and blurry. For windows"
        case "Warm light": return "Golden light. For food and lamps"
        case "Old phone": return "Washed out, like an old print"
        case "Flash": return "Bright flash, dark background"
        case "Black & white": return "Flash in black and white"
        case "Foggy flash": return "Flash with milky fog"
        case "Dark": return "Deep shadows. For nature views"
        case "Cold blue": return "Cold and pale. For daytime"
        default: return ""
        }
    }

    func apply(to source: CIImage) -> CIImage {
        let placed = source.transformed(by: CGAffineTransform(translationX: -source.extent.minX, y: -source.extent.minY))
        let rect = placed.extent
        guard rect.width > 1, rect.height > 1, !rect.isInfinite else { return source }
        if plain { return placed }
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
        let saturation: CGFloat = mono ? 0 : (1 - 0.25 * fade - 0.08 * haze) * color
        img = img.applyingFilter("CIColorControls", parameters: [
            "inputSaturation": saturation, "inputContrast": 1 + 0.4 * contrast, "inputBrightness": 0.0
        ])
        let pull: CGFloat = 0.06 * haze
        let lift: CGFloat = 0.13 * fade
        func curve(_ blue: CGFloat, _ red: CGFloat, _ base: CGFloat) -> CIVector {
            let k: CGFloat = 1 / (1 - pull)
            let s: CGFloat = 1 - lift
            let t: CGFloat = blue * cool + red * tint
            let kp: CGFloat = k * pull
            let c0: CGFloat = base - s * kp * (1 + t * (1 + kp))
            let c1: CGFloat = s * k * (1 + t * (1 + 2 * kp))
            let c2: CGFloat = -s * t * k * k
            return CIVector(x: c0, y: c1, z: c2, w: 0)
        }
        img = Look.clamp(img.applyingFilter("CIColorPolynomial", parameters: [
            "inputRedCoefficients": curve(-0.22, 0.16, lift),
            "inputGreenCoefficients": curve(-0.02, -0.08, lift),
            "inputBlueCoefficients": curve(0.28, 0, lift + 0.06 * cool),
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
