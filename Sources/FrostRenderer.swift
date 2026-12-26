import AppKit
import CoreGraphics

struct SplitMix64 {
    private var state: UInt64

    init(seed: UInt64) {
        self.state = seed == 0 ? 0x9E3779B97F4A7C15 : seed
    }

    mutating func nextUInt64() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }

    mutating func nextDouble() -> Double {
        Double(nextUInt64() >> 11) * (1.0 / Double(1 << 53))
    }

    mutating func range(_ lo: CGFloat, _ hi: CGFloat) -> CGFloat {
        lo + CGFloat(nextDouble()) * (hi - lo)
    }
}

/// Pre-renders Retina GPU sprite & atmospheric textures for FrostVeil's modular B + D + S4 visual language:
/// 1. Pure frosted-glass symmetric corner cold haze (zero lines, zero cracks)
/// 2. Delicate 6-point rotating hexagonal crystal sprite (Scheme D hero crystals)
/// 3. Soft feathered semi-elliptical snow pillow sprite (Scheme S4 living snow drift)
final class FrostRenderer {
    /// Scheme B: Pure radial cold-air frosted glass corner haze (anchored at bottom-right).
    static func renderCornerHaze(size: CGSize, scale: CGFloat, isDark: Bool) -> CGImage? {
        let pxW = max(1, Int(ceil(size.width * scale)))
        let pxH = max(1, Int(ceil(size.height * scale)))
        let cs = CGColorSpaceCreateDeviceRGB()

        guard let ctx = CGContext(
            data: nil,
            width: pxW,
            height: pxH,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        ctx.scaleBy(x: scale, y: scale)
        ctx.setAllowsAntialiasing(true)

        let origin = CGPoint(x: size.width, y: 0)
        let radius = min(size.width, size.height) * 0.96

        if let grad = CGGradient(
            colorsSpace: cs,
            colors: isDark
                ? [
                    CGColor(red: 0.86, green: 0.93, blue: 1.00, alpha: 0.22),
                    CGColor(red: 0.78, green: 0.89, blue: 1.00, alpha: 0.08),
                    CGColor(red: 0.78, green: 0.89, blue: 1.00, alpha: 0.00),
                ] as CFArray
                : [
                    CGColor(red: 0.58, green: 0.78, blue: 0.99, alpha: 0.26),
                    CGColor(red: 0.69, green: 0.84, blue: 0.99, alpha: 0.09),
                    CGColor(red: 0.69, green: 0.84, blue: 0.99, alpha: 0.00),
                ] as CFArray,
            locations: [0.0, 0.48, 1.0]
        ) {
            ctx.drawRadialGradient(
                grad,
                startCenter: origin,
                startRadius: 0,
                endCenter: origin,
                endRadius: radius,
                options: []
            )
        }

        return ctx.makeImage()
    }

    /// Scheme D: Delicate 6-point hexagonal crystal snowflake sprite for occasional slow-spinning snowfall.
    static func renderCrystalSprite(ptSize: CGFloat, scale: CGFloat, isDark: Bool) -> CGImage? {
        let px = max(8, Int(ceil(ptSize * scale)))
        let cs = CGColorSpaceCreateDeviceRGB()

        guard let ctx = CGContext(
            data: nil,
            width: px,
            height: px,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        ctx.scaleBy(x: scale, y: scale)
        ctx.setAllowsAntialiasing(true)
        ctx.setShouldAntialias(true)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)

        let center = CGPoint(x: ptSize * 0.5, y: ptSize * 0.5)
        let radius = ptSize * 0.40
        let rgb: (CGFloat, CGFloat, CGFloat) = isDark
            ? (0.91, 0.96, 1.00)
            : (0.46, 0.68, 0.93)

        // Subtle luminous halo behind crystal arms so it floats gracefully on both light & dark apps
        if let halo = CGGradient(
            colorsSpace: cs,
            colors: [
                CGColor(red: 1, green: 1, blue: 1, alpha: isDark ? 0.20 : 0.30),
                CGColor(red: rgb.0, green: rgb.1, blue: rgb.2, alpha: 0.0),
            ] as CFArray,
            locations: [0.0, 1.0]
        ) {
            ctx.drawRadialGradient(halo, startCenter: center, startRadius: 0, endCenter: center, endRadius: radius * 1.15, options: [])
        }

        func strokeArms() {
            for i in 0..<6 {
                let a = CGFloat(i) * (.pi / 3.0)
                let tip = CGPoint(x: center.x + cos(a) * radius, y: center.y + sin(a) * radius)
                ctx.beginPath()
                ctx.move(to: center)
                ctx.addLine(to: tip)
                ctx.strokePath()

                // Two pairs of refined crystalline chevrons along each arm
                for (pos, frac) in [(0.52, 0.32), (0.76, 0.20)] as [(CGFloat, CGFloat)] {
                    let anchor = CGPoint(x: center.x + cos(a) * radius * pos, y: center.y + sin(a) * radius * pos)
                    let bLen = radius * frac
                    for sign in [-1.0, 1.0] as [CGFloat] {
                        let ba = a + sign * (.pi / 3.0)
                        ctx.beginPath()
                        ctx.move(to: anchor)
                        ctx.addLine(to: CGPoint(x: anchor.x + cos(ba) * bLen, y: anchor.y + sin(ba) * bLen))
                        ctx.strokePath()
                    }
                }
            }
        }

        // Soft outer glaze
        ctx.setStrokeColor(red: 1, green: 1, blue: 1, alpha: isDark ? 0.30 : 0.48)
        ctx.setLineWidth(1.5)
        strokeArms()

        // Crisp crystalline core
        ctx.setStrokeColor(red: rgb.0, green: rgb.1, blue: rgb.2, alpha: 0.92)
        ctx.setLineWidth(0.75)
        strokeArms()

        // Delicate center hexagon jewel dot
        ctx.setFillColor(red: 1, green: 1, blue: 1, alpha: 0.85)
        ctx.fillEllipse(in: CGRect(x: center.x - 1.1, y: center.y - 1.1, width: 2.2, height: 2.2))

        return ctx.makeImage()
    }

    /// Scheme S4: Feathered soft semi-elliptical snow pillow texture (bottom-aligned)
    /// scaled and animated on the GPU to create organic living snow accumulation & melting.
    static func renderLivingSnowPillow(size: CGSize, scale: CGFloat, isDark: Bool) -> CGImage? {
        let pxW = max(8, Int(ceil(size.width * scale)))
        let pxH = max(8, Int(ceil(size.height * scale)))
        let cs = CGColorSpaceCreateDeviceRGB()

        guard let ctx = CGContext(
            data: nil,
            width: pxW,
            height: pxH,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        ctx.scaleBy(x: scale, y: scale)
        ctx.setAllowsAntialiasing(true)

        // Draw an elliptical radial gradient centered on the bottom edge (size.width / 2, 0)
        // in CoreGraphics coordinates (y=0 is bottom).
        ctx.saveGState()
        let rx = size.width * 0.5
        let ry = size.height * 0.96
        ctx.translateBy(x: rx, y: 0)
        ctx.scaleBy(x: 1.0, y: ry / max(1, rx))

        if let grad = CGGradient(
            colorsSpace: cs,
            colors: isDark
                ? [
                    CGColor(red: 0.95, green: 0.98, blue: 1.00, alpha: 0.62),
                    CGColor(red: 0.84, green: 0.92, blue: 1.00, alpha: 0.38),
                    CGColor(red: 0.78, green: 0.88, blue: 1.00, alpha: 0.12),
                    CGColor(red: 0.78, green: 0.88, blue: 1.00, alpha: 0.00),
                ] as CFArray
                : [
                    CGColor(red: 0.66, green: 0.82, blue: 0.99, alpha: 0.64),
                    CGColor(red: 0.78, green: 0.89, blue: 1.00, alpha: 0.44),
                    CGColor(red: 0.88, green: 0.94, blue: 1.00, alpha: 0.16),
                    CGColor(red: 0.88, green: 0.94, blue: 1.00, alpha: 0.00),
                ] as CFArray,
            locations: [0.0, 0.42, 0.76, 1.0]
        ) {
            ctx.drawRadialGradient(
                grad,
                startCenter: .zero,
                startRadius: 0,
                endCenter: .zero,
                endRadius: rx,
                options: []
            )
        }
        ctx.restoreGState()

        // Add 3–4 whisper-soft snowy highlight motes nestled inside the pillow for tactile powder warmth
        let cx = size.width * 0.5
        let motes: [(CGFloat, CGFloat, CGFloat, CGFloat)] = [
            (-0.18, 0.28, 1.1, 0.42),
            (0.06, 0.36, 1.3, 0.48),
            (0.24, 0.22, 0.95, 0.35),
        ]
        for (dx, dy, r, a) in motes {
            let x = cx + dx * size.width * 0.5
            let y = dy * size.height
            ctx.setFillColor(red: 1, green: 1, blue: 1, alpha: isDark ? a * 0.7 : a)
            ctx.fillEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
        }

        return ctx.makeImage()
    }
}
