import AppKit
import CoreGraphics
import ImageIO

enum ResolvedHoliday: String, CaseIterable, Equatable, Identifiable {
    case normal = "base"
    case newYear = "newYear"
    case spring = "spring"
    case lantern = "lantern"
    case valentine = "valentine"
    case qingming = "qingming"
    case duanwu = "duanwu"
    case qixi = "qixi"
    case midAutumn = "midAutumn"
    case national = "national"
    case halloween = "halloween"
    case christmas = "christmas"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .normal: return "日常"
        case .newYear: return "元旦"
        case .spring: return "春节"
        case .lantern: return "元宵"
        case .valentine: return "情人节"
        case .qingming: return "清明"
        case .duanwu: return "端午"
        case .qixi: return "七夕"
        case .midAutumn: return "中秋"
        case .national: return "国庆"
        case .halloween: return "万圣"
        case .christmas: return "圣诞"
        }
    }

    var iconMode: HolidayIconMode {
        switch self {
        case .normal: return .off
        case .newYear: return .newYear
        case .spring: return .springFestival
        case .lantern: return .lanternFestival
        case .valentine: return .valentine
        case .qingming: return .qingming
        case .duanwu: return .duanwu
        case .qixi: return .qixi
        case .midAutumn: return .midAutumn
        case .national: return .nationalDay
        case .halloween: return .halloween
        case .christmas: return .christmas
        }
    }

    var tooltipBadge: String {
        switch self {
        case .normal: return ""
        default: return " · \(displayName)限定"
        }
    }
}

/// Renders crisp 22×20pt Retina macOS menu bar icons (Snow & Rain, Color & Apple Native Monochrome Template)
/// and automatically syncs the bundled FrostVeil.app application icon across all 12 seasonal states
/// (1 Base + 11 Solar/Chinese Lunar Festivals), cleanly expiring back to Base at midnight.
enum HolidayIconRenderer {

    private static var lastAppliedAppIconKey: String?
    private static var previewCache: [ResolvedHoliday: NSImage] = [:]

    /// Loads and caches a downsampled 80px Retina thumbnail of the bundled squircle icon
    /// for the Popover header & 12-icon gallery (saves ~45 MB vs decoding 12 full 1024px PNGs).
    static func previewIconImage(for holiday: ResolvedHoliday) -> NSImage? {
        if let cached = previewCache[holiday] {
            return cached
        }
        let url: URL?
        if holiday == .normal {
            url = Bundle.main.url(forResource: "AppIcon", withExtension: "icns")
        } else {
            url = Bundle.main.url(forResource: holiday.rawValue, withExtension: "png", subdirectory: "HolidayIcons")
        }
        let img: NSImage?
        if let url, let thumb = downsampledThumbnail(at: url, maxPixelSize: 80) {
            img = thumb
        } else if holiday == .normal {
            img = NSApp.applicationIconImage
        } else {
            img = nil
        }
        if let img {
            previewCache[holiday] = img
        }
        return img
    }

    private static func downsampledThumbnail(at url: URL, maxPixelSize: Int) -> NSImage? {
        let opts: [CFString: Any] = [kCGImageSourceShouldCache: false]
        guard let src = CGImageSourceCreateWithURL(url as CFURL, opts as CFDictionary) else { return nil }
        let thumbOpts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
        ]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, thumbOpts as CFDictionary) else { return nil }
        return NSImage(cgImage: cg, size: NSSize(width: 40, height: 40))
    }

    // MARK: - Holiday Calendar Resolver

    static func resolveHoliday(mode: HolidayIconMode, date: Date = Date()) -> ResolvedHoliday {
        switch mode {
        case .off: return .normal
        case .newYear: return .newYear
        case .springFestival: return .spring
        case .lanternFestival: return .lantern
        case .valentine: return .valentine
        case .qingming: return .qingming
        case .duanwu: return .duanwu
        case .qixi: return .qixi
        case .midAutumn: return .midAutumn
        case .nationalDay: return .national
        case .halloween: return .halloween
        case .christmas: return .christmas
        case .auto: return autoSeasonalHoliday(for: date)
        }
    }

    /// Full-year automatic holiday schedule (reverts cleanly to `.normal` outside every window):
    /// - New Year:         Dec 31 – Jan 3
    /// - Spring Festival:  Lunar Eve (腊月最后一天) – 正月初七
    /// - Lantern Festival: 正月十四 – 正月十六
    /// - Valentine's Day:  Feb 14
    /// - Qingming:         Apr 4 – Apr 6
    /// - Dragon Boat:      五月初四 – 五月初六
    /// - Qixi:             七月初七
    /// - Mid-Autumn:       八月十四 – 八月十六
    /// - National Day:     Oct 1 – Oct 7
    /// - Halloween:        Oct 30 – Nov 1
    /// - Christmas:        Dec 20 – Dec 28
    static func autoSeasonalHoliday(for date: Date) -> ResolvedHoliday {
        let greg = Calendar(identifier: .gregorian)
        let comps = greg.dateComponents([.month, .day], from: date)
        if let m = comps.month, let d = comps.day {
            if m == 12 && (20...28).contains(d) { return .christmas }
            if (m == 12 && d == 31) || (m == 1 && (1...3).contains(d)) { return .newYear }
            if m == 2 && d == 14 { return .valentine }
            if m == 4 && (4...6).contains(d) { return .qingming }
            if m == 10 && (1...7).contains(d) { return .national }
            if (m == 10 && (30...31).contains(d)) || (m == 11 && d == 1) { return .halloween }
        }

        let chinese = Calendar(identifier: .chinese)
        let lunar = chinese.dateComponents([.month, .day], from: date)
        let isLeap = lunar.isLeapMonth ?? false
        if !isLeap, let lm = lunar.month, let ld = lunar.day {
            if lm == 1 && (1...7).contains(ld) { return .spring }
            if lm == 1 && (14...16).contains(ld) { return .lantern }
            if lm == 5 && (4...6).contains(ld) { return .duanwu }
            if lm == 7 && ld == 7 { return .qixi }
            if lm == 8 && (14...16).contains(ld) { return .midAutumn }

            // Lunar New Year's Eve (accurately handles both 29-day and 30-day 12th lunar months)
            if lm == 12, let tomorrow = greg.date(byAdding: .day, value: 1, to: date) {
                let tLunar = chinese.dateComponents([.month, .day], from: tomorrow)
                if !(tLunar.isLeapMonth ?? false) && tLunar.month == 1 && tLunar.day == 1 {
                    return .spring
                }
            }
        }

        return .normal
    }

    // MARK: - Dynamic Application Icon Sync (.app Bundle + Dock/Runtime)

    static func syncApplicationIcon(for holiday: ResolvedHoliday) {
        let key = holiday.rawValue
        guard lastAppliedAppIconKey != key else { return }
        lastAppliedAppIconKey = key

        let bundlePath = Bundle.main.bundlePath
        let isAppBundle = bundlePath.hasSuffix(".app")
        let canWriteBundle = isAppBundle && FileManager.default.isWritableFile(atPath: bundlePath)

        if holiday == .normal {
            if let baseURL = Bundle.main.url(forResource: "AppIcon", withExtension: "icns"),
               let baseImg = NSImage(contentsOf: baseURL) {
                NSApp.applicationIconImage = baseImg
            } else {
                NSApp.applicationIconImage = nil
            }
            if canWriteBundle {
                NSWorkspace.shared.setIcon(nil, forFile: bundlePath, options: [])
            }
            return
        }

        if let url = Bundle.main.url(forResource: holiday.rawValue, withExtension: "png", subdirectory: "HolidayIcons"),
           let img = NSImage(contentsOf: url) {
            NSApp.applicationIconImage = img
            if canWriteBundle {
                NSWorkspace.shared.setIcon(img, forFile: bundlePath, options: [])
            }
        }
    }

    // MARK: - Menu Bar Icon Renderer (22×20pt Retina)

    static func renderMenuBarImage(
        weather: WeatherMode,
        isEnabled: Bool,
        holiday: ResolvedHoliday,
        menuBarStyle: HolidayMenuBarStyle,
        isDarkMenuBar: Bool
    ) -> NSImage {
        // Daily & disabled icons use the exact same 22×20pt custom vector glyph and crisp pure-white ink
        // as the holiday icons so stroke weight, brightness, and button width stay 100% identical.
        // Disabled state is expressed cleanly via dimmed button opacity (no harsh diagonal slash).
        let isMono = (holiday != .normal && menuBarStyle == .monochrome)
        let size = NSSize(width: 22, height: 20)
        let pxW = 44
        let pxH = 40

        // Pre-render once into a sharp 2x Retina bitmap rep instead of a dynamic drawingHandler closure,
        // avoiding repeated CoreGraphics vector redraws during macOS status-bar replicant updates.
        let image = NSImage(size: size)
        if let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: pxW,
            pixelsHigh: pxH,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) {
            rep.size = size
            NSGraphicsContext.saveGraphicsState()
            if let gCtx = NSGraphicsContext(bitmapImageRep: rep) {
                NSGraphicsContext.current = gCtx
                let ctx = gCtx.cgContext
                ctx.saveGState()
                ctx.translateBy(x: 0, y: size.height)
                ctx.scaleBy(x: 1.0, y: -1.0)
                ctx.setAllowsAntialiasing(true)
                ctx.setShouldAntialias(true)
                ctx.setLineCap(.round)
                ctx.setLineJoin(.round)

                let palette = Palette(isLightBar: !isDarkMenuBar, isMono: isMono)
                let shift = glyphShift(for: holiday)
                let scale: CGFloat = (holiday == .national) ? 0.96 : 1.0

                drawBaseGlyph(
                    ctx: ctx,
                    weather: weather,
                    dx: shift.x,
                    dy: shift.y,
                    scale: scale,
                    ink: palette.ink
                )

                drawHolidayAccent(
                    ctx: ctx,
                    holiday: holiday,
                    p: palette,
                    isLightBar: !isDarkMenuBar,
                    isMono: isMono
                )
                ctx.restoreGState()
            }
            NSGraphicsContext.restoreGraphicsState()
            image.addRepresentation(rep)
        }

        image.isTemplate = isMono
        return image
    }

    // MARK: - Palette

    private struct Palette {
        let ink: CGColor
        let inkSoft: CGColor
        let gold: CGColor
        let goldSoft: CGColor
        let red: CGColor
        let coral: CGColor
        let hatRed: CGColor
        let pink: CGColor
        let celadon: CGColor
        let pine: CGColor
        let amber: CGColor
        let lav: CGColor

        init(isLightBar: Bool, isMono: Bool) {
            func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1.0) -> CGColor {
                CGColor(colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!, components: [r/255.0, g/255.0, b/255.0, a])!
            }
            if isMono {
                let k = rgb(0, 0, 0, 1.0)
                let ks = rgb(0, 0, 0, 0.78)
                self.ink = k
                self.inkSoft = ks
                self.gold = k
                self.goldSoft = ks
                self.red = k
                self.coral = ks
                self.hatRed = k
                self.pink = k
                self.celadon = k
                self.pine = k
                self.amber = k
                self.lav = k
            } else {
                self.ink = isLightBar ? rgb(38, 41, 50, 0.96) : rgb(255, 255, 255, 0.99)
                self.inkSoft = isLightBar ? rgb(38, 41, 50, 0.68) : rgb(255, 255, 255, 0.78)
                self.gold = isLightBar ? rgb(217, 155, 38) : rgb(248, 212, 107)
                self.goldSoft = isLightBar ? rgb(232, 184, 75) : rgb(252, 232, 166)
                self.red = isLightBar ? rgb(207, 70, 56) : rgb(240, 106, 86)
                self.coral = isLightBar ? rgb(224, 104, 80) : rgb(255, 138, 112)
                self.hatRed = isLightBar ? rgb(214, 56, 56) : rgb(230, 70, 66)
                self.pink = isLightBar ? rgb(214, 106, 130) : rgb(242, 158, 176)
                self.celadon = isLightBar ? rgb(60, 155, 138) : rgb(140, 226, 206)
                self.pine = isLightBar ? rgb(46, 125, 100) : rgb(111, 212, 168)
                self.amber = isLightBar ? rgb(224, 125, 40) : rgb(246, 160, 72)
                self.lav = isLightBar ? rgb(142, 110, 200) : rgb(226, 200, 255)
            }
        }
    }

    private static func glyphShift(for holiday: ResolvedHoliday) -> CGPoint {
        switch holiday {
        case .national:
            return CGPoint(x: -1.6, y: 0.65)
        case .lantern, .spring, .qingming, .duanwu, .qixi, .halloween:
            return CGPoint(x: -1.1, y: 0.4)
        case .christmas:
            return CGPoint(x: -0.9, y: 0.5)
        case .normal, .newYear, .valentine, .midAutumn:
            return .zero
        }
    }

    // MARK: - Base Weather Glyph (Snowflake / Rain Cloud)

    private static func drawBaseGlyph(
        ctx: CGContext,
        weather: WeatherMode,
        dx: CGFloat,
        dy: CGFloat,
        scale: CGFloat,
        ink: CGColor
    ) {
        ctx.saveGState()
        ctx.setStrokeColor(ink)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)

        if weather == .snow {
            let cx = 11.0 + dx
            let cy = 10.2 + dy
            let r = 6.3 * scale
            ctx.translateBy(x: cx, y: cy)
            for i in 0..<6 {
                ctx.saveGState()
                ctx.rotate(by: CGFloat(i) * (.pi / 3.0))
                ctx.setLineWidth(1.32)
                ctx.beginPath()
                ctx.move(to: .zero)
                ctx.addLine(to: CGPoint(x: 0, y: -r))
                ctx.strokePath()

                ctx.setLineWidth(1.12)
                ctx.beginPath()
                ctx.move(to: CGPoint(x: -1.8 * scale, y: -4.7 * scale))
                ctx.addLine(to: CGPoint(x: 0, y: -3.3 * scale))
                ctx.addLine(to: CGPoint(x: 1.8 * scale, y: -4.7 * scale))
                ctx.strokePath()
                ctx.restoreGState()
            }
        } else {
            ctx.translateBy(x: dx, y: dy)
            ctx.setLineWidth(1.45)
            // Sleek cloud outline + 3 slanted rain streaks
            ctx.beginPath()
            ctx.move(to: CGPoint(x: 6.0, y: 13.0))
            ctx.addArc(center: CGPoint(x: 6.2, y: 10.5), radius: 2.5, startAngle: .pi * 0.5, endAngle: .pi * 1.48, clockwise: false)
            ctx.addArc(center: CGPoint(x: 10.6, y: 8.6), radius: 3.4, startAngle: .pi * 1.12, endAngle: .pi * 1.94, clockwise: false)
            ctx.addArc(center: CGPoint(x: 14.4, y: 10.6), radius: 2.4, startAngle: .pi * 1.54, endAngle: .pi * 0.5, clockwise: false)
            ctx.closePath()
            ctx.strokePath()

            ctx.setLineWidth(1.28)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: 7.8, y: 15.1)); ctx.addLine(to: CGPoint(x: 6.8, y: 17.3))
            ctx.move(to: CGPoint(x: 10.8, y: 15.3)); ctx.addLine(to: CGPoint(x: 9.8, y: 17.5))
            ctx.move(to: CGPoint(x: 13.7, y: 15.1)); ctx.addLine(to: CGPoint(x: 12.7, y: 17.3))
            ctx.strokePath()
        }

        ctx.restoreGState()
    }

    // MARK: - 11 Holiday Accents (Matching Locked menubar_icons_design.html)

    private static func drawHolidayAccent(
        ctx: CGContext,
        holiday: ResolvedHoliday,
        p: Palette,
        isLightBar: Bool,
        isMono: Bool
    ) {
        func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1.0) -> CGColor {
            CGColor(colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!, components: [r/255.0, g/255.0, b/255.0, a])!
        }

        switch holiday {
        case .normal:
            break

        case .newYear:
            // Two graceful 4-point warm-gold stars in upper-right
            drawFourPointStar(ctx: ctx, cx: 17.2, cy: 4.7, r: 2.85, k: 0.30, fill: p.gold)
            drawFourPointStar(ctx: ctx, cx: 19.8, cy: 8.7, r: 1.30, k: 0.22, fill: p.goldSoft)

        case .spring:
            // Petite cinnabar lantern with gold cord, caps, subtle ribs & tassel
            ctx.saveGState()
            ctx.setStrokeColor(p.gold)
            ctx.setLineWidth(0.9)
            ctx.beginPath(); ctx.move(to: CGPoint(x: 18.2, y: 1.6)); ctx.addLine(to: CGPoint(x: 18.2, y: 3.4)); ctx.strokePath()

            ctx.setFillColor(p.gold)
            ctx.addPath(CGPath(roundedRect: CGRect(x: 16.9, y: 3.0, width: 2.6, height: 1.0), cornerWidth: 0.4, cornerHeight: 0.4, transform: nil))
            ctx.fillPath()

            ctx.setFillColor(p.red)
            ctx.addPath(CGPath(roundedRect: CGRect(x: 15.7, y: 3.8, width: 5.0, height: 4.8), cornerWidth: 2.3, cornerHeight: 2.3, transform: nil))
            ctx.fillPath()

            // Inner vertical rib ellipse (punch out in monochrome so it reads crisply!)
            ctx.saveGState()
            if isMono {
                ctx.setBlendMode(.clear)
                ctx.setStrokeColor(rgb(0, 0, 0, 1))
            } else {
                ctx.setStrokeColor(rgb(130, 24, 18, 0.35))
            }
            ctx.setLineWidth(0.65)
            ctx.strokeEllipse(in: CGRect(x: 17.05, y: 4.0, width: 2.3, height: 4.4))
            ctx.restoreGState()

            ctx.setFillColor(p.gold)
            ctx.addPath(CGPath(roundedRect: CGRect(x: 16.9, y: 8.4, width: 2.6, height: 1.0), cornerWidth: 0.4, cornerHeight: 0.4, transform: nil))
            ctx.fillPath()

            ctx.setStrokeColor(p.gold)
            ctx.setLineWidth(0.95)
            ctx.beginPath(); ctx.move(to: CGPoint(x: 18.2, y: 9.4)); ctx.addLine(to: CGPoint(x: 18.2, y: 11.3)); ctx.strokePath()
            ctx.restoreGState()

        case .lantern:
            // Floating Kongming Sky Lantern (Hollow outline + inner flame dot in monochrome; glowing amber in color)
            ctx.saveGState()
            ctx.translateBy(x: 18.0, y: 4.9)
            let path = CGMutablePath()
            path.move(to: CGPoint(x: -2.2, y: -1.2))
            path.addCurve(to: CGPoint(x: 2.2, y: -1.2), control1: CGPoint(x: -2.2, y: -3.1), control2: CGPoint(x: 2.2, y: -3.1))
            path.addLine(to: CGPoint(x: 1.45, y: 2.4))
            path.addLine(to: CGPoint(x: -1.45, y: 2.4))
            path.closeSubpath()

            if isMono {
                ctx.setStrokeColor(p.ink)
                ctx.setLineWidth(1.05)
                ctx.addPath(path); ctx.strokePath()
                ctx.setFillColor(p.ink)
                ctx.fillEllipse(in: CGRect(x: -0.85, y: -0.25, width: 1.7, height: 1.7))
            } else {
                ctx.setFillColor(p.amber.copy(alpha: 0.24) ?? p.amber)
                ctx.fillEllipse(in: CGRect(x: -3.6, y: -3.2, width: 7.2, height: 7.2))
                ctx.setFillColor(p.amber)
                ctx.addPath(path); ctx.fillPath()
                ctx.setStrokeColor(p.goldSoft)
                ctx.setLineWidth(0.55)
                ctx.addPath(path); ctx.strokePath()
                ctx.setFillColor(rgb(255, 246, 212))
                ctx.fillEllipse(in: CGRect(x: -0.95, y: -0.05, width: 1.9, height: 1.9))
            }
            ctx.restoreGState()

        case .valentine:
            // Petite tilted rose-pink heart
            ctx.saveGState()
            ctx.translateBy(x: 17.7, y: 4.9)
            ctx.rotate(by: 14.0 * .pi / 180.0)
            drawHeart(ctx: ctx, scale: 1.0, fill: p.pink, stroke: nil, lineWidth: 0)
            ctx.restoreGState()

        case .qingming:
            // Tilted Song-celadon diamond kite + cross ribs + fluttering tail
            ctx.saveGState()
            ctx.translateBy(x: 18.0, y: 4.5)
            ctx.rotate(by: 22.0 * .pi / 180.0)

            let kp = CGMutablePath()
            kp.move(to: CGPoint(x: 0, y: -2.8))
            kp.addLine(to: CGPoint(x: 2.2, y: 0))
            kp.addLine(to: CGPoint(x: 0, y: 2.6))
            kp.addLine(to: CGPoint(x: -2.2, y: 0))
            kp.closeSubpath()

            ctx.setFillColor(p.celadon)
            ctx.addPath(kp); ctx.fillPath()
            if !isMono {
                ctx.setStrokeColor(rgb(255, 255, 255, 0.92))
                ctx.setLineWidth(0.42)
                ctx.addPath(kp); ctx.strokePath()
            }

            // Inner cross ribs (punched out in monochrome)
            ctx.saveGState()
            if isMono {
                ctx.setBlendMode(.clear)
                ctx.setStrokeColor(rgb(0, 0, 0, 1))
            } else {
                ctx.setStrokeColor(rgb(255, 255, 255, 0.65))
            }
            ctx.setLineWidth(0.5)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: 0, y: -2.2)); ctx.addLine(to: CGPoint(x: 0, y: 2.1))
            ctx.move(to: CGPoint(x: -1.7, y: 0)); ctx.addLine(to: CGPoint(x: 1.7, y: 0))
            ctx.strokePath()
            ctx.restoreGState()

            // Fluttering tail
            let tailColor: CGColor = isMono ? p.inkSoft : (isLightBar ? rgb(60, 155, 138) : rgb(226, 250, 244))
            ctx.setStrokeColor(tailColor)
            ctx.setLineWidth(0.8)
            let tp = CGMutablePath()
            tp.move(to: CGPoint(x: 0, y: 2.6))
            tp.addQuadCurve(to: CGPoint(x: 0.5, y: 5.0), control: CGPoint(x: -0.9, y: 4.0))
            tp.addQuadCurve(to: CGPoint(x: 0.3, y: 6.5), control: CGPoint(x: 1.4, y: 5.7))
            ctx.addPath(tp); ctx.strokePath()
            ctx.restoreGState()

        case .duanwu:
            // Twin sprouting mugwort leaves in upper-right
            ctx.saveGState()
            ctx.translateBy(x: 17.8, y: 6.2)
            ctx.setStrokeColor(p.pine)
            ctx.setLineWidth(0.9)
            ctx.beginPath(); ctx.move(to: CGPoint(x: 0, y: 0.8)); ctx.addLine(to: CGPoint(x: 0, y: -1.2)); ctx.strokePath()

            let leftLeaf = CGMutablePath()
            leftLeaf.move(to: CGPoint(x: 0, y: -0.2))
            leftLeaf.addCurve(to: CGPoint(x: -3.2, y: -2.6), control1: CGPoint(x: -0.3, y: -2.7), control2: CGPoint(x: -2.4, y: -3.4))
            leftLeaf.addCurve(to: CGPoint(x: 0, y: -0.2), control1: CGPoint(x: -3.2, y: -0.6), control2: CGPoint(x: -1.4, y: 0.1))
            leftLeaf.closeSubpath()
            ctx.setFillColor(p.pine); ctx.addPath(leftLeaf); ctx.fillPath()

            let rightLeaf = CGMutablePath()
            rightLeaf.move(to: CGPoint(x: 0, y: -0.6))
            rightLeaf.addCurve(to: CGPoint(x: 3.5, y: -3.1), control1: CGPoint(x: 0.4, y: -3.4), control2: CGPoint(x: 2.7, y: -4.1))
            rightLeaf.addCurve(to: CGPoint(x: 0, y: -0.6), control1: CGPoint(x: 3.4, y: -0.9), control2: CGPoint(x: 1.5, y: -0.1))
            rightLeaf.closeSubpath()
            ctx.setFillColor(isMono ? p.ink : p.celadon); ctx.addPath(rightLeaf); ctx.fillPath()
            ctx.restoreGState()

        case .qixi:
            // Twin nested romantic hearts (solid + hollow companion in monochrome; lavender + rose in color)
            ctx.saveGState()
            ctx.translateBy(x: 17.0, y: 4.3)
            ctx.rotate(by: -10.0 * .pi / 180.0)
            drawHeart(ctx: ctx, scale: 0.77, fill: p.lav, stroke: nil, lineWidth: 0)
            ctx.restoreGState()

            ctx.saveGState()
            ctx.translateBy(x: 19.5, y: 6.8)
            ctx.rotate(by: 14.0 * .pi / 180.0)
            if isMono {
                drawHeart(ctx: ctx, scale: 0.56, fill: nil, stroke: p.ink, lineWidth: 0.85)
            } else {
                drawHeart(ctx: ctx, scale: 0.56, fill: p.pink, stroke: nil, lineWidth: 0)
            }
            ctx.restoreGState()

        case .midAutumn:
            // Glowing harvest full moon + tiny osmanthus stardust
            ctx.saveGState()
            if !isMono {
                ctx.setFillColor(p.gold.copy(alpha: 0.24) ?? p.gold)
                ctx.fillEllipse(in: CGRect(x: 17.8 - 3.4, y: 4.8 - 3.4, width: 6.8, height: 6.8))
            }
            ctx.setFillColor(p.gold)
            ctx.fillEllipse(in: CGRect(x: 17.8 - 2.15, y: 4.8 - 2.15, width: 4.3, height: 4.3))
            ctx.setFillColor(p.goldSoft)
            ctx.fillEllipse(in: CGRect(x: 19.9 - 0.75, y: 8.7 - 0.75, width: 1.5, height: 1.5))
            ctx.restoreGState()

        case .national:
            // Locked B1: Open-core Chrysanthemum Bloom (7 tapered curving petals + micro spark dots)
            ctx.saveGState()
            ctx.translateBy(x: 17.5, y: 5.4)
            ctx.setFillColor(p.gold)
            ctx.fillEllipse(in: CGRect(x: -0.62, y: -0.62, width: 1.24, height: 1.24))

            let petals: [(CGFloat, CGFloat, CGFloat, CGFloat, CGFloat, CGFloat, CGFloat, CGColor)] = [
                (-0.4, -1.0, -1.2, -2.9, -2.5, -3.4, 0.40, p.red),
                ( 0.4, -1.0,  1.4, -3.1,  2.7, -3.3, 0.42, p.gold),
                ( 1.0, -0.5,  2.7, -1.7,  3.8, -0.6, 0.42, p.red),
                ( 1.0,  0.4,  2.6,  0.8,  3.2,  2.5, 0.40, p.gold),
                ( 0.3,  1.0,  1.1,  2.4,  1.0,  3.7, 0.38, p.coral),
                (-1.0, -0.4, -2.6, -1.4, -3.4, -0.3, 0.38, p.gold),
                (-0.8,  0.6, -1.9,  1.1, -2.1,  2.1, 0.35, p.red),
            ]
            for (sx, sy, cx, cy, ex, ey, hw, col) in petals {
                drawTaperedArc(ctx: ctx, sx: sx, sy: sy, cx: cx, cy: cy, ex: ex, ey: ey, halfW: hw, fill: col)
            }

            let dots: [(CGFloat, CGFloat, CGFloat, CGColor)] = [
                ( 0.2, -3.9, 0.48, p.goldSoft),
                ( 3.9, -2.1, 0.45, p.goldSoft),
                ( 2.5,  3.5, 0.45, p.red),
                (-3.3, -2.0, 0.42, p.goldSoft),
            ]
            for (dx, dy, r, col) in dots {
                ctx.setFillColor(col)
                ctx.fillEllipse(in: CGRect(x: dx - r, y: dy - r, width: r * 2, height: r * 2))
            }
            ctx.restoreGState()

        case .halloween:
            // Minimalist adorable little ghost (matches approved AppIcon & Menu Bar!)
            ctx.saveGState()
            ctx.translateBy(x: 18.0, y: 5.2)
            let gp = CGMutablePath()
            gp.move(to: CGPoint(x: -2.5, y: 2.5))
            gp.addLine(to: CGPoint(x: -2.5, y: -0.6))
            gp.addArc(center: CGPoint(x: 0, y: -0.6), radius: 2.5, startAngle: .pi, endAngle: 0, clockwise: false)
            gp.addLine(to: CGPoint(x: 2.5, y: 2.5))
            gp.addQuadCurve(to: CGPoint(x: 0.9, y: 2.5), control: CGPoint(x: 1.7, y: 1.6))
            gp.addQuadCurve(to: CGPoint(x: -0.9, y: 2.5), control: CGPoint(x: 0, y: 1.6))
            gp.addQuadCurve(to: CGPoint(x: -2.5, y: 2.5), control: CGPoint(x: -1.7, y: 1.6))
            gp.closeSubpath()

            ctx.setFillColor(isMono ? p.ink : rgb(255, 244, 228))
            ctx.addPath(gp); ctx.fillPath()
            if !isMono && isLightBar {
                ctx.setStrokeColor(rgb(58, 46, 82, 0.35))
                ctx.setLineWidth(0.4)
                ctx.addPath(gp); ctx.strokePath()
            }

            // Cute oval eyes (punched out cleanly in monochrome!)
            ctx.saveGState()
            if isMono {
                ctx.setBlendMode(.clear)
                ctx.setFillColor(rgb(0, 0, 0, 1))
            } else {
                ctx.setFillColor(rgb(58, 46, 82))
            }
            ctx.fillEllipse(in: CGRect(x: -0.85 - 0.55, y: -0.4 - 0.55, width: 1.1, height: 1.1))
            ctx.fillEllipse(in: CGRect(x:  0.85 - 0.55, y: -0.4 - 0.55, width: 1.1, height: 1.1))
            ctx.restoreGState()
            ctx.restoreGState()

        case .christmas:
            // Beloved Santa Hat perched jauntily on the upper-right snowflake arm
            ctx.saveGState()
            ctx.translateBy(x: 15.8, y: 5.4)
            ctx.rotate(by: 32.0 * .pi / 180.0)

            let cap = CGMutablePath()
            cap.move(to: CGPoint(x: -3.5, y: 0.6))
            cap.addCurve(to: CGPoint(x: 3.7, y: -0.8), control1: CGPoint(x: -2.6, y: -3.2), control2: CGPoint(x: 1.8, y: -3.6))
            cap.addCurve(to: CGPoint(x: 3.4, y: 0.6), control1: CGPoint(x: 2.9, y: 0.0), control2: CGPoint(x: 3.3, y: 0.4))
            cap.closeSubpath()
            ctx.setFillColor(p.hatRed)
            ctx.addPath(cap); ctx.fillPath()

            let cuffRect = CGRect(x: -3.9, y: 0.0, width: 7.6, height: 1.7)
            let cuffPath = CGPath(roundedRect: cuffRect, cornerWidth: 0.85, cornerHeight: 0.85, transform: nil)
            let pomRect = CGRect(x: 4.1 - 1.25, y: -0.8 - 1.25, width: 2.5, height: 2.5)

            if isMono {
                // Crisp clear gap around brim & pom-pom for Apple native template clarity
                ctx.saveGState()
                ctx.setBlendMode(.clear)
                ctx.setStrokeColor(rgb(0, 0, 0, 1))
                ctx.setLineWidth(0.95)
                ctx.addPath(cuffPath); ctx.strokePath()
                ctx.strokeEllipse(in: pomRect)
                ctx.restoreGState()

                ctx.setFillColor(p.ink)
                ctx.addPath(cuffPath); ctx.fillPath()
                ctx.fillEllipse(in: pomRect)
            } else {
                ctx.setFillColor(rgb(255, 255, 255, 0.99))
                ctx.addPath(cuffPath); ctx.fillPath()
                ctx.fillEllipse(in: pomRect)
                if isLightBar {
                    ctx.setStrokeColor(rgb(0, 0, 0, 0.18))
                    ctx.setLineWidth(0.35)
                    ctx.addPath(cuffPath); ctx.strokePath()
                    ctx.strokeEllipse(in: pomRect)
                }
            }
            ctx.restoreGState()
        }
    }

    // MARK: - Micro Geometry Helpers

    private static func drawFourPointStar(ctx: CGContext, cx: CGFloat, cy: CGFloat, r: CGFloat, k: CGFloat, fill: CGColor) {
        let p = CGMutablePath()
        p.move(to: CGPoint(x: cx, y: cy - r))
        p.addQuadCurve(to: CGPoint(x: cx + r, y: cy), control: CGPoint(x: cx + k, y: cy - k))
        p.addQuadCurve(to: CGPoint(x: cx, y: cy + r), control: CGPoint(x: cx + k, y: cy + k))
        p.addQuadCurve(to: CGPoint(x: cx - r, y: cy), control: CGPoint(x: cx - k, y: cy + k))
        p.addQuadCurve(to: CGPoint(x: cx, y: cy - r), control: CGPoint(x: cx - k, y: cy - k))
        p.closeSubpath()
        ctx.setFillColor(fill)
        ctx.addPath(p); ctx.fillPath()
    }

    private static func drawHeart(ctx: CGContext, scale: CGFloat, fill: CGColor?, stroke: CGColor?, lineWidth: CGFloat) {
        ctx.saveGState()
        ctx.scaleBy(x: scale, y: scale)
        let p = CGMutablePath()
        p.move(to: CGPoint(x: 0, y: 2.6))
        p.addCurve(to: CGPoint(x: -2.7, y: -0.9), control1: CGPoint(x: -0.3, y: 2.3), control2: CGPoint(x: -2.7, y: 0.7))
        p.addCurve(to: CGPoint(x: 0, y: -1.5), control1: CGPoint(x: -2.7, y: -2.35), control2: CGPoint(x: -0.6, y: -2.55))
        p.addCurve(to: CGPoint(x: 2.7, y: -0.9), control1: CGPoint(x: 0.6, y: -2.55), control2: CGPoint(x: 2.7, y: -2.35))
        p.addCurve(to: CGPoint(x: 0, y: 2.6), control1: CGPoint(x: 2.7, y: 0.7), control2: CGPoint(x: 0.3, y: 2.3))
        p.closeSubpath()
        if let f = fill {
            ctx.setFillColor(f)
            ctx.addPath(p); ctx.fillPath()
        }
        if let s = stroke, lineWidth > 0 {
            ctx.setStrokeColor(s)
            ctx.setLineWidth(lineWidth / scale)
            ctx.addPath(p); ctx.strokePath()
        }
        ctx.restoreGState()
    }

    private static func drawTaperedArc(
        ctx: CGContext,
        sx: CGFloat, sy: CGFloat,
        cx: CGFloat, cy: CGFloat,
        ex: CGFloat, ey: CGFloat,
        halfW: CGFloat,
        fill: CGColor
    ) {
        let dx = ex - sx
        let dy = ey - sy
        let len = max(hypot(dx, dy), 0.001)
        let nx = -dy / len * halfW
        let ny = dx / len * halfW
        let p = CGMutablePath()
        p.move(to: CGPoint(x: sx, y: sy))
        p.addQuadCurve(to: CGPoint(x: ex, y: ey), control: CGPoint(x: cx + nx, y: cy + ny))
        p.addQuadCurve(to: CGPoint(x: sx, y: sy), control: CGPoint(x: cx - nx, y: cy - ny))
        p.closeSubpath()
        ctx.setFillColor(fill)
        ctx.addPath(p); ctx.fillPath()
    }
}
