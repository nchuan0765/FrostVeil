import AppKit
import CoreGraphics
import SwiftUI

// MARK: - 2.5x Retina Pre-Rendered Photorealistic V5 Hardware Sprite Library

final class V5SpriteLibrary {
    static let shared = V5SpriteLibrary()

    struct LitSlotSlices {
        let top: NSImage  // 72x38 (real under-cap shadow pocket + emerging soft luminous core)
        let mid: NSImage  // 72x60 (seamless stretchable middle lit channel)
        let bot: NSImage  // 72x50 (real soft bottom fade + lit rounded ceramic bowl)
        let full: NSImage // 72x148 (bottom-anchored reveal at low volumes)
    }

    private var cache: [String: NSImage] = [:]
    private var litSlotCache: [String: LitSlotSlices] = [:]
    private var stitchedSlotCache: [String: (height: Int, image: NSImage)] = [:]
    private var lastLoadedThemeIsDark: Bool? = nil

    private init() {}

    func evictUnusedThemeIfNeeded(isDark: Bool) {
        if let prev = lastLoadedThemeIsDark, prev != isDark {
            let staleSuffix = prev ? "_dark" : "_light"
            cache = cache.filter { !$0.key.hasSuffix(staleSuffix) }
            litSlotCache = litSlotCache.filter { !$0.key.hasSuffix(staleSuffix) }
            stitchedSlotCache = stitchedSlotCache.filter { !$0.key.hasSuffix(staleSuffix) }
        }
        lastLoadedThemeIsDark = isDark
    }

    func image(named name: String) -> NSImage? {
        if let cached = cache[name] {
            return cached
        }
        guard let url = Bundle.main.url(forResource: name, withExtension: "png", subdirectory: "HardwareUI"),
              let img = NSImage(contentsOf: url) else {
            return nil
        }
        cache[name] = img
        return img
    }

    func chassis(isDark: Bool) -> NSImage? {
        evictUnusedThemeIfNeeded(isDark: isDark)
        return image(named: isDark ? "v5_chassis_dark" : "v5_chassis_light")
    }
    func knob(isDark: Bool) -> NSImage?        { image(named: isDark ? "v5_knob_dark" : "v5_knob_light") }
    func faderCap(isDark: Bool) -> NSImage?    { image(named: isDark ? "v5_fader_cap_dark" : "v5_fader_cap_light") }
    func toggleThumb(isDark: Bool) -> NSImage? { image(named: isDark ? "v5_toggle_thumb_dark" : "v5_toggle_thumb_light") }

    func winterIcon(trackID: String, isDark: Bool) -> NSImage? {
        image(named: "v5_icon_\(trackID)_\(isDark ? "dark" : "light")")
    }

    func litSlotSlices(forTrackID trackID: String, isDark: Bool) -> LitSlotSlices? {
        let key = ElementLight.litSlotKey(forTrackID: trackID)
        let name = "v5_litslot_\(key)_\(isDark ? "dark" : "light")"
        if let hit = litSlotCache[name] { return hit }
        guard let full = image(named: name),
              let cg = full.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        let w = cg.width, h = cg.height
        guard w == 72, h == 148,
              let topCG = cg.cropping(to: CGRect(x: 0, y: 0, width: w, height: 38)),
              let midCG = cg.cropping(to: CGRect(x: 0, y: 38, width: w, height: 60)),
              let botCG = cg.cropping(to: CGRect(x: 0, y: 98, width: w, height: 50)) else { return nil }
        let slices = LitSlotSlices(
            top: NSImage(cgImage: topCG, size: NSSize(width: w, height: 38)),
            mid: NSImage(cgImage: midCG, size: NSSize(width: w, height: 60)),
            bot: NSImage(cgImage: botCG, size: NSSize(width: w, height: 50)),
            full: full
        )
        litSlotCache[name] = slices
        return slices
    }

    /// Seamlessly composites the 3-slice raytraced lit slot into a single unified CGImage at exact integer pixels
    /// using `.copy` blend mode, eliminating any subpixel horizontal seam between top / mid / bot slices at any volume.
    func stitchedLitSlot(forTrackID trackID: String, isDark: Bool, srcPixelHeight: Int) -> NSImage? {
        let key = ElementLight.litSlotKey(forTrackID: trackID)
        let name = "v5_litslot_\(key)_\(isDark ? "dark" : "light")"
        let intH = max(88, (srcPixelHeight + 1) & ~1)
        if let cached = stitchedSlotCache[name], cached.height == intH {
            return cached.image
        }
        guard let slices = litSlotSlices(forTrackID: trackID, isDark: isDark),
              let topCG = slices.top.cgImage(forProposedRect: nil, context: nil, hints: nil),
              let midCG = slices.mid.cgImage(forProposedRect: nil, context: nil, hints: nil),
              let botCG = slices.bot.cgImage(forProposedRect: nil, context: nil, hints: nil),
              let cs = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(
                data: nil,
                width: 72,
                height: intH,
                bitsPerComponent: 8,
                bytesPerRow: 72 * 4,
                space: cs,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ) else {
            return nil
        }

        let topH = 38
        let botH = 50
        let midH = intH - topH - botH
        ctx.interpolationQuality = .high
        ctx.setBlendMode(.copy)
        // Bottom-up CGContext coordinates: bot [0..<50], mid [50..<(intH-38)], top [(intH-38)..<intH]
        ctx.draw(botCG, in: CGRect(x: 0, y: 0, width: 72, height: botH))
        if midH > 0 {
            ctx.draw(midCG, in: CGRect(x: 0, y: botH, width: 72, height: midH))
        }
        ctx.draw(topCG, in: CGRect(x: 0, y: intH - topH, width: 72, height: topH))

        guard let unified = ctx.makeImage() else { return nil }
        let ns = NSImage(cgImage: unified, size: NSSize(width: 72, height: intH))
        stitchedSlotCache[name] = (height: intH, image: ns)
        return ns
    }
}

// MARK: - 2x Retina Procedural Matte Ceramic / Warm Charcoal-Cocoa Micro-Grain Generator

final class V5SurfaceGrain {
    static let shared = V5SurfaceGrain()
    private var lightGrain: NSImage?
    private var darkGrain: NSImage?

    private init() {}

    func image(isDark: Bool) -> NSImage {
        if isDark, let cached = darkGrain { return cached }
        if !isDark, let cached = lightGrain { return cached }

        let w = 256, h = 256
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        var rng: UInt64 = isDark ? 0x9E37_79B9_7F4A_7C15 : 0xD1B5_4A32_D192_ED03
        for i in 0..<(w * h) {
            rng = rng &* 6364136223846793005 &+ 1442695040888963407
            let v = Int((rng >> 33) & 0xFF)
            // Subtle warm matte tactile ceramic / bead-blasted anodized micro-grain
            let base: UInt8 = v > 128 ? 255 : 0
            let alpha: UInt8 = UInt8(min(255, abs(v - 128) / (isDark ? 9 : 11)))
            let idx = i * 4
            pixels[idx]     = base
            pixels[idx + 1] = base
            pixels[idx + 2] = base
            pixels[idx + 3] = alpha
        }

        let cs = CGColorSpace(name: CGColorSpace.sRGB)!
        let ctx = CGContext(
            data: &pixels,
            width: w,
            height: h,
            bitsPerComponent: 8,
            bytesPerRow: w * 4,
            space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        let cg = ctx.makeImage()!
        let ns = NSImage(cgImage: cg, size: NSSize(width: w / 2, height: h / 2))
        if isDark { darkGrain = ns } else { lightGrain = ns }
        return ns
    }
}

// MARK: - V5 Milky Backlit Pastel Light Signature (Calibrated 1:1 from V5 Master Artwork)

struct ElementLight {
    /// Luminous near-white milky center of the recessed light pipe
    let pipeCore: Color
    /// Soft pastel outer wall tint of the light pipe
    let pipeEdge: Color
    /// Soft ambient bloom halo
    let glow: Color
    /// Bright pearl center of the flush recessed pinpoint jewel LED
    let ledCenter: Color
    /// Delicate pastel tint inside the recessed pinhole
    let ledRing: Color

    var core: Color { pipeEdge }

    static func forTrackID(_ id: String, isDark: Bool) -> ElementLight {
        switch id {
        case "campfire":
            // Pixel-measured V5 Ch1 Amber: flat uniform core (255,233,200), warm peach trough bounce (216,193,172)
            return ElementLight(
                pipeCore: isDark ? Color(red: 1.00, green: 0.89, blue: 0.72) : Color(red: 1.00, green: 0.915, blue: 0.785),
                pipeEdge: isDark ? Color(red: 0.96, green: 0.68, blue: 0.36) : Color(red: 0.96, green: 0.76, blue: 0.56),
                glow: isDark ? Color(red: 0.94, green: 0.62, blue: 0.30) : Color(red: 0.95, green: 0.72, blue: 0.48),
                ledCenter: Color(red: 1.00, green: 0.96, blue: 0.87),
                ledRing: isDark ? Color(red: 0.96, green: 0.72, blue: 0.44) : Color(red: 0.94, green: 0.70, blue: 0.44)
            )
        case "windTrees", "leavesRain":
            // Pixel-measured V5 Ch2 Mint: flat uniform core (209,242,207), soft sage trough bounce (190,204,182)
            return ElementLight(
                pipeCore: isDark ? Color(red: 0.78, green: 0.96, blue: 0.78) : Color(red: 0.82, green: 0.95, blue: 0.81),
                pipeEdge: isDark ? Color(red: 0.44, green: 0.82, blue: 0.52) : Color(red: 0.64, green: 0.88, blue: 0.68),
                glow: isDark ? Color(red: 0.40, green: 0.78, blue: 0.48) : Color(red: 0.56, green: 0.84, blue: 0.62),
                ledCenter: Color(red: 0.92, green: 0.99, blue: 0.92),
                ledRing: isDark ? Color(red: 0.52, green: 0.85, blue: 0.58) : Color(red: 0.52, green: 0.84, blue: 0.58)
            )
        case "wind":
            // Airy ultra-soft winter breeze mist (gentle pale celadon-cyan, lighter than ice-blue!)
            return ElementLight(
                pipeCore: isDark ? Color(red: 0.84, green: 0.94, blue: 0.96) : Color(red: 0.88, green: 0.95, blue: 0.96),
                pipeEdge: isDark ? Color(red: 0.58, green: 0.80, blue: 0.86) : Color(red: 0.68, green: 0.84, blue: 0.88),
                glow: isDark ? Color(red: 0.54, green: 0.78, blue: 0.84) : Color(red: 0.64, green: 0.82, blue: 0.86),
                ledCenter: Color(red: 0.95, green: 0.99, blue: 0.99),
                ledRing: isDark ? Color(red: 0.64, green: 0.84, blue: 0.88) : Color(red: 0.62, green: 0.81, blue: 0.85)
            )
        case "howling":
            // Crisp crystalline glacier ice-blue for Snowflake
            return ElementLight(
                pipeCore: isDark ? Color(red: 0.78, green: 0.92, blue: 1.00) : Color(red: 0.84, green: 0.93, blue: 1.00),
                pipeEdge: isDark ? Color(red: 0.48, green: 0.78, blue: 0.98) : Color(red: 0.58, green: 0.82, blue: 0.98),
                glow: isDark ? Color(red: 0.44, green: 0.76, blue: 0.96) : Color(red: 0.54, green: 0.78, blue: 0.96),
                ledCenter: Color(red: 0.94, green: 0.98, blue: 1.00),
                ledRing: isDark ? Color(red: 0.54, green: 0.82, blue: 0.98) : Color(red: 0.52, green: 0.79, blue: 0.96)
            )
        case "snowWalk":
            // Pure luminous fresh-snow moonlight pearl white (harmonious cool-silver white for Footprints)
            return ElementLight(
                pipeCore: isDark ? Color(red: 0.93, green: 0.95, blue: 0.98) : Color(red: 0.97, green: 0.98, blue: 1.00),
                pipeEdge: isDark ? Color(red: 0.76, green: 0.80, blue: 0.86) : Color(red: 0.82, green: 0.85, blue: 0.89),
                glow: isDark ? Color(red: 0.74, green: 0.78, blue: 0.84) : Color(red: 0.80, green: 0.83, blue: 0.87),
                ledCenter: Color(red: 0.98, green: 0.99, blue: 1.00),
                ledRing: isDark ? Color(red: 0.78, green: 0.81, blue: 0.86) : Color(red: 0.74, green: 0.77, blue: 0.81)
            )
        case "lightRain":
            // Rain Ch1 (Proposal B): soft misty grey-blue (rainMistBlue)
            return ElementLight(
                pipeCore: isDark ? Color(red: 0.84, green: 0.90, blue: 0.96) : Color(red: 0.88, green: 0.92, blue: 0.96),
                pipeEdge: isDark ? Color(red: 0.62, green: 0.74, blue: 0.86) : Color(red: 0.68, green: 0.78, blue: 0.86),
                glow: isDark ? Color(red: 0.58, green: 0.70, blue: 0.82) : Color(red: 0.64, green: 0.74, blue: 0.82),
                ledCenter: Color(red: 0.95, green: 0.98, blue: 1.00),
                ledRing: isDark ? Color(red: 0.66, green: 0.77, blue: 0.86) : Color(red: 0.66, green: 0.76, blue: 0.84)
            )
        case "windowRain":
            // Rain Ch2 (Proposal C): misty wet-glass lake teal (rainLakeTeal)
            return ElementLight(
                pipeCore: isDark ? Color(red: 0.76, green: 0.96, blue: 0.94) : Color(red: 0.81, green: 0.96, blue: 0.94),
                pipeEdge: isDark ? Color(red: 0.38, green: 0.82, blue: 0.80) : Color(red: 0.48, green: 0.84, blue: 0.82),
                glow: isDark ? Color(red: 0.34, green: 0.78, blue: 0.76) : Color(red: 0.44, green: 0.80, blue: 0.78),
                ledCenter: Color(red: 0.92, green: 0.99, blue: 0.98),
                ledRing: isDark ? Color(red: 0.42, green: 0.84, blue: 0.82) : Color(red: 0.40, green: 0.82, blue: 0.80)
            )
        case "heavyRain":
            // Rain Ch4 (Proposal C): vibrant rainstorm azure-cobalt blue (rainCobalt)
            return ElementLight(
                pipeCore: isDark ? Color(red: 0.76, green: 0.90, blue: 1.00) : Color(red: 0.82, green: 0.92, blue: 1.00),
                pipeEdge: isDark ? Color(red: 0.42, green: 0.72, blue: 0.98) : Color(red: 0.48, green: 0.76, blue: 0.97),
                glow: isDark ? Color(red: 0.38, green: 0.68, blue: 0.96) : Color(red: 0.44, green: 0.72, blue: 0.95),
                ledCenter: Color(red: 0.93, green: 0.98, blue: 1.00),
                ledRing: isDark ? Color(red: 0.46, green: 0.76, blue: 0.98) : Color(red: 0.42, green: 0.74, blue: 0.96)
            )
        case "thunder":
            // Rain Ch5 (Approved 雷4 雷夜深靛): deep moody storm-indigo
            return ElementLight(
                pipeCore: isDark ? Color(red: 0.78, green: 0.78, blue: 0.98) : Color(red: 0.82, green: 0.82, blue: 0.96),
                pipeEdge: isDark ? Color(red: 0.46, green: 0.46, blue: 0.86) : Color(red: 0.48, green: 0.48, blue: 0.84),
                glow: isDark ? Color(red: 0.42, green: 0.42, blue: 0.84) : Color(red: 0.44, green: 0.44, blue: 0.82),
                ledCenter: Color(red: 0.93, green: 0.93, blue: 1.00),
                ledRing: isDark ? Color(red: 0.50, green: 0.50, blue: 0.88) : Color(red: 0.44, green: 0.44, blue: 0.82)
            )
        default:
            return ElementLight(
                pipeCore: isDark ? Color(red: 0.78, green: 0.92, blue: 1.00) : Color(red: 0.83, green: 0.93, blue: 1.00),
                pipeEdge: isDark ? Color(red: 0.48, green: 0.76, blue: 0.96) : Color(red: 0.64, green: 0.84, blue: 0.96),
                glow: isDark ? Color(red: 0.42, green: 0.72, blue: 0.94) : Color(red: 0.58, green: 0.80, blue: 0.95),
                ledCenter: Color(red: 0.95, green: 0.98, blue: 1.00),
                ledRing: isDark ? Color(red: 0.58, green: 0.82, blue: 0.95) : Color(red: 0.54, green: 0.80, blue: 0.95)
            )
        }
    }

    static func litSlotKey(forTrackID id: String) -> String {
        switch id {
        case "campfire": return "amber"
        case "windTrees", "leavesRain": return "mint"
        case "wind": return "mist"
        case "howling": return "ice"
        case "snowWalk": return "pearl"
        case "lightRain": return "rainMistBlue"
        case "windowRain": return "rainLakeTeal"
        case "heavyRain": return "rainCobalt"
        case "thunder": return "rainStormIndigo"
        default: return "ice"
        }
    }

    static func symbolName(forTrackID id: String) -> String {
        switch id {
        case "campfire":   return "flame.fill"
        case "windTrees":  return "tree.fill"
        case "wind":       return "wind"
        case "howling":    return "snowflake"
        case "snowWalk":   return "shoeprints.fill"
        case "lightRain":  return "cloud.drizzle.fill"
        case "windowRain": return "window.vertical.closed"
        case "leavesRain": return "leaf.fill"
        case "heavyRain":  return "cloud.heavyrain.fill"
        case "thunder":    return "bolt.fill"
        default:           return "waveform"
        }
    }

    static func shortLabel(forTrackID id: String) -> String {
        switch id {
        case "campfire":   return "壁炉"
        case "windTrees":  return "松林"
        case "wind":       return "柔风"
        case "howling":    return "寒风"
        case "snowWalk":   return "踏雪"
        case "lightRain":  return "细雨"
        case "windowRain": return "敲窗"
        case "leavesRain": return "叶雨"
        case "heavyRain":  return "大雨"
        case "thunder":    return "春雷"
        default:           return id
        }
    }
}

// MARK: - V5 Material Palette (Sunlit Warm Ceramic Porcelain Ivory & Subtle Warm Charcoal-Cocoa)

struct V5Palette {
    let isDark: Bool

    let bgTop: Color
    let bgBottom: Color
    let wellFill: Color
    let wellInnerShadow: Color
    let wellBottomRim: Color

    let segCapTop: Color
    let segCapBottom: Color
    let segCapRim: Color

    let knobTop: Color
    let knobBottom: Color
    let knobRim: Color
    let knobShadow: Color

    let dividerDark: Color
    let dividerLight: Color

    let textPrimary: Color
    let textSecondary: Color
    let textMuted: Color

    let iconEngraved: Color
    let iconTopShadow: Color
    let iconBottomHighlight: Color

    let masterLedCore: Color
    let masterLedRing: Color
    let masterLedGlow: Color

    static func forTheme(_ theme: PanelTheme) -> V5Palette {
        switch theme {
        case .light:
            // Clean neutral-warm porcelain white (#F0EFEA -> #E7E6E0) that stays crisp porcelain even floating over #FFFFFF macOS windows!
            return V5Palette(
                isDark: false,
                bgTop: Color(red: 0.941, green: 0.937, blue: 0.922),
                bgBottom: Color(red: 0.906, green: 0.902, blue: 0.884),
                wellFill: Color(red: 0.828, green: 0.824, blue: 0.806),
                wellInnerShadow: Color(red: 0.20, green: 0.19, blue: 0.17).opacity(0.24),
                wellBottomRim: Color.white.opacity(0.88),
                segCapTop: Color(red: 0.980, green: 0.978, blue: 0.970),
                segCapBottom: Color(red: 0.924, green: 0.920, blue: 0.906),
                segCapRim: Color.white.opacity(0.78),
                knobTop: Color(red: 0.978, green: 0.976, blue: 0.968),
                knobBottom: Color(red: 0.904, green: 0.900, blue: 0.884),
                knobRim: Color.white.opacity(0.80),
                knobShadow: Color(red: 0.18, green: 0.17, blue: 0.15).opacity(0.26),
                dividerDark: Color(red: 0.20, green: 0.19, blue: 0.17).opacity(0.10),
                dividerLight: Color.white.opacity(0.80),
                textPrimary: Color(red: 0.20, green: 0.20, blue: 0.19),
                textSecondary: Color(red: 0.46, green: 0.45, blue: 0.43),
                textMuted: Color(red: 0.54, green: 0.53, blue: 0.51),
                iconEngraved: Color(red: 0.52, green: 0.51, blue: 0.48),
                iconTopShadow: Color(red: 0.20, green: 0.19, blue: 0.16).opacity(0.42),
                iconBottomHighlight: Color.white.opacity(0.88),
                masterLedCore: Color(red: 0.97, green: 0.99, blue: 1.00),
                masterLedRing: Color(red: 0.50, green: 0.80, blue: 0.98),
                masterLedGlow: Color(red: 0.56, green: 0.84, blue: 0.99)
            )

        case .dark:
            // Subtle Warm Charcoal-Cocoa (#272523 -> #1D1B1A)
            return V5Palette(
                isDark: true,
                bgTop: Color(red: 0.156, green: 0.148, blue: 0.140),
                bgBottom: Color(red: 0.116, green: 0.110, blue: 0.104),
                wellFill: Color(red: 0.080, green: 0.076, blue: 0.072),
                wellInnerShadow: Color.black.opacity(0.86),
                wellBottomRim: Color(red: 0.95, green: 0.91, blue: 0.85).opacity(0.085),
                segCapTop: Color(red: 0.232, green: 0.222, blue: 0.212),
                segCapBottom: Color(red: 0.166, green: 0.158, blue: 0.150),
                segCapRim: Color(red: 0.96, green: 0.92, blue: 0.86).opacity(0.14),
                knobTop: Color(red: 0.256, green: 0.244, blue: 0.232),
                knobBottom: Color(red: 0.158, green: 0.150, blue: 0.142),
                knobRim: Color(red: 0.96, green: 0.92, blue: 0.86).opacity(0.18),
                knobShadow: Color.black.opacity(0.78),
                dividerDark: Color.black.opacity(0.58),
                dividerLight: Color(red: 0.95, green: 0.91, blue: 0.85).opacity(0.06),
                textPrimary: Color(red: 0.92, green: 0.89, blue: 0.84),
                textSecondary: Color(red: 0.58, green: 0.55, blue: 0.51),
                textMuted: Color(red: 0.44, green: 0.42, blue: 0.39),
                iconEngraved: Color(red: 0.65, green: 0.62, blue: 0.58),
                iconTopShadow: Color.black.opacity(0.72),
                iconBottomHighlight: Color(red: 0.95, green: 0.91, blue: 0.85).opacity(0.14),
                masterLedCore: Color(red: 1.00, green: 0.96, blue: 0.88),
                masterLedRing: Color(red: 0.98, green: 0.74, blue: 0.42),
                masterLedGlow: Color(red: 0.98, green: 0.70, blue: 0.36)
            )
        }
    }
}

// MARK: - V5 Etched Hairline Divider

struct V5EtchedDivider: View {
    let palette: V5Palette

    var body: some View {
        VStack(spacing: 0) {
            Rectangle().fill(palette.dividerDark).frame(height: 0.85)
            Rectangle().fill(palette.dividerLight).frame(height: 0.85)
        }
    }
}

// MARK: - Fig.2 Style Settings Pill Toggle (Airy Sunlit Ceramic Groove + Crisp Frosted-Blue Recessed Slit + Clean Ceramic Knob)

enum V5LedTone {
    case iceBlue
    case mint
    case warmAmber

    func colors(isDark: Bool) -> (core: Color, ring: Color, glow: Color) {
        switch self {
        case .iceBlue:
            return (
                Color(red: 0.98, green: 0.995, blue: 1.00),
                isDark ? Color(red: 0.56, green: 0.84, blue: 1.00) : Color(red: 0.48, green: 0.78, blue: 0.97),
                Color(red: 0.55, green: 0.84, blue: 0.99)
            )
        case .mint:
            return (
                Color(red: 0.95, green: 1.00, blue: 0.96),
                Color(red: 0.52, green: 0.85, blue: 0.64),
                Color(red: 0.56, green: 0.87, blue: 0.66)
            )
        case .warmAmber:
            return (
                Color(red: 1.00, green: 0.97, blue: 0.89),
                Color(red: 0.97, green: 0.74, blue: 0.44),
                Color(red: 0.98, green: 0.70, blue: 0.38)
            )
        }
    }
}

/// S1 · Squishy Luminous Ceramic Pebble Toggle:
/// Soft glowing recessed track + rounded porcelain pebble that gently stretches on press and glides with spring elasticity.
struct V5PillToggle: View {
    @Binding var isOn: Bool
    let palette: V5Palette
    var tone: V5LedTone = .iceBlue
    var forceSound: Bool = false

    @State private var isPressed: Bool = false
    @State private var dragDelta: CGFloat? = nil

    private let trackW: CGFloat = 46
    private let trackH: CGFloat = 23
    private let thumbBaseW: CGFloat = 20
    private let thumbStretchW: CGFloat = 24
    private let thumbH: CGFloat = 17.5

    var body: some View {
        let activeW: CGFloat = (isPressed || dragDelta != nil) ? thumbStretchW : thumbBaseW
        let maxTravel = trackW - 5.5 - activeW
        let baseX: CGFloat = isOn ? maxTravel : 0
        let currentX: CGFloat = {
            if let d = dragDelta {
                return min(max(0, baseX + d), maxTravel)
            }
            return baseX
        }()
        let visuallyOn: Bool = {
            if dragDelta != nil {
                return currentX > maxTravel * 0.5
            }
            return isOn
        }()

        ZStack(alignment: .leading) {
            // Soft glowing translucent recessed track (low-saturation Nordic winter blue on light porcelain, classic warm amber on dark cocoa)
            Capsule(style: .continuous)
                .fill(
                    visuallyOn
                        ? (palette.isDark
                            ? Color(red: 0.95, green: 0.68, blue: 0.32).opacity(0.30)
                            : Color(red: 0.44, green: 0.60, blue: 0.76).opacity(0.32))
                        : (palette.isDark
                            ? Color(red: 0.085, green: 0.080, blue: 0.076)
                            : Color(red: 0.825, green: 0.808, blue: 0.772))
                )
                .overlay(
                    Capsule(style: .continuous)
                        .stroke(
                            LinearGradient(
                                colors: [
                                    Color.black.opacity(palette.isDark ? 0.68 : 0.18),
                                    Color.clear
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                            lineWidth: 2.0
                        )
                        .blur(radius: 1.2)
                        .offset(y: 0.8)
                        .mask(Capsule(style: .continuous))
                )
                .overlay(
                    Capsule(style: .continuous)
                        .stroke(
                            LinearGradient(
                                colors: [
                                    Color.black.opacity(palette.isDark ? 0.50 : 0.12),
                                    palette.wellBottomRim
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                            lineWidth: 0.8
                        )
                )
                .animation(.easeInOut(duration: 0.22), value: visuallyOn)

            // Soft luminous ambient core glow when ON
            if visuallyOn {
                Capsule(style: .continuous)
                    .fill(
                        (palette.isDark
                            ? Color(red: 0.95, green: 0.68, blue: 0.32)
                            : Color(red: 0.48, green: 0.64, blue: 0.80))
                        .opacity(palette.isDark ? 0.22 : 0.16)
                    )
                    .blur(radius: 3.0)
                    .padding(3)
                    .allowsHitTesting(false)
            }

            // Sculpted matte ceramic pebble thumb with squishy press stretch
            Capsule(style: .continuous)
                .fill(
                    LinearGradient(
                        colors: palette.isDark
                            ? [Color(red: 0.275, green: 0.264, blue: 0.252), Color(red: 0.185, green: 0.177, blue: 0.168)]
                            : [Color(red: 0.992, green: 0.988, blue: 0.978), Color(red: 0.922, green: 0.910, blue: 0.884)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: activeW, height: thumbH)
                .overlay(
                    Capsule(style: .continuous)
                        .stroke(
                            LinearGradient(
                                colors: [
                                    palette.knobRim,
                                    Color.black.opacity(palette.isDark ? 0.46 : 0.14)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 0.8
                        )
                )
                .shadow(color: Color.black.opacity(palette.isDark ? 0.62 : 0.22), radius: 2.0, x: 0.5, y: 1.2)
                .offset(x: 2.75 + currentX)
                .animation(dragDelta == nil ? .spring(response: 0.28, dampingFraction: 0.72) : .none, value: currentX)
                .animation(.spring(response: 0.20, dampingFraction: 0.74), value: activeW)
        }
        .frame(width: trackW, height: trackH)
        .contentShape(Capsule())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    if !isPressed {
                        withAnimation(.spring(response: 0.16, dampingFraction: 0.75)) {
                            isPressed = true
                        }
                    }
                    if abs(value.translation.width) > 3 {
                        dragDelta = value.translation.width
                    }
                }
                .onEnded { value in
                    let next: Bool
                    if let d = dragDelta {
                        let finalX = min(max(0, baseX + d), maxTravel)
                        next = finalX > maxTravel * 0.5
                    } else {
                        next = !isOn
                    }
                    dragDelta = nil
                    isPressed = false
                    if next != isOn {
                        TactileSoundEngine.shared.play(next ? .toggleOn : .toggleOff, force: forceSound)
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.72)) {
                            isOn = next
                        }
                    } else {
                        TactileSoundEngine.shared.play(.softTap, force: forceSound)
                    }
                }
        )
        .fixedSize()
    }
}

// MARK: - V5 Pushable & Spring-Sliding Machined Segmented Rocker (Click OR Physically Push Across!)

struct V5SegmentedRocker<Value: Hashable>: View {
    let options: [(value: Value, title: String)]
    @Binding var selection: Value
    let palette: V5Palette
    var height: CGFloat = 25
    var fontSize: CGFloat = 10.5
    /// Optional continuous normalized progress callback (0...1) while actively pushing the shuttle
    var onDragProgress: ((CGFloat?) -> Void)? = nil

    @State private var dragStartIndex: Int? = nil
    @State private var dragOffsetX: CGFloat = 0
    @State private var isDragging: Bool = false

    private var selectedIndex: Int {
        options.firstIndex(where: { $0.value == selection }) ?? 0
    }

    var body: some View {
        let count = max(options.count, 1)

        GeometryReader { geo in
            let innerW = max(geo.size.width - 6.0, 1)
            let spacing: CGFloat = 2.5
            let totalSpacing = spacing * CGFloat(max(count - 1, 0))
            let segW = (innerW - totalSpacing) / CGFloat(count)
            let step = segW + spacing
            let maxX = step * CGFloat(max(count - 1, 0))

            let baseX = CGFloat(dragStartIndex ?? selectedIndex) * step
            let clampedX = min(max(0, baseX + (isDragging ? dragOffsetX : 0)), maxX)
            let displayX = isDragging ? clampedX : CGFloat(selectedIndex) * step
            let highlightedIndex = max(0, min(count - 1, Int(round(displayX / max(step, 1)))))

            ZStack(alignment: .leading) {
                // Continuous physically-sliding sculpted matte ceramic shuttle cap!
                ZStack {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(
                            palette.isDark
                                ? Color(red: 0.105, green: 0.100, blue: 0.095)
                                : Color(red: 0.785, green: 0.768, blue: 0.732)
                        )
                        .offset(y: 1.4)
                        .shadow(color: Color.black.opacity(palette.isDark ? 0.65 : 0.22), radius: 2.6, x: 0, y: 1.8)

                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [palette.segCapTop, palette.segCapBottom],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .stroke(
                                    LinearGradient(
                                        colors: [
                                            Color.white.opacity(palette.isDark ? 0.16 : 0.82),
                                            Color.clear,
                                            Color.black.opacity(palette.isDark ? 0.35 : 0.08)
                                        ],
                                        startPoint: .top,
                                        endPoint: .bottom
                                    ),
                                    lineWidth: 0.8
                                )
                        )
                }
                .padding(.bottom, 1.0)
                .frame(width: segW, height: height)
                .offset(x: displayX)
                .animation(isDragging ? .none : .spring(response: 0.30, dampingFraction: 0.78), value: displayX)

                // Labels sitting cleanly above the sliding ceramic shuttle
                HStack(spacing: spacing) {
                    ForEach(Array(options.enumerated()), id: \.offset) { idx, opt in
                        let active = idx == highlightedIndex
                        Text(opt.title)
                            .font(.system(size: fontSize, weight: active ? .semibold : .medium))
                            .foregroundStyle(active ? palette.textPrimary : palette.textSecondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.80)
                            .padding(.horizontal, 5)
                            .frame(width: segW, height: height)
                    }
                }
            }
            .padding(3.0)
            .contentShape(RoundedRectangle(cornerRadius: 8.5, style: .continuous))
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        if dragStartIndex == nil {
                            dragStartIndex = selectedIndex
                        }
                        if abs(value.translation.width) > 3 {
                            isDragging = true
                            dragOffsetX = value.translation.width
                            if maxX > 0 {
                                let rawX = min(max(0, CGFloat(dragStartIndex ?? selectedIndex) * step + dragOffsetX), maxX)
                                onDragProgress?(rawX / maxX)
                            }
                        }
                    }
                    .onEnded { value in
                        let targetIdx: Int
                        if isDragging {
                            let rawX = min(max(0, CGFloat(dragStartIndex ?? selectedIndex) * step + value.translation.width), maxX)
                            targetIdx = max(0, min(count - 1, Int(round(rawX / max(step, 1)))))
                        } else {
                            let tapX = max(0, value.location.x - 3.0)
                            targetIdx = max(0, min(count - 1, Int(tapX / max(step, 1))))
                        }

                        isDragging = false
                        dragStartIndex = nil
                        dragOffsetX = 0
                        onDragProgress?(nil)

                        let targetVal = options[targetIdx].value
                        if selection != targetVal {
                            TactileSoundEngine.shared.play(.segmentClick)
                            withAnimation(.spring(response: 0.30, dampingFraction: 0.78)) {
                                selection = targetVal
                            }
                        } else {
                            TactileSoundEngine.shared.play(.softTap)
                        }
                    }
            )
        }
        .frame(height: height + 6.0)
        .background(
            RoundedRectangle(cornerRadius: 8.5, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: palette.isDark
                            ? [Color(red: 0.068, green: 0.065, blue: 0.062), Color(red: 0.098, green: 0.094, blue: 0.089)]
                            : [Color(red: 0.775, green: 0.756, blue: 0.718), Color(red: 0.848, green: 0.830, blue: 0.794)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8.5, style: .continuous)
                        .stroke(
                            LinearGradient(
                                colors: [
                                    Color.black.opacity(palette.isDark ? 0.85 : 0.28),
                                    Color.black.opacity(palette.isDark ? 0.35 : 0.08),
                                    Color.clear
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                            lineWidth: 2.6
                        )
                        .blur(radius: 1.5)
                        .offset(y: 1.2)
                        .mask(RoundedRectangle(cornerRadius: 8.5, style: .continuous))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8.5, style: .continuous)
                        .stroke(
                            LinearGradient(
                                colors: [
                                    Color.black.opacity(palette.isDark ? 0.65 : 0.14),
                                    Color.clear,
                                    Color.white.opacity(palette.isDark ? 0.08 : 0.78)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                            lineWidth: 0.85
                        )
                )
        )
    }
}

// MARK: - V5 Recessed Native Dropdown Selector (True Deep Matte Ceramic Well + Refined Micro Triangle)

struct V5DropdownOption: Identifiable, Hashable {
    let id: String
    let title: String
}

struct V5RecessedDropdown: View {
    let title: String
    let options: [V5DropdownOption]
    let selectedID: String
    let palette: V5Palette
    let onSelect: (String) -> Void

    @State private var anchorView: NSView? = nil

    var body: some View {
        Button {
            TactileSoundEngine.shared.play(.softTap)
            showMenu()
        } label: {
            HStack(spacing: 6) {
                Text(title)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(palette.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 4)
                Image(systemName: "arrowtriangle.down.fill")
                    .font(.system(size: 4.8))
                    .foregroundStyle(palette.textSecondary.opacity(0.80))
            }
            .padding(.horizontal, 11)
            .frame(height: 29)
            .frame(maxWidth: .infinity)
            .background(
                // Sculpted recessed matte ceramic trough (zero harsh outline, real recessed top inner cavity shadow)
                RoundedRectangle(cornerRadius: 8.0, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: palette.isDark
                                ? [Color(red: 0.072, green: 0.068, blue: 0.065), Color(red: 0.105, green: 0.100, blue: 0.095)]
                                : [Color(red: 0.818, green: 0.800, blue: 0.764), Color(red: 0.882, green: 0.866, blue: 0.832)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 8.0, style: .continuous)
                            .stroke(
                                LinearGradient(
                                    colors: [
                                        Color.black.opacity(palette.isDark ? 0.82 : 0.24),
                                        Color.black.opacity(palette.isDark ? 0.25 : 0.06),
                                        Color.clear
                                    ],
                                    startPoint: .top,
                                    endPoint: .bottom
                                ),
                                lineWidth: 2.2
                            )
                            .blur(radius: 1.4)
                            .offset(y: 1.0)
                            .mask(RoundedRectangle(cornerRadius: 8.0, style: .continuous))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 8.0, style: .continuous)
                            .stroke(
                                LinearGradient(
                                    colors: [
                                        Color.black.opacity(palette.isDark ? 0.55 : 0.13),
                                        Color.clear,
                                        Color.white.opacity(palette.isDark ? 0.08 : 0.80)
                                    ],
                                    startPoint: .top,
                                    endPoint: .bottom
                                ),
                                lineWidth: 0.8
                            )
                    )
            )
            .overlay(
                V5MenuAnchorView { view in
                    if anchorView !== view {
                        anchorView = view
                    }
                }
                .allowsHitTesting(false)
            )
            .contentShape(RoundedRectangle(cornerRadius: 8.0, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func showMenu() {
        guard let anchor = anchorView else { return }
        let menu = NSMenu()
        let coordinator = V5MenuActionCoordinator { selected in
            TactileSoundEngine.shared.play(.segmentClick)
            onSelect(selected)
        }
        objc_setAssociatedObject(menu, &V5MenuActionCoordinator.assocKey, coordinator, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)

        for opt in options {
            let item = NSMenuItem(title: opt.title, action: #selector(V5MenuActionCoordinator.handlePick(_:)), keyEquivalent: "")
            item.target = coordinator
            item.representedObject = opt.id
            item.state = (opt.id == selectedID) ? .on : .off
            menu.addItem(item)
        }

        menu.minimumWidth = anchor.bounds.width
        let popY: CGFloat = anchor.isFlipped ? anchor.bounds.height + 4 : -4
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: popY), in: anchor)
    }
}

private final class V5MenuActionCoordinator: NSObject {
    static var assocKey: UInt8 = 0
    let onPick: (String) -> Void

    init(onPick: @escaping (String) -> Void) {
        self.onPick = onPick
    }

    @objc func handlePick(_ sender: NSMenuItem) {
        if let id = sender.representedObject as? String {
            onPick(id)
        }
    }
}

private struct V5MenuAnchorView: NSViewRepresentable {
    let onResolve: (NSView) -> Void

    func makeNSView(context: Context) -> NSView {
        let view = NSView(frame: .zero)
        DispatchQueue.main.async { onResolve(view) }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        DispatchQueue.main.async { onResolve(nsView) }
    }
}

// MARK: - Vintage Car Radio Analog Tuning Scale Volume Control

struct V5AnalogTunerVolume: View {
    @Binding var value: Double
    let palette: V5Palette

    @State private var lastTickBucket: Int = -1

    private var accentMain: Color {
        palette.isDark
            ? Color(red: 0.95, green: 0.68, blue: 0.32) // Classic German night-dashboard warm amber
            : Color(red: 0.43, green: 0.59, blue: 0.75) // Refined low-saturation Nordic winter blue
    }

    private var accentGlow: Color {
        palette.isDark
            ? Color(red: 0.95, green: 0.68, blue: 0.32).opacity(0.70)
            : Color(red: 0.48, green: 0.65, blue: 0.82).opacity(0.50)
    }

    private var accentWash: Color {
        palette.isDark
            ? Color(red: 0.95, green: 0.68, blue: 0.32).opacity(0.24)
            : Color(red: 0.48, green: 0.65, blue: 0.82).opacity(0.24)
    }

    var body: some View {
        let clamped = max(0.0, min(1.0, value))
        let pctInt = Int(round(clamped * 100))

        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text("总音量")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(palette.textPrimary)
                Spacer()
                Text("\(pctInt)%")
                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(accentMain)
            }

            GeometryReader { geo in
                let w = max(geo.size.width, 1)
                let h = geo.size.height
                let padX: CGFloat = 10
                let usableW = max(w - padX * 2, 1)
                let needleX = padX + usableW * CGFloat(clamped)

                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: palette.isDark
                                    ? [Color(red: 0.055, green: 0.052, blue: 0.050), Color(red: 0.095, green: 0.090, blue: 0.086), Color(red: 0.072, green: 0.068, blue: 0.065)]
                                    : [Color(red: 0.825, green: 0.812, blue: 0.780), Color(red: 0.892, green: 0.882, blue: 0.854), Color(red: 0.858, green: 0.848, blue: 0.820)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )

                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [.clear, accentWash],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: max(0, needleX))

                    Canvas { context, size in
                        let totalTicks = 20
                        let baselineY = size.height - 5.5
                        for i in 0...totalTicks {
                            let frac = CGFloat(i) / CGFloat(totalTicks)
                            let x = padX + usableW * frac
                            let isMajor = (i % 5 == 0)
                            let tickH: CGFloat = isMajor ? 9.5 : 5.0
                            let isLit = Double(frac) <= clamped + 0.005
                            let tickColor: Color = isLit
                                ? accentMain.opacity(isMajor ? 0.95 : 0.72)
                                : (palette.isDark
                                    ? Color(red: 0.96, green: 0.92, blue: 0.86).opacity(isMajor ? 0.24 : 0.14)
                                    : Color(red: 0.20, green: 0.18, blue: 0.15).opacity(isMajor ? 0.26 : 0.16))
                            let rect = CGRect(x: x - 0.55, y: baselineY - tickH, width: 1.1, height: tickH)
                            context.fill(Path(roundedRect: rect, cornerRadius: 0.55), with: .color(tickColor))
                        }
                    }

                    Capsule(style: .continuous)
                        .fill(accentMain)
                        .frame(width: 2.6, height: h - 7.0)
                        .overlay(
                            Capsule(style: .continuous)
                                .fill(Color.white.opacity(palette.isDark ? 0.65 : 0.55))
                                .frame(width: 1.0, height: h - 10.0)
                        )
                        .shadow(color: accentGlow, radius: 3.2)
                        .position(x: needleX, y: h * 0.5)

                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(
                            LinearGradient(
                                colors: [
                                    Color.black.opacity(palette.isDark ? 0.86 : 0.28),
                                    Color.black.opacity(palette.isDark ? 0.30 : 0.06),
                                    Color.clear
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                            lineWidth: 2.4
                        )
                        .blur(radius: 1.4)
                        .offset(y: 1.0)
                        .mask(RoundedRectangle(cornerRadius: 8, style: .continuous))

                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(
                            LinearGradient(
                                colors: [
                                    Color.black.opacity(palette.isDark ? 0.55 : 0.14),
                                    palette.wellBottomRim
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                            lineWidth: 0.8
                        )
                }
                .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { g in
                            let ratio = Double((g.location.x - padX) / usableW)
                            let next = max(0.0, min(1.0, ratio))
                            value = next
                            let bucket = Int(round(next * 20.0))
                            if bucket != lastTickBucket {
                                lastTickBucket = bucket
                                TactileSoundEngine.shared.play(.sliderTick)
                            }
                        }
                        .onEnded { _ in
                            lastTickBucket = -1
                        }
                )
            }
            .frame(height: 28)

            HStack {
                Text("0")
                Spacer()
                Text("25")
                Spacer()
                Text("50")
                Spacer()
                Text("75")
                Spacer()
                Text("MAX")
            }
            .font(.system(size: 8.5, weight: .medium, design: .monospaced))
            .foregroundStyle(palette.textMuted.opacity(0.85))
            .padding(.horizontal, 4)
        }
        .padding(.vertical, 4)
    }
}

// MARK: - V5 Horizontal Fader (For Master Volume in General Settings)

struct V5HorizontalFader: View {
    @Binding var value: Double
    let palette: V5Palette
    var isLit: Bool = true
    var light: ElementLight? = nil

    @State private var lastTickStep = -1

    var body: some View {
        let activeCore = light?.pipeCore ?? palette.masterLedCore
        let activeEdge = light?.pipeEdge ?? palette.masterLedRing
        let activeGlow = light?.glow ?? palette.masterLedGlow

        GeometryReader { geo in
            let capW: CGFloat = 20
            let capH: CGFloat = 15
            let usable = max(1, geo.size.width - capW)
            let clamped = max(0, min(1, value))
            let cx = capW * 0.5 + usable * CGFloat(clamped)

            ZStack(alignment: .leading) {
                Capsule(style: .continuous)
                    .fill(palette.wellFill)
                    .frame(height: 5.5)
                    .overlay(
                        Capsule(style: .continuous)
                            .stroke(palette.wellInnerShadow, lineWidth: 1.2)
                            .blur(radius: 0.8)
                            .offset(y: 0.6)
                            .mask(Capsule(style: .continuous))
                    )

                Capsule(style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: isLit ? [activeEdge, activeCore] : [palette.textMuted.opacity(0.28), palette.textMuted.opacity(0.28)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(width: max(4, cx), height: 3.5)
                    .padding(.leading, 1)
                    .shadow(color: isLit ? activeGlow.opacity(0.65) : .clear, radius: 3)

                RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [palette.knobTop, palette.knobBottom],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(width: capW, height: capH)
                    .overlay(
                        RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                            .stroke(palette.knobRim, lineWidth: 0.85)
                    )
                    .overlay(
                        Capsule()
                            .fill(palette.textSecondary.opacity(0.55))
                            .frame(width: 1.5, height: 7)
                    )
                    .shadow(color: palette.knobShadow, radius: 2.2, x: 0, y: 1.4)
                    .position(x: cx, y: geo.size.height * 0.5)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        let raw = Double((drag.location.x - capW * 0.5) / usable)
                        let next = max(0, min(1, raw))
                        value = next
                        let step = Int(round(next * 20))
                        if step != lastTickStep {
                            lastTickStep = step
                            TactileSoundEngine.shared.play(.sliderTick)
                        }
                    }
                    .onEnded { _ in lastTickStep = -1 }
            )
        }
        .frame(height: 22)
    }
}

// MARK: - V5 Back Panel Setting Row

struct V5ToggleRow: View {
    let title: String
    var subtitle: String? = nil
    @Binding var isOn: Bool
    let palette: V5Palette
    var tone: V5LedTone = .iceBlue
    var forceSound: Bool = false

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(palette.textPrimary)
                    .lineLimit(1)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.system(size: 10))
                        .foregroundStyle(palette.textSecondary)
                        .lineLimit(2)
                }
            }
            Spacer(minLength: 8)
            V5PillToggle(isOn: $isOn, palette: palette, tone: tone, forceSound: forceSound)
        }
        .padding(.vertical, subtitle == nil ? 6 : 8)
    }
}

// MARK: - Native 120Hz WindowServer Hardware Drag Surface (Zero SwiftUI Drag Overhead)

private final class V5NativeWindowDragNSView: NSView {
    override func mouseDown(with event: NSEvent) {
        window?.performDrag(with: event)
    }

    override var mouseDownCanMoveWindow: Bool { true }
}

struct V5NativeWindowDragView: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        V5NativeWindowDragNSView()
    }

    func updateNSView(_ nsView: NSView, context: Context) {}
}
