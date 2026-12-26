import AppKit
import CoreGraphics
import QuartzCore

/// Modular, pure GPU-accelerated Core Animation overlay for FrostVeil:
/// - Module 1 (B): Multi-depth fine bokeh snow (`CAEmitterLayer`)
/// - Module 2 (D): Sparse slow-spinning geometric 6-point ice crystals (`CAEmitterLayer`)
/// - Module 3 (B): Bottom frosted cold mist glow (`CAGradientLayer`)
/// - Module 4 (B): Symmetric corner cold haze (`CALayer` cached `CGImage`)
/// - Module 5 (D): Bottom-right breathing frost dust motes (`CABasicAnimation`)
/// - Module 6 (S4): Living soft-feathered snow pillows that gently bloom & melt (`CAAnimationGroup`)
final class SnowOverlayView: NSView {
    private let rootContainer = CALayer()

    // B: Bottom cold mist glow
    private let bottomMistLayer = CAGradientLayer()

    // B: Symmetric corner cold haze
    private let cornerHazeContainer = CALayer()
    private let hazeBRLayer = CALayer()
    private let hazeBLLayer = CALayer()

    // D: Bottom-right breathing frost dust
    private let cornerSparkleContainer = CALayer()
    private var sparkleLayers: [CALayer] = []

    // L3: Three-strata frosted snowbank + living soft pillows + twinkling 4-point crystal sparkles
    private let livingSnowContainer = CALayer()
    private let strataOuterMist = CAGradientLayer()
    private let strataMidIce = CAGradientLayer()
    private let strataCoreMilk = CAGradientLayer()
    private var pillowLayers: [CALayer] = []

    // Optional VisionOS frost rim along screen bottom
    private let organicBottomContainer = CALayer()
    private let bottomRimLayer = CALayer()

    private let snowStarsContainer = CALayer()
    private var snowStarLayers: [CALayer] = []
    private var pillowTimer: Timer?
    private var nextPillowIndex: Int = 0

    // Particles (B fine snow + D rotating crystals — pure GPU CABasicAnimation for instant full-screen distribution)
    private let particlesContainer = CALayer()
    private let particlesMask = CAGradientLayer()
    private let fineSnowContainer = CALayer()
    private let heroCrystalContainer = CALayer()
    private var fineSnowLayers: [CALayer] = []
    private var heroCrystalLayers: [CALayer] = []

    // Texture caches
    private var cachedDark: Bool?
    private var cachedScale: CGFloat = 0
    private var cachedPillowImage: CGImage?
    private var cachedHazeSize: CGSize = .zero

    private let bottomBandHeight: CGFloat = 220

    override var isOpaque: Bool { false }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        let backing = CALayer()
        backing.backgroundColor = NSColor.clear.cgColor
        self.layer = backing
        self.wantsLayer = true

        rootContainer.backgroundColor = NSColor.clear.cgColor
        backing.addSublayer(rootContainer)

        // Layer order (back to front): Mist -> Corner Haze -> Living Snow -> Corner Sparkle -> Snowflakes
        bottomMistLayer.startPoint = CGPoint(x: 0.5, y: 0.0)
        bottomMistLayer.endPoint = CGPoint(x: 0.5, y: 1.0)
        rootContainer.addSublayer(bottomMistLayer)

        cornerHazeContainer.backgroundColor = NSColor.clear.cgColor
        cornerHazeContainer.addSublayer(hazeBRLayer)
        cornerHazeContainer.addSublayer(hazeBLLayer)
        rootContainer.addSublayer(cornerHazeContainer)

        livingSnowContainer.backgroundColor = NSColor.clear.cgColor
        for g in [strataOuterMist, strataMidIce, strataCoreMilk] {
            g.startPoint = CGPoint(x: 0.5, y: 0.0)
            g.endPoint = CGPoint(x: 0.5, y: 1.0)
            livingSnowContainer.addSublayer(g)
        }
        snowStarsContainer.backgroundColor = NSColor.clear.cgColor
        rootContainer.addSublayer(livingSnowContainer)

        organicBottomContainer.backgroundColor = NSColor.clear.cgColor
        organicBottomContainer.addSublayer(bottomRimLayer)
        rootContainer.addSublayer(organicBottomContainer)

        rootContainer.addSublayer(snowStarsContainer)

        cornerSparkleContainer.backgroundColor = NSColor.clear.cgColor
        rootContainer.addSublayer(cornerSparkleContainer)

        particlesContainer.backgroundColor = NSColor.clear.cgColor
        fineSnowContainer.backgroundColor = NSColor.clear.cgColor
        heroCrystalContainer.backgroundColor = NSColor.clear.cgColor
        particlesContainer.addSublayer(fineSnowContainer)
        particlesContainer.addSublayer(heroCrystalContainer)
        particlesMask.startPoint = CGPoint(x: 0.5, y: 1.0)
        particlesMask.endPoint = CGPoint(x: 0.5, y: 0.0)
        particlesContainer.mask = particlesMask
        rootContainer.addSublayer(particlesContainer)

        rebuildAll(prewarm: true)
        startLivingSnowTimer()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        pillowTimer?.invalidate()
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        rebuildAll(prewarm: true)
    }

    func handleStateChanged() {
        let isDark = AppState.shared.resolvedIsDarkPalette
        let scale = backingScale()
        let paletteChanged = (cachedDark != isDark || cachedScale != scale)

        layoutLayers(animated: true)
        layoutOrganicBottom(animated: true)
        updateMistAndCushionColors()
        if paletteChanged {
            ensureTextures()
            rebuildSparkles()
            refreshPillowTextures()
            rebuildSnowStars()
        }
        rebuildPillowSizes()
        rebuildSnowStars()
        rebuildEmitters(prewarm: false)
        applyVisibility(animated: true)
    }

    func handleAppearanceChanged() {
        cachedDark = nil
        handleStateChanged()
    }

    private func rebuildAll(prewarm: Bool) {
        guard bounds.width > 1, bounds.height > 1 else { return }
        layoutLayers(animated: false)
        layoutOrganicBottom(animated: false)
        ensureTextures()
        updateMistAndCushionColors()
        rebuildSparkles()
        rebuildLivingPillows()
        rebuildSnowStars()
        rebuildEmitters(prewarm: prewarm)
        applyVisibility(animated: false)
    }

    private func backingScale() -> CGFloat {
        window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2.0
    }

    // MARK: - Visibility & Layout

    private func isSnowActive() -> Bool {
        let s = AppState.shared
        return s.isEnabled && s.weatherMode == .snow
    }

    private func applyVisibility(animated: Bool) {
        let state = AppState.shared
        let active = isSnowActive()
        CATransaction.begin()
        CATransaction.setDisableActions(!animated)
        CATransaction.setAnimationDuration(0.38)
        CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeInEaseOut))

        rootContainer.opacity = active ? 1.0 : 0.0
        bottomMistLayer.opacity = state.showBottomMist ? 1.0 : 0.0
        cornerHazeContainer.opacity = state.showCornerHaze ? 1.0 : 0.0
        cornerSparkleContainer.opacity = state.showCornerSparkle ? 1.0 : 0.0
        livingSnowContainer.opacity = state.showLivingSnow ? 1.0 : 0.0
        organicBottomContainer.opacity = 0.0
        snowStarsContainer.opacity = state.showSnowStars ? 1.0 : 0.0

        fineSnowContainer.opacity = state.showFineSnow ? 1.0 : 0.0
        heroCrystalContainer.opacity = state.showHeroCrystals ? 1.0 : 0.0

        CATransaction.commit()
    }

    private func layoutLayers(animated: Bool) {
        guard bounds.width > 1, bounds.height > 1 else { return }
        let state = AppState.shared
        let k = state.driftThickness.heightScale
        let richness = state.driftThickness.richnessScale

        CATransaction.begin()
        CATransaction.setDisableActions(!animated)
        CATransaction.setAnimationDuration(0.30)

        rootContainer.frame = bounds
        cornerHazeContainer.frame = bounds
        cornerSparkleContainer.frame = bounds
        let livingH = max(84, ceil(68 * k + 24))
        livingSnowContainer.frame = CGRect(x: 0, y: 0, width: bounds.width, height: livingH)
        organicBottomContainer.frame = CGRect(x: 0, y: 0, width: bounds.width, height: max(96, livingH))
        snowStarsContainer.frame = livingSnowContainer.bounds

        // Scheme B: Bottom cold mist band
        bottomMistLayer.frame = CGRect(x: 0, y: 0, width: bounds.width, height: 38 * k)

        // L3: Three progressive translucent strata (cold mist -> ice snow layer -> milky core)
        strataOuterMist.frame = CGRect(x: 0, y: 0, width: bounds.width, height: 46 * k)
        strataMidIce.frame = CGRect(x: 0, y: 0, width: bounds.width, height: 26 * k)
        strataCoreMilk.frame = CGRect(x: 0, y: 0, width: bounds.width, height: 14 * k)
        strataOuterMist.opacity = min(1.0, richness)
        strataMidIce.opacity = min(1.0, richness)
        strataCoreMilk.opacity = min(1.0, richness)

        // Scheme B: Symmetric corner cold haze
        let cornerW = min(300, max(200, bounds.width * 0.21))
        let cornerH = min(195, max(130, cornerW * 0.65))
        hazeBRLayer.frame = CGRect(x: bounds.width - cornerW, y: 0, width: cornerW, height: cornerH)
        hazeBRLayer.transform = CATransform3DIdentity

        hazeBLLayer.frame = CGRect(x: 0, y: 0, width: cornerW, height: cornerH)
        hazeBLLayer.transform = CATransform3DMakeScale(-1, 1, 1)

        // Particles container & smooth atmospheric vertical mask
        let activeHeight: CGFloat = (state.displayMode == .bottomEdge)
            ? min(bounds.height, bottomBandHeight)
            : bounds.height

        particlesContainer.frame = CGRect(x: 0, y: 0, width: bounds.width, height: activeHeight)
        particlesMask.frame = particlesContainer.bounds
        fineSnowContainer.frame = particlesContainer.bounds
        heroCrystalContainer.frame = particlesContainer.bounds

        let topFade: NSNumber = (state.displayMode == .bottomEdge) ? 0.42 : 0.09
        let bottomFade: NSNumber = (state.displayMode == .bottomEdge) ? 0.93 : 0.98
        particlesMask.colors = [
            NSColor.clear.cgColor,
            NSColor.white.cgColor,
            NSColor.white.cgColor,
            NSColor(white: 1.0, alpha: 0.14).cgColor,
        ]
        particlesMask.locations = [0.0, topFade, bottomFade, 1.0]

        CATransaction.commit()
    }

    private func layoutOrganicBottom(animated: Bool) {
        guard bounds.width > 1 else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(!animated)
        bottomRimLayer.isHidden = true
        CATransaction.commit()
    }

    private func updateMistAndCushionColors() {
        let isDark = AppState.shared.resolvedIsDarkPalette
        let r = CGFloat(AppState.shared.driftThickness.richnessScale)

        CATransaction.begin()
        CATransaction.setDisableActions(true)

        // Scheme B: Bottom frosted cold mist gradient (bottom -> top)
        bottomMistLayer.colors = isDark
            ? [
                CGColor(red: 0.88, green: 0.94, blue: 1.00, alpha: min(0.42, 0.26 * r)),
                CGColor(red: 0.80, green: 0.90, blue: 1.00, alpha: min(0.20, 0.10 * r)),
                CGColor(red: 0.80, green: 0.90, blue: 1.00, alpha: 0.00),
            ]
            : [
                CGColor(red: 0.63, green: 0.80, blue: 0.99, alpha: min(0.46, 0.30 * r)),
                CGColor(red: 0.62, green: 0.79, blue: 0.99, alpha: min(0.22, 0.11 * r)),
                CGColor(red: 0.58, green: 0.77, blue: 0.99, alpha: 0.00),
            ]
        bottomMistLayer.locations = [0.0, 0.45, 1.0]

        // L3: Pure contourless feathered frosted mist strata (zero hard lines, zero sticker edge)
        strataOuterMist.colors = isDark
            ? [
                CGColor(red: 0.65, green: 0.82, blue: 0.98, alpha: min(0.40, 0.24 * r)),
                CGColor(red: 0.65, green: 0.82, blue: 0.98, alpha: min(0.18, 0.10 * r)),
                CGColor(red: 0.65, green: 0.82, blue: 0.98, alpha: 0.00),
            ]
            : [
                CGColor(red: 0.54, green: 0.74, blue: 0.96, alpha: min(0.40, 0.24 * r)),
                CGColor(red: 0.58, green: 0.77, blue: 0.96, alpha: min(0.18, 0.10 * r)),
                CGColor(red: 0.58, green: 0.77, blue: 0.96, alpha: 0.00),
            ]
        strataOuterMist.locations = [0.0, 0.48, 1.0]

        strataMidIce.colors = isDark
            ? [
                CGColor(red: 0.84, green: 0.92, blue: 1.00, alpha: min(0.56, 0.36 * r)),
                CGColor(red: 0.82, green: 0.90, blue: 1.00, alpha: min(0.28, 0.16 * r)),
                CGColor(red: 0.82, green: 0.90, blue: 1.00, alpha: 0.00),
            ]
            : [
                CGColor(red: 0.66, green: 0.82, blue: 0.98, alpha: min(0.58, 0.38 * r)),
                CGColor(red: 0.70, green: 0.84, blue: 0.99, alpha: min(0.28, 0.16 * r)),
                CGColor(red: 0.70, green: 0.84, blue: 0.99, alpha: 0.00),
            ]
        strataMidIce.locations = [0.0, 0.45, 1.0]

        strataCoreMilk.colors = isDark
            ? [
                CGColor(red: 0.96, green: 0.98, blue: 1.00, alpha: min(0.80, 0.56 * r)),
                CGColor(red: 0.92, green: 0.96, blue: 1.00, alpha: min(0.40, 0.24 * r)),
                CGColor(red: 0.92, green: 0.96, blue: 1.00, alpha: 0.00),
            ]
            : [
                CGColor(red: 0.86, green: 0.93, blue: 1.00, alpha: min(0.84, 0.62 * r)),
                CGColor(red: 0.78, green: 0.88, blue: 0.99, alpha: min(0.42, 0.26 * r)),
                CGColor(red: 0.78, green: 0.88, blue: 0.99, alpha: 0.00),
            ]
        strataCoreMilk.locations = [0.0, 0.45, 1.0]

        CATransaction.commit()
    }

    // MARK: - Cached Retina Textures (Haze + S4 Snow Pillow)

    private func ensureTextures() {
        guard bounds.width > 1, bounds.height > 1 else { return }
        let isDark = AppState.shared.resolvedIsDarkPalette
        let scale = backingScale()

        let cornerW = min(300, max(200, bounds.width * 0.21))
        let cornerH = min(195, max(130, cornerW * 0.65))
        let cornerSize = CGSize(width: cornerW, height: cornerH)

        if cachedDark == isDark && cachedScale == scale && cachedHazeSize == cornerSize && cachedPillowImage != nil {
            return
        }

        let hazeImg = FrostRenderer.renderCornerHaze(size: cornerSize, scale: scale, isDark: isDark)
        let pillowImg = FrostRenderer.renderLivingSnowPillow(size: CGSize(width: 220, height: 34), scale: scale, isDark: isDark)

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        hazeBRLayer.contents = hazeImg
        hazeBRLayer.contentsScale = scale
        hazeBLLayer.contents = hazeImg
        hazeBLLayer.contentsScale = scale
        CATransaction.commit()

        cachedPillowImage = pillowImg
        cachedDark = isDark
        cachedScale = scale
        cachedHazeSize = cornerSize
    }

    // MARK: - Module D: Bottom-Right Breathing Frost Dust (0% CPU GPU CABasicAnimation)

    private func rebuildSparkles() {
        guard bounds.width > 1, bounds.height > 1 else { return }
        sparkleLayers.forEach { $0.removeFromSuperlayer() }
        sparkleLayers.removeAll()

        let isDark = AppState.shared.resolvedIsDarkPalette
        let scale = backingScale()
        let maxR = min(220, max(150, bounds.width * 0.14))
        var rng = SplitMix64(seed: 0xD057808)

        let dotImg = makeSparkleDotSprite(scale: scale, isDark: isDark)

        for i in 0..<18 {
            let ang = CGFloat.pi * rng.range(0.54, 0.97)
            let dist = pow(rng.range(0.08, 1.0), 1.15) * maxR
            let x = bounds.width + cos(ang) * dist
            let y = sin(ang) * dist
            let falloff = max(0.15, 1.0 - dist / maxR)
            let size = rng.range(3.2, 6.2)

            let dot = CALayer()
            dot.bounds = CGRect(x: 0, y: 0, width: size, height: size)
            dot.position = CGPoint(x: x, y: y)
            dot.contents = dotImg
            dot.contentsScale = scale
            dot.opacity = Float(0.18 * falloff)

            let pulse = CABasicAnimation(keyPath: "opacity")
            pulse.fromValue = Float(0.12 * falloff)
            pulse.toValue = Float((isDark ? 0.72 : 0.66) * falloff)
            pulse.duration = Double(rng.range(2.2, 4.4))
            pulse.autoreverses = true
            pulse.repeatCount = .infinity
            pulse.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            pulse.beginTime = CACurrentMediaTime() - Double(i) * 0.35
            dot.add(pulse, forKey: "breathe")

            cornerSparkleContainer.addSublayer(dot)
            sparkleLayers.append(dot)
        }
    }

    private func makeSparkleDotSprite(scale: CGFloat, isDark: Bool) -> CGImage? {
        let pt: CGFloat = 10
        let px = max(4, Int(ceil(pt * scale)))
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
        let c = CGPoint(x: pt * 0.5, y: pt * 0.5)
        let rgb: (CGFloat, CGFloat, CGFloat) = isDark ? (0.94, 0.98, 1.0) : (0.43, 0.66, 0.94)
        if let grad = CGGradient(
            colorsSpace: cs,
            colors: [
                CGColor(red: 1, green: 1, blue: 1, alpha: 0.95),
                CGColor(red: rgb.0, green: rgb.1, blue: rgb.2, alpha: 0.72),
                CGColor(red: rgb.0, green: rgb.1, blue: rgb.2, alpha: 0.0),
            ] as CFArray,
            locations: [0.0, 0.38, 1.0]
        ) {
            ctx.drawRadialGradient(grad, startCenter: c, startRadius: 0, endCenter: c, endRadius: pt * 0.48, options: [])
        }
        return ctx.makeImage()
    }

    // MARK: - Module S4: Living Soft-Feathered Snow Pillows (Gentle Bloom & Slow Melt on GPU)

    private func rebuildLivingPillows() {
        guard bounds.width > 1 else { return }
        pillowLayers.forEach { $0.removeFromSuperlayer() }
        pillowLayers.removeAll()

        let count = max(14, min(24, Int(bounds.width / 82)))
        let k = AppState.shared.driftThickness.heightScale
        let scale = backingScale()

        CATransaction.begin()
        CATransaction.setDisableActions(true)

        for i in 0..<count {
            let layer = CALayer()
            // Anchor on bottom edge so vertical scale grows smoothly upward from screen floor
            layer.anchorPoint = CGPoint(x: 0.5, y: 0.0)
            layer.contents = cachedPillowImage
            layer.contentsScale = scale

            let baseW = CGFloat.random(in: 140...260)
            let baseH = CGFloat.random(in: 18...30) * k
            let t = (CGFloat(i) + CGFloat.random(in: 0.15...0.85)) / CGFloat(count)
            layer.bounds = CGRect(x: 0, y: 0, width: baseW, height: baseH)
            layer.position = CGPoint(x: t * bounds.width, y: 0)
            layer.opacity = Float.random(in: 0.40...0.88)

            livingSnowContainer.addSublayer(layer)
            pillowLayers.append(layer)

            // Seed gentle initial living cycle staggered across the bottom edge
            animateLivingPillow(layer, delayOffset: Double.random(in: 0...9.0))
        }

        CATransaction.commit()
    }

    private func refreshPillowTextures() {
        let scale = backingScale()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for p in pillowLayers {
            p.contents = cachedPillowImage
            p.contentsScale = scale
        }
        CATransaction.commit()
    }

    private func rebuildPillowSizes() {
        let k = AppState.shared.driftThickness.heightScale
        CATransaction.begin()
        CATransaction.setAnimationDuration(0.35)
        for p in pillowLayers {
            let w = p.bounds.width
            let baseH = CGFloat.random(in: 18...30) * k
            p.bounds = CGRect(x: 0, y: 0, width: w, height: baseH)
        }
        CATransaction.commit()
    }

    // MARK: - L3 Signature: Twinkling 4-Point Ice-Crystal Sparkles Along the Snowbank (0% CPU GPU)

    private func rebuildSnowStars() {
        guard bounds.width > 1 else { return }
        snowStarLayers.forEach { $0.removeFromSuperlayer() }
        snowStarLayers.removeAll()

        let isDark = AppState.shared.resolvedIsDarkPalette
        let scale = backingScale()
        let k = AppState.shared.driftThickness.heightScale
        let starImg = makeFourPointStarSprite(scale: scale, isDark: isDark)
        let count = max(16, Int(bounds.width / 82))
        var rng = SplitMix64(seed: 0x13C57A2)
        let now = CACurrentMediaTime()

        CATransaction.begin()
        CATransaction.setDisableActions(true)

        for i in 0..<count {
            let t = (CGFloat(i) + rng.range(0.15, 0.85)) / CGFloat(count)
            let x = t * bounds.width
            let y = rng.range(4.0, max(10.0, 24.0 * k))
            let sz = rng.range(7.0, 14.0)

            let star = CALayer()
            star.contents = starImg
            star.contentsScale = scale
            star.bounds = CGRect(x: 0, y: 0, width: sz, height: sz)
            star.position = CGPoint(x: x, y: y)
            star.opacity = 0.0

            let dur = Double(rng.range(2.6, 5.2))
            let offset = Double(rng.range(0, CGFloat(dur)))

            let opAnim = CAKeyframeAnimation(keyPath: "opacity")
            opAnim.values = [0.04, 0.08, isDark ? 0.94 : 0.90, 0.12, 0.04]
            opAnim.keyTimes = [0.0, 0.25, 0.50, 0.78, 1.0]
            opAnim.timingFunctions = [
                CAMediaTimingFunction(name: .easeInEaseOut),
                CAMediaTimingFunction(name: .easeOut),
                CAMediaTimingFunction(name: .easeIn),
                CAMediaTimingFunction(name: .easeInEaseOut),
            ]

            let scAnim = CAKeyframeAnimation(keyPath: "transform.scale")
            scAnim.values = [0.55, 0.65, 1.15, 0.65, 0.55]
            scAnim.keyTimes = [0.0, 0.25, 0.50, 0.78, 1.0]

            let grp = CAAnimationGroup()
            grp.animations = [opAnim, scAnim]
            grp.duration = dur
            grp.repeatCount = .infinity
            grp.beginTime = now - offset
            grp.isRemovedOnCompletion = false
            star.add(grp, forKey: "starTwinkle")

            snowStarsContainer.addSublayer(star)
            snowStarLayers.append(star)
        }

        CATransaction.commit()
    }

    private func makeFourPointStarSprite(scale: CGFloat, isDark: Bool) -> CGImage? {
        let pt: CGFloat = 18
        let px = max(8, Int(ceil(pt * scale)))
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
        let c = CGPoint(x: pt * 0.5, y: pt * 0.5)
        let r = pt * 0.42

        // Soft glowing frost halo behind the 4-point sparkle
        if let grad = CGGradient(
            colorsSpace: cs,
            colors: isDark
                ? [
                    CGColor(red: 1, green: 1, blue: 1, alpha: 0.62),
                    CGColor(red: 0.80, green: 0.92, blue: 1.0, alpha: 0.20),
                    CGColor(red: 0.80, green: 0.92, blue: 1.0, alpha: 0.0),
                ] as CFArray
                : [
                    CGColor(red: 0.52, green: 0.74, blue: 0.98, alpha: 0.55),
                    CGColor(red: 0.68, green: 0.84, blue: 0.99, alpha: 0.18),
                    CGColor(red: 0.68, green: 0.84, blue: 0.99, alpha: 0.0),
                ] as CFArray,
            locations: [0.0, 0.45, 1.0]
        ) {
            ctx.drawRadialGradient(grad, startCenter: c, startRadius: 0, endCenter: c, endRadius: pt * 0.48, options: [])
        }

        // Crisp 4-point diamond star
        ctx.beginPath()
        ctx.move(to: CGPoint(x: c.x, y: c.y - r))
        ctx.addQuadCurve(to: CGPoint(x: c.x + r, y: c.y), control: c)
        ctx.addQuadCurve(to: CGPoint(x: c.x, y: c.y + r), control: c)
        ctx.addQuadCurve(to: CGPoint(x: c.x - r, y: c.y), control: c)
        ctx.addQuadCurve(to: CGPoint(x: c.x, y: c.y - r), control: c)
        ctx.closePath()
        ctx.setFillColor(red: 1, green: 1, blue: 1, alpha: 0.96)
        ctx.fillPath()

        return ctx.makeImage()
    }

    private func startLivingSnowTimer() {
        pillowTimer?.invalidate()
        // Lightweight timer firing once every 1.9 seconds (0% CPU impact) to bloom a fresh landing snow pillow
        let t = Timer(timeInterval: 1.9, repeats: true) { [weak self] _ in
            self?.triggerNextLivingSnowBloom()
        }
        RunLoop.main.add(t, forMode: .common)
        pillowTimer = t
    }

    private func triggerNextLivingSnowBloom() {
        let state = AppState.shared
        guard isSnowActive(), state.showLivingSnow, !pillowLayers.isEmpty, bounds.width > 1 else { return }

        let idx = nextPillowIndex % pillowLayers.count
        nextPillowIndex += 1
        let layer = pillowLayers[idx]
        let k = state.driftThickness.heightScale

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let newW = CGFloat.random(in: 145...270)
        let newH = CGFloat.random(in: 18...31) * k
        let newX = CGFloat.random(in: (bounds.width * 0.03)...(bounds.width * 0.97))
        layer.bounds = CGRect(x: 0, y: 0, width: newW, height: newH)
        layer.position = CGPoint(x: newX, y: 0)
        CATransaction.commit()

        animateLivingPillow(layer, delayOffset: 0)
    }

    /// Runs a single silky GPU keyframe cycle: soft snow bloom (~2.8s) -> brief linger -> gradual warm melt (~13s).
    private func animateLivingPillow(_ layer: CALayer, delayOffset: Double) {
        layer.removeAnimation(forKey: "livingBloom")

        let totalDuration = Double.random(in: 14.0...20.0)

        let opacityAnim = CAKeyframeAnimation(keyPath: "opacity")
        opacityAnim.values = [0.06, 0.84, 0.72, 0.28, 0.08]
        opacityAnim.keyTimes = [0.0, 0.16, 0.34, 0.76, 1.0]
        opacityAnim.timingFunctions = [
            CAMediaTimingFunction(name: .easeOut),
            CAMediaTimingFunction(name: .easeInEaseOut),
            CAMediaTimingFunction(name: .easeInEaseOut),
            CAMediaTimingFunction(name: .easeIn),
        ]

        let scaleYAnim = CAKeyframeAnimation(keyPath: "transform.scale.y")
        scaleYAnim.values = [0.35, 1.05, 0.96, 0.62, 0.38]
        scaleYAnim.keyTimes = [0.0, 0.18, 0.36, 0.78, 1.0]
        scaleYAnim.timingFunctions = [
            CAMediaTimingFunction(name: .easeOut),
            CAMediaTimingFunction(name: .easeInEaseOut),
            CAMediaTimingFunction(name: .easeInEaseOut),
            CAMediaTimingFunction(name: .easeIn),
        ]

        let group = CAAnimationGroup()
        group.animations = [opacityAnim, scaleYAnim]
        group.duration = totalDuration
        group.fillMode = .forwards
        group.isRemovedOnCompletion = false
        if delayOffset > 0 {
            group.beginTime = CACurrentMediaTime() - delayOffset
        }

        layer.add(group, forKey: "livingBloom")
    }

    // MARK: - Module B (Fine Bokeh Snow) & Module D (Rotating Crystals) — Instant Full-Screen GPU Layers

    private func rebuildEmitters(prewarm: Bool) {
        guard bounds.width > 1, bounds.height > 1 else { return }
        let state = AppState.shared
        let active = isSnowActive()

        CATransaction.begin()
        CATransaction.setDisableActions(true)

        fineSnowLayers.forEach { $0.removeFromSuperlayer() }
        fineSnowLayers.removeAll()
        heroCrystalLayers.forEach { $0.removeFromSuperlayer() }
        heroCrystalLayers.removeAll()

        guard active else {
            CATransaction.commit()
            return
        }

        let isDark = state.resolvedIsDarkPalette
        let scale = backingScale()
        let activeH: CGFloat = (state.displayMode == .bottomEdge)
            ? min(bounds.height, bottomBandHeight)
            : bounds.height

        let densityScale = CGFloat(state.density.densityScale)
        let speedScale = state.density.speedScale * state.snowSpeed.multiplier
        let widthFactor = max(0.70, bounds.width / 1440.0)
        let now = CACurrentMediaTime()

        // 1. Fine Snow + Soft Bokeh (instant full-height distribution, zero dying mid-screen)
        if state.showFineSnow {
            let distantRGB: (CGFloat, CGFloat, CGFloat) = isDark ? (0.86, 0.93, 1.00) : (0.50, 0.70, 0.93)
            let midRGB: (CGFloat, CGFloat, CGFloat) = isDark ? (0.95, 0.98, 1.00) : (0.44, 0.66, 0.91)
            let nearRGB: (CGFloat, CGFloat, CGFloat) = isDark ? (0.84, 0.92, 1.00) : (0.56, 0.76, 0.96)

            let sprites: [CGImage?] = [
                makeSnowSprite(depthLayer: 0, rgb: distantRGB, isDark: isDark, scale: scale),
                makeSnowSprite(depthLayer: 1, rgb: midRGB, isDark: isDark, scale: scale),
                makeSnowSprite(depthLayer: 2, rgb: nearRGB, isDark: isDark, scale: scale),
            ]

            let baseTotal: CGFloat = (state.displayMode == .bottomEdge) ? 26.0 : 54.0
            let count = max(14, Int(round(baseTotal * densityScale * widthFactor)))
            let travelY = activeH + 36.0

            for i in 0..<count {
                let roll = Double(i % 10) / 10.0
                let depth = roll < 0.48 ? 0 : (roll < 0.82 ? 1 : 2)
                let ptSize: CGFloat = depth == 0 ? CGFloat.random(in: 7.0...9.5)
                    : (depth == 1 ? CGFloat.random(in: 9.0...12.5) : CGFloat.random(in: 13.0...18.5))
                let baseSpeed: CGFloat = depth == 0 ? CGFloat.random(in: 14.0...20.0)
                    : (depth == 1 ? CGFloat.random(in: 21.0...29.0) : CGFloat.random(in: 27.0...36.0))
                let speed = baseSpeed * speedScale
                let duration = max(1.8, Double(travelY / speed))

                let layer = CALayer()
                layer.contents = sprites[depth]
                layer.contentsScale = scale
                layer.bounds = CGRect(x: 0, y: 0, width: ptSize, height: ptSize)

                let baseX = CGFloat.random(in: 0...bounds.width)
                let windDrift = CGFloat.random(in: 24...72)
                layer.position = CGPoint(x: baseX, y: activeH + 18)
                layer.opacity = depth == 0
                    ? Float.random(in: (isDark ? 0.36 : 0.40)...(isDark ? 0.58 : 0.62))
                    : (depth == 1
                        ? Float.random(in: (isDark ? 0.56 : 0.58)...(isDark ? 0.82 : 0.80))
                        : Float.random(in: (isDark ? 0.34 : 0.38)...(isDark ? 0.56 : 0.58)))

                // Vertical full-screen fall (staggered negative beginTime guarantees instant full-screen coverage!)
                let fallY = CABasicAnimation(keyPath: "position.y")
                fallY.fromValue = activeH + 18
                fallY.toValue = -18
                fallY.duration = duration
                fallY.repeatCount = .infinity
                fallY.beginTime = now - Double.random(in: 0...duration)
                fallY.isRemovedOnCompletion = false
                layer.add(fallY, forKey: "fallY")

                // Gentle prevailing wind drift along X
                let driftX = CABasicAnimation(keyPath: "position.x")
                driftX.fromValue = baseX
                driftX.toValue = baseX + windDrift
                driftX.duration = duration
                driftX.repeatCount = .infinity
                driftX.beginTime = fallY.beginTime
                driftX.isRemovedOnCompletion = false
                layer.add(driftX, forKey: "driftX")

                // Organic sinusoidal horizontal sway
                let swayAmp = CGFloat.random(in: 8...22)
                let sway = CABasicAnimation(keyPath: "transform.translation.x")
                sway.fromValue = -swayAmp
                sway.toValue = swayAmp
                sway.duration = Double.random(in: 3.0...5.6)
                sway.autoreverses = true
                sway.repeatCount = .infinity
                sway.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                sway.beginTime = now - Double.random(in: 0...5.0)
                sway.isRemovedOnCompletion = false
                layer.add(sway, forKey: "sway")

                fineSnowContainer.addSublayer(layer)
                fineSnowLayers.append(layer)
            }
        }

        // 2. Rotating 6-Point Hero Ice Crystals (instant full-screen coverage + adjustable frequency!)
        if state.showHeroCrystals {
            let crystalSprite = FrostRenderer.renderCrystalSprite(ptSize: 24, scale: scale, isDark: isDark)
            let modeScale: CGFloat = (state.displayMode == .bottomEdge) ? 0.65 : 1.0
            let count = max(3, Int(round(CGFloat(state.crystalFrequency.concurrentCount) * modeScale * widthFactor)))
            let travelY = activeH + 44.0

            for i in 0..<count {
                let ptSize = CGFloat.random(in: 17.0...27.0)
                let speed = CGFloat.random(in: 19.0...28.0) * speedScale
                let duration = max(2.0, Double(travelY / speed))

                let layer = CALayer()
                layer.contents = crystalSprite
                layer.contentsScale = scale
                layer.bounds = CGRect(x: 0, y: 0, width: ptSize, height: ptSize)

                let baseX = CGFloat.random(in: (bounds.width * 0.03)...(bounds.width * 0.97))
                layer.position = CGPoint(x: baseX, y: activeH + 22)
                layer.opacity = Float.random(in: (isDark ? 0.46 : 0.48)...(isDark ? 0.72 : 0.72))

                // Stagger evenly across full screen height immediately!
                let phaseFrac = (Double(i) + Double.random(in: 0.1...0.9)) / Double(count)
                let startOffset = phaseFrac * duration

                let fallY = CABasicAnimation(keyPath: "position.y")
                fallY.fromValue = activeH + 22
                fallY.toValue = -22
                fallY.duration = duration
                fallY.repeatCount = .infinity
                fallY.beginTime = now - startOffset
                fallY.isRemovedOnCompletion = false
                layer.add(fallY, forKey: "fallY")

                let swayAmp = CGFloat.random(in: 14...32)
                let sway = CABasicAnimation(keyPath: "transform.translation.x")
                sway.fromValue = -swayAmp
                sway.toValue = swayAmp
                sway.duration = Double.random(in: 3.6...6.2)
                sway.autoreverses = true
                sway.repeatCount = .infinity
                sway.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                sway.beginTime = now - Double.random(in: 0...6.0)
                sway.isRemovedOnCompletion = false
                layer.add(sway, forKey: "sway")

                let spinDir: CGFloat = (i % 2 == 0) ? 1.0 : -1.0
                let spin = CABasicAnimation(keyPath: "transform.rotation.z")
                spin.fromValue = 0.0
                spin.toValue = spinDir * CGFloat.pi * 2.0
                spin.duration = Double.random(in: 11.0...22.0)
                spin.repeatCount = .infinity
                spin.beginTime = now - Double.random(in: 0...15.0)
                spin.isRemovedOnCompletion = false
                layer.add(spin, forKey: "spin")

                heroCrystalContainer.addSublayer(layer)
                heroCrystalLayers.append(layer)
            }
        }

        CATransaction.commit()
    }

    private func makeSnowSprite(
        depthLayer: Int,
        rgb: (CGFloat, CGFloat, CGFloat),
        isDark: Bool,
        scale: CGFloat
    ) -> CGImage? {
        let ptSize: CGFloat = depthLayer == 2 ? 18 : 11
        let px = max(4, Int(ceil(ptSize * scale)))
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
        let center = CGPoint(x: ptSize * 0.5, y: ptSize * 0.5)

        if depthLayer == 2 {
            if let grad = CGGradient(
                colorsSpace: cs,
                colors: [
                    CGColor(red: rgb.0, green: rgb.1, blue: rgb.2, alpha: 0.94),
                    CGColor(red: rgb.0, green: rgb.1, blue: rgb.2, alpha: 0.40),
                    CGColor(red: rgb.0, green: rgb.1, blue: rgb.2, alpha: 0.0),
                ] as CFArray,
                locations: [0.0, 0.44, 1.0]
            ) {
                ctx.drawRadialGradient(grad, startCenter: center, startRadius: 0, endCenter: center, endRadius: ptSize * 0.46, options: [])
            }
        } else {
            let r: CGFloat = depthLayer == 0 ? 1.65 : 2.25
            let haloR = r * 2.05
            ctx.setFillColor(red: rgb.0, green: rgb.1, blue: rgb.2, alpha: 0.24)
            ctx.fillEllipse(in: CGRect(x: center.x - haloR, y: center.y - haloR, width: haloR * 2, height: haloR * 2))

            ctx.setFillColor(red: rgb.0, green: rgb.1, blue: rgb.2, alpha: 0.96)
            ctx.fillEllipse(in: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2))

            if depthLayer == 1 {
                let coreR = r * 0.46
                ctx.setFillColor(red: 1, green: 1, blue: 1, alpha: isDark ? 0.78 : 0.58)
                ctx.fillEllipse(in: CGRect(x: center.x - coreR, y: center.y - coreR, width: coreR * 2, height: coreR * 2))
            }
        }

        return ctx.makeImage()
    }
}
