import AppKit
import CoreGraphics
import QuartzCore

/// Pure GPU-accelerated Core Animation overlay for Rain Mode:
/// - Pure slender slanted rain streaks (two depth planes, adjustable frequency, pace & size)
/// - 1:1 Physically Coupled R3 concentric dual-ring ripples at each drop's exact touchdown point
/// - Module B1: Shimmering water reflection highlights + larger, lively parabolic arcing splash droplets
/// - Module B4: Rising/drifting translucent rain mist wisps hugging the bottom edge
/// - Bottom shallow-water mist sheen & symmetric misty corner haze
final class RainOverlayView: NSView {
    private let rootContainer = CALayer()
    private let bottomMistLayer = CAGradientLayer()
    private let cornerHazeContainer = CALayer()
    private let hazeBRLayer = CALayer()
    private let hazeBLLayer = CALayer()

    // B1: Shimmering water reflections along bottom band
    private let shimmerContainer = CALayer()
    private var shimmerLayers: [CALayer] = []

    // B4: Rising/flowing rain mist wisps
    private let flowMistContainer = CALayer()
    private var flowMistLayers: [CALayer] = []

    private let ripplesContainer = CALayer()
    private let dropsContainer = CALayer()
    private let dropsMask = CAGradientLayer()
    private var activeDropLayers: [CALayer] = []

    private var generation: Int = 0

    // Cached Retina sprites
    private var farStreakSprite: CGImage?
    private var midStreakSprite: CGImage?
    private var farSpriteSize: CGSize = .zero
    private var midSpriteSize: CGSize = .zero
    private var rippleRingImage: CGImage?
    private var splashBeadImage: CGImage?
    private var shimmerImage: CGImage?
    private var mistWispImage: CGImage?

    private var cachedDark: Bool?
    private var cachedScale: CGFloat = 0
    private var cachedAngle: CGFloat = -1
    private var cachedRainSize: RainSize?
    private var cachedHazeSize: CGSize = .zero

    private let bottomBandHeight: CGFloat = 240

    override var isOpaque: Bool { false }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        let backing = CALayer()
        backing.backgroundColor = NSColor.clear.cgColor
        self.layer = backing
        self.wantsLayer = true

        rootContainer.backgroundColor = NSColor.clear.cgColor
        backing.addSublayer(rootContainer)

        bottomMistLayer.startPoint = CGPoint(x: 0.5, y: 0.0)
        bottomMistLayer.endPoint = CGPoint(x: 0.5, y: 1.0)
        rootContainer.addSublayer(bottomMistLayer)

        cornerHazeContainer.backgroundColor = NSColor.clear.cgColor
        cornerHazeContainer.addSublayer(hazeBRLayer)
        cornerHazeContainer.addSublayer(hazeBLLayer)
        rootContainer.addSublayer(cornerHazeContainer)

        shimmerContainer.backgroundColor = NSColor.clear.cgColor
        rootContainer.addSublayer(shimmerContainer)

        flowMistContainer.backgroundColor = NSColor.clear.cgColor
        rootContainer.addSublayer(flowMistContainer)

        ripplesContainer.backgroundColor = NSColor.clear.cgColor
        rootContainer.addSublayer(ripplesContainer)

        dropsContainer.backgroundColor = NSColor.clear.cgColor
        dropsMask.startPoint = CGPoint(x: 0.5, y: 1.0)
        dropsMask.endPoint = CGPoint(x: 0.5, y: 0.0)
        dropsContainer.mask = dropsMask
        rootContainer.addSublayer(dropsContainer)

        rebuildAll()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        generation += 1
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        rebuildAll()
    }

    func handleStateChanged() {
        let isDark = AppState.shared.resolvedIsDarkPalette
        let scale = backingScale()
        let paletteChanged = (cachedDark != isDark || cachedScale != scale)

        layoutLayers(animated: false)
        updateMistColors()
        ensureTextures()
        if paletteChanged || shimmerLayers.isEmpty || flowMistLayers.isEmpty {
            rebuildWaterShimmers()
            rebuildFlowingMist()
        }
        rebuildDrops()
        applyVisibility(animated: true)
    }

    func handleAppearanceChanged() {
        cachedDark = nil
        handleStateChanged()
    }

    private func rebuildAll() {
        guard bounds.width > 1, bounds.height > 1 else { return }
        layoutLayers(animated: false)
        ensureTextures()
        updateMistColors()
        rebuildWaterShimmers()
        rebuildFlowingMist()
        rebuildDrops()
        applyVisibility(animated: false)
    }

    private func backingScale() -> CGFloat {
        window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2.0
    }

    private func isRainActive() -> Bool {
        let s = AppState.shared
        return s.isEnabled && s.weatherMode == .rain
    }

    private func applyVisibility(animated: Bool) {
        let state = AppState.shared
        let active = isRainActive()

        CATransaction.begin()
        CATransaction.setDisableActions(!animated)
        CATransaction.setAnimationDuration(0.32)
        CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeInEaseOut))

        rootContainer.opacity = active ? 1.0 : 0.0
        bottomMistLayer.opacity = state.showRainMist ? 1.0 : 0.0
        cornerHazeContainer.opacity = state.showRainCorner ? 1.0 : 0.0
        shimmerContainer.opacity = state.showRainShimmerSplash ? 1.0 : 0.0
        flowMistContainer.opacity = state.showRainFlowMist ? 1.0 : 0.0
        ripplesContainer.opacity = (state.showRainRipples || state.showRainShimmerSplash) ? 1.0 : 0.0
        dropsContainer.opacity = state.showRainStreaks ? 1.0 : 0.0

        CATransaction.commit()
    }

    private func layoutLayers(animated: Bool) {
        guard bounds.width > 1, bounds.height > 1 else { return }
        let state = AppState.shared

        CATransaction.begin()
        CATransaction.setDisableActions(!animated)
        CATransaction.setAnimationDuration(0.28)

        rootContainer.frame = bounds
        cornerHazeContainer.frame = bounds
        bottomMistLayer.frame = CGRect(x: 0, y: 0, width: bounds.width, height: 54)
        shimmerContainer.frame = CGRect(x: 0, y: 0, width: bounds.width, height: 46)
        flowMistContainer.frame = CGRect(x: 0, y: 0, width: bounds.width, height: 76)
        ripplesContainer.frame = CGRect(x: 0, y: 0, width: bounds.width, height: 84)

        let cornerW = min(310, max(210, bounds.width * 0.21))
        let cornerH = min(195, max(130, cornerW * 0.64))
        hazeBRLayer.frame = CGRect(x: bounds.width - cornerW, y: 0, width: cornerW, height: cornerH)
        hazeBRLayer.transform = CATransform3DIdentity
        hazeBLLayer.frame = CGRect(x: 0, y: 0, width: cornerW, height: cornerH)
        hazeBLLayer.transform = CATransform3DMakeScale(-1, 1, 1)

        let activeH: CGFloat = (state.displayMode == .bottomEdge)
            ? min(bounds.height, bottomBandHeight)
            : bounds.height

        dropsContainer.frame = CGRect(x: 0, y: 0, width: bounds.width, height: activeH)
        dropsMask.frame = dropsContainer.bounds

        let topFade: NSNumber = (state.displayMode == .bottomEdge) ? 0.44 : 0.08
        dropsMask.colors = [
            NSColor.clear.cgColor,
            NSColor.white.cgColor,
            NSColor.white.cgColor,
        ]
        dropsMask.locations = [0.0, topFade, 1.0]

        CATransaction.commit()
    }

    private func updateMistColors() {
        let isDark = AppState.shared.resolvedIsDarkPalette
        CATransaction.begin()
        CATransaction.setDisableActions(true)

        // Clearly legible, refined shallow-water mist band along the bottom edge
        bottomMistLayer.colors = isDark
            ? [
                CGColor(red: 0.74, green: 0.87, blue: 0.96, alpha: 0.36),
                CGColor(red: 0.70, green: 0.84, blue: 0.94, alpha: 0.14),
                CGColor(red: 0.70, green: 0.84, blue: 0.94, alpha: 0.00),
            ]
            : [
                CGColor(red: 0.39, green: 0.61, blue: 0.80, alpha: 0.34),
                CGColor(red: 0.44, green: 0.65, blue: 0.82, alpha: 0.13),
                CGColor(red: 0.44, green: 0.65, blue: 0.82, alpha: 0.00),
            ]
        bottomMistLayer.locations = [0.0, 0.46, 1.0]
        CATransaction.commit()
    }

    private func ensureTextures() {
        guard bounds.width > 1, bounds.height > 1 else { return }
        let state = AppState.shared
        let isDark = state.resolvedIsDarkPalette
        let scale = backingScale()
        let angle = state.rainPace.angleRadians
        let rSize = state.rainSize

        let cornerW = min(310, max(210, bounds.width * 0.21))
        let cornerH = min(195, max(130, cornerW * 0.64))
        let cornerSize = CGSize(width: cornerW, height: cornerH)

        if cachedDark == isDark,
           cachedScale == scale,
           abs(cachedAngle - angle) < 0.001,
           cachedRainSize == rSize,
           cachedHazeSize == cornerSize,
           farStreakSprite != nil,
           midStreakSprite != nil,
           rippleRingImage != nil,
           shimmerImage != nil,
           mistWispImage != nil {
            return
        }

        let k = rSize.scaleFactor
        let hazeImg = renderRainCornerHaze(size: cornerSize, scale: scale, isDark: isDark)
        let (fImg, fSz) = renderSlantedStreak(length: 28 * k, thickness: 0.78 * k, angle: angle, isDark: isDark, scale: scale)
        let (mImg, mSz) = renderSlantedStreak(length: 44 * k, thickness: 1.12 * k, angle: angle, isDark: isDark, scale: scale)
        rippleRingImage = renderRippleRingSprite(scale: scale, isDark: isDark)
        splashBeadImage = renderSplashBeadSprite(scale: scale, isDark: isDark)
        shimmerImage = renderWaterShimmerSprite(scale: scale, isDark: isDark)
        mistWispImage = renderFlowMistWispSprite(scale: scale, isDark: isDark)

        farStreakSprite = fImg
        farSpriteSize = fSz
        midStreakSprite = mImg
        midSpriteSize = mSz

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        hazeBRLayer.contents = hazeImg
        hazeBRLayer.contentsScale = scale
        hazeBLLayer.contents = hazeImg
        hazeBLLayer.contentsScale = scale
        CATransaction.commit()

        cachedDark = isDark
        cachedScale = scale
        cachedAngle = angle
        cachedRainSize = rSize
        cachedHazeSize = cornerSize
    }

    // MARK: - B1: Shimmering Water Reflections along Bottom Edge (Pure GPU)

    private func rebuildWaterShimmers() {
        guard bounds.width > 1, let img = shimmerImage else { return }
        shimmerLayers.forEach { $0.removeFromSuperlayer() }
        shimmerLayers.removeAll()

        let scale = backingScale()
        let count = max(10, Int(bounds.width / 130))
        let now = CACurrentMediaTime()

        CATransaction.begin()
        CATransaction.setDisableActions(true)

        for i in 0..<count {
            let w = CGFloat.random(in: 55...125)
            let h = CGFloat.random(in: 2.2...3.6)
            let y = CGFloat.random(in: 4.0...28.0)

            let layer = CALayer()
            layer.contents = img
            layer.contentsScale = scale
            layer.bounds = CGRect(x: 0, y: 0, width: w, height: h)
            layer.position = CGPoint(x: -w, y: y)
            layer.opacity = 0.0

            // Slow horizontal glide across the water surface
            let dur = Double.random(in: 28.0...48.0)
            let glide = CABasicAnimation(keyPath: "position.x")
            glide.fromValue = -w
            glide.toValue = bounds.width + w
            glide.duration = dur
            glide.repeatCount = .infinity
            glide.beginTime = now - (Double(i) / Double(count)) * dur
            glide.isRemovedOnCompletion = false
            layer.add(glide, forKey: "shimmerGlide")

            // Soft shimmering breath
            let pulse = CABasicAnimation(keyPath: "opacity")
            pulse.fromValue = 0.14
            pulse.toValue = Float.random(in: 0.48...0.78)
            pulse.duration = Double.random(in: 2.0...3.8)
            pulse.autoreverses = true
            pulse.repeatCount = .infinity
            pulse.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            pulse.beginTime = now - Double.random(in: 0...4.0)
            pulse.isRemovedOnCompletion = false
            layer.add(pulse, forKey: "shimmerPulse")

            shimmerContainer.addSublayer(layer)
            shimmerLayers.append(layer)
        }

        CATransaction.commit()
    }

    // MARK: - B4: Flowing Translucent Rain Mist Wisps (Pure GPU)

    private func rebuildFlowingMist() {
        guard bounds.width > 1, let img = mistWispImage else { return }
        flowMistLayers.forEach { $0.removeFromSuperlayer() }
        flowMistLayers.removeAll()

        let scale = backingScale()
        let count = max(7, Int(bounds.width / 220))
        let now = CACurrentMediaTime()

        CATransaction.begin()
        CATransaction.setDisableActions(true)

        for i in 0..<count {
            let w = CGFloat.random(in: 240...440)
            let h = CGFloat.random(in: 40...66)
            let baseY = CGFloat.random(in: 12.0...30.0)

            let layer = CALayer()
            layer.contents = img
            layer.contentsScale = scale
            layer.bounds = CGRect(x: 0, y: 0, width: w, height: h)
            layer.position = CGPoint(x: -w * 0.5, y: baseY)
            layer.opacity = 0.45

            // Ultra-slow serene drift across bottom edge
            let driftDur = Double.random(in: 34.0...56.0)
            let drift = CABasicAnimation(keyPath: "position.x")
            drift.fromValue = -w * 0.55
            drift.toValue = bounds.width + w * 0.55
            drift.duration = driftDur
            drift.repeatCount = .infinity
            drift.beginTime = now - (Double(i) / Double(count)) * driftDur
            drift.isRemovedOnCompletion = false
            layer.add(drift, forKey: "mistDrift")

            // Gentle vertical rise-and-settle breath
            let rise = CABasicAnimation(keyPath: "position.y")
            rise.fromValue = baseY - 5
            rise.toValue = baseY + 7
            rise.duration = Double.random(in: 6.0...10.0)
            rise.autoreverses = true
            rise.repeatCount = .infinity
            rise.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            rise.beginTime = now - Double.random(in: 0...8.0)
            rise.isRemovedOnCompletion = false
            layer.add(rise, forKey: "mistRise")

            let breathe = CABasicAnimation(keyPath: "opacity")
            breathe.fromValue = 0.25
            breathe.toValue = Float.random(in: 0.55...0.78)
            breathe.duration = Double.random(in: 5.0...9.0)
            breathe.autoreverses = true
            breathe.repeatCount = .infinity
            breathe.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            breathe.beginTime = now - Double.random(in: 0...7.0)
            breathe.isRemovedOnCompletion = false
            layer.add(breathe, forKey: "mistBreathe")

            flowMistContainer.addSublayer(layer)
            flowMistLayers.append(layer)
        }

        CATransaction.commit()
    }

    // MARK: - Physically Coupled Slanted Rain Streaks -> Exact Impact Splash (B1) & R3 Ripples

    private func rebuildDrops() {
        generation += 1
        let gen = generation

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        activeDropLayers.forEach { $0.removeFromSuperlayer() }
        activeDropLayers.removeAll()
        CATransaction.commit()

        let state = AppState.shared
        guard bounds.width > 1, bounds.height > 1 else { return }
        guard isRainActive() && (state.showRainStreaks || state.showRainRipples || state.showRainShimmerSplash) else { return }

        let widthFactor = max(0.75, bounds.width / 1440.0)
        let baseCount: CGFloat = (state.displayMode == .bottomEdge) ? 18.0 : 30.0
        let count = max(10, Int(round(baseCount * CGFloat(state.rainDensity.streakFactor) * widthFactor)))

        for i in 0..<count {
            let isMid = (i % 9 < 4)
            launchDropCycle(isMid: isMid, initialScatter: true, generation: gen)
        }
    }

    private func launchDropCycle(isMid: Bool, initialScatter: Bool, generation gen: Int) {
        guard gen == self.generation, isRainActive(), bounds.width > 40, bounds.height > 40 else { return }

        let state = AppState.shared
        let isDark = state.resolvedIsDarkPalette
        let scale = backingScale()
        let pace = state.rainPace
        let angle = pace.angleRadians

        let activeH: CGFloat = (state.displayMode == .bottomEdge)
            ? min(bounds.height, bottomBandHeight)
            : bounds.height

        let impactX = CGFloat.random(in: (bounds.width * 0.03)...(bounds.width * 0.97))
        let impactY = CGFloat.random(in: 8.0...34.0)
        let topY = activeH + 28.0
        let fullDy = topY - impactY
        let fullDx = tan(angle) * fullDy
        let fullStart = CGPoint(x: impactX + fullDx, y: topY)
        let impactPt = CGPoint(x: impactX, y: impactY)

        let startProgress: CGFloat = initialScatter ? CGFloat.random(in: 0.04...0.96) : 0.0
        let startPt = CGPoint(
            x: fullStart.x + (impactPt.x - fullStart.x) * startProgress,
            y: fullStart.y + (impactPt.y - fullStart.y) * startProgress
        )

        let speedMul: CGFloat = isMid
            ? CGFloat.random(in: 0.92...1.14)
            : CGFloat.random(in: 0.66...0.88)
        let speed = pace.velocity * speedMul
        let remainingDist = hypot(impactPt.x - startPt.x, impactPt.y - startPt.y)
        let duration = max(0.18, Double(remainingDist / max(40, speed)))

        let layer = CALayer()
        let sprite = isMid ? midStreakSprite : farStreakSprite
        let size = isMid ? midSpriteSize : farSpriteSize

        layer.contents = sprite
        layer.contentsScale = scale
        layer.bounds = CGRect(origin: .zero, size: size)
        layer.anchorPoint = CGPoint(x: 0.15, y: 0.08)
        layer.position = startPt

        if state.showRainStreaks {
            let boost = state.rainSize.alphaBoost
            let rawAlpha: Float = isMid
                ? Float.random(in: (isDark ? 0.44 : 0.40)...(isDark ? 0.66 : 0.58))
                : Float.random(in: (isDark ? 0.24 : 0.22)...(isDark ? 0.40 : 0.36))
            layer.opacity = min(0.92, rawAlpha * boost)
        } else {
            layer.opacity = 0.0
        }

        dropsContainer.addSublayer(layer)
        activeDropLayers.append(layer)

        let fall = CABasicAnimation(keyPath: "position")
        fall.fromValue = NSValue(point: startPt)
        fall.toValue = NSValue(point: impactPt)
        fall.duration = duration
        fall.timingFunction = CAMediaTimingFunction(name: .linear)
        fall.fillMode = .forwards
        fall.isRemovedOnCompletion = false

        let shouldRipple = isMid || (Double.random(in: 0...1) < 0.38)

        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self, weak layer] in
            if let l = layer {
                l.removeFromSuperlayer()
                if let self, let idx = self.activeDropLayers.firstIndex(where: { $0 === l }) {
                    self.activeDropLayers.remove(at: idx)
                }
            }
            guard let self, gen == self.generation, self.isRainActive() else { return }

            if shouldRipple {
                self.spawnSyncedImpact(at: impactPt, isStrong: isMid)
            }

            let pause = Double.random(in: 0.05...0.36)
            DispatchQueue.main.asyncAfter(deadline: .now() + pause) { [weak self] in
                self?.launchDropCycle(isMid: isMid, initialScatter: false, generation: gen)
            }
        }
        layer.add(fall, forKey: "dropFall")
        CATransaction.commit()
    }

    // MARK: - Physically Synced Touchdown Arcing Splashes (B1) + R3 Dual-Ring Ripples

    private func spawnSyncedImpact(at impactPt: CGPoint, isStrong: Bool) {
        let state = AppState.shared

        // B1: Larger, lively parabolic arcing splash droplets popping off the water surface
        if state.showRainShimmerSplash, let beadImg = splashBeadImage {
            let splashCount = isStrong ? Int.random(in: 2...3) : 1
            for k in 0..<splashCount {
                let side: CGFloat = (k == 0) ? -1.0 : (k == 1 ? 1.0 : (Bool.random() ? 1.0 : -1.0))
                let dx = side * CGFloat.random(in: 12.0...28.0)
                let peakH = CGFloat.random(in: 13.0...25.0)
                let beadSize = CGFloat.random(in: 4.5...7.2)
                spawnArcingSplash(from: impactPt, dx: dx, peakHeight: peakH, beadSize: beadSize, image: beadImg)
            }
        }

        // R3: Outer + delayed inner concentric elliptical ripple centered at EXACT impactPt
        if state.showRainRipples, let ringImg = rippleRingImage {
            let dur = state.rainPace.rippleDuration * Double.random(in: 0.90...1.12)
            let maxW = isStrong ? CGFloat.random(in: 58.0...96.0) : CGFloat.random(in: 42.0...68.0)
            let maxH = maxW * 0.23
            let peakAlpha: Float = isStrong ? 0.86 : 0.62

            spawnSingleRing(at: impactPt, size: CGSize(width: maxW, height: maxH), duration: dur, peakOpacity: peakAlpha, image: ringImg)

            let gen = self.generation
            DispatchQueue.main.asyncAfter(deadline: .now() + dur * 0.16) { [weak self] in
                guard let self, gen == self.generation, self.isRainActive(), AppState.shared.showRainRipples else { return }
                self.spawnSingleRing(
                    at: impactPt,
                    size: CGSize(width: maxW * 0.68, height: maxH * 0.68),
                    duration: dur * 0.84,
                    peakOpacity: peakAlpha * 0.64,
                    image: ringImg
                )
            }
        }
    }

    private func spawnArcingSplash(from pt: CGPoint, dx: CGFloat, peakHeight: CGFloat, beadSize: CGFloat, image: CGImage) {
        let bead = CALayer()
        bead.contents = image
        bead.contentsScale = backingScale()
        bead.bounds = CGRect(x: 0, y: 0, width: beadSize, height: beadSize)
        bead.position = pt
        bead.opacity = 0

        ripplesContainer.addSublayer(bead)

        // True smooth parabolic splash arc via CGPath!
        let arcPath = CGMutablePath()
        arcPath.move(to: pt)
        let ctrl = CGPoint(x: pt.x + dx * 0.52, y: pt.y + peakHeight * 1.45)
        let endPt = CGPoint(x: pt.x + dx, y: max(2.0, pt.y - 2.0))
        arcPath.addQuadCurve(to: endPt, control: ctrl)

        let moveAnim = CAKeyframeAnimation(keyPath: "position")
        moveAnim.path = arcPath
        moveAnim.timingFunction = CAMediaTimingFunction(name: .easeOut)

        let scaleAnim = CAKeyframeAnimation(keyPath: "transform.scale")
        scaleAnim.values = [0.65, 1.15, 0.45]
        scaleAnim.keyTimes = [0.0, 0.30, 1.0]

        let fadeAnim = CAKeyframeAnimation(keyPath: "opacity")
        fadeAnim.values = [0.0, 0.92, 0.72, 0.0]
        fadeAnim.keyTimes = [0.0, 0.14, 0.58, 1.0]

        let group = CAAnimationGroup()
        group.animations = [moveAnim, scaleAnim, fadeAnim]
        group.duration = Double.random(in: 0.34...0.48)
        group.fillMode = .forwards
        group.isRemovedOnCompletion = false

        CATransaction.begin()
        CATransaction.setCompletionBlock {
            bead.removeFromSuperlayer()
        }
        bead.add(group, forKey: "arcSplash")
        CATransaction.commit()
    }

    private func spawnSingleRing(at pos: CGPoint, size: CGSize, duration: CFTimeInterval, peakOpacity: Float, image: CGImage) {
        let ring = CALayer()
        ring.contents = image
        ring.contentsScale = backingScale()
        ring.bounds = CGRect(origin: .zero, size: size)
        ring.position = pos
        ring.opacity = 0

        ripplesContainer.addSublayer(ring)

        let scaleAnim = CABasicAnimation(keyPath: "transform.scale")
        scaleAnim.fromValue = 0.10
        scaleAnim.toValue = 1.0
        scaleAnim.timingFunction = CAMediaTimingFunction(name: .easeOut)

        let opacityAnim = CAKeyframeAnimation(keyPath: "opacity")
        opacityAnim.values = [0.0, peakOpacity, peakOpacity * 0.48, 0.0]
        opacityAnim.keyTimes = [0.0, 0.12, 0.54, 1.0]
        opacityAnim.timingFunctions = [
            CAMediaTimingFunction(name: .easeOut),
            CAMediaTimingFunction(name: .easeInEaseOut),
            CAMediaTimingFunction(name: .easeIn),
        ]

        let group = CAAnimationGroup()
        group.animations = [scaleAnim, opacityAnim]
        group.duration = duration
        group.fillMode = .forwards
        group.isRemovedOnCompletion = false

        CATransaction.begin()
        CATransaction.setCompletionBlock {
            ring.removeFromSuperlayer()
        }
        ring.add(group, forKey: "rippleExpand")
        CATransaction.commit()
    }

    // MARK: - Retina Sprite Synthesis

    private func renderSlantedStreak(length: CGFloat, thickness: CGFloat, angle: CGFloat, isDark: Bool, scale: CGFloat) -> (CGImage?, CGSize) {
        let dx = sin(angle) * length
        let dy = cos(angle) * length
        let w = ceil(abs(dx) + 6)
        let h = ceil(dy + 6)
        let sz = CGSize(width: w, height: h)
        let cs = CGColorSpaceCreateDeviceRGB()

        guard let ctx = CGContext(
            data: nil,
            width: max(4, Int(ceil(w * scale))),
            height: max(4, Int(ceil(h * scale))),
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return (nil, sz) }

        ctx.scaleBy(x: scale, y: scale)
        ctx.setAllowsAntialiasing(true)
        ctx.setLineCap(.round)

        let start = CGPoint(x: w - 3, y: h - 3)
        let end = CGPoint(x: start.x - dx, y: start.y - dy)
        let rgb: (CGFloat, CGFloat, CGFloat) = isDark
            ? (0.78, 0.90, 0.98)
            : (0.40, 0.60, 0.78)

        let steps = 8
        for i in 0..<steps {
            let t0 = CGFloat(i) / CGFloat(steps)
            let t1 = CGFloat(i + 1) / CGFloat(steps)
            let p0 = CGPoint(x: start.x + (end.x - start.x) * t0, y: start.y + (end.y - start.y) * t0)
            let p1 = CGPoint(x: start.x + (end.x - start.x) * t1, y: start.y + (end.y - start.y) * t1)
            let a = pow(t1, 1.45) * 0.92
            ctx.setStrokeColor(red: rgb.0, green: rgb.1, blue: rgb.2, alpha: a)
            ctx.setLineWidth(thickness * (0.45 + 0.55 * t1))
            ctx.beginPath()
            ctx.move(to: p0)
            ctx.addLine(to: p1)
            ctx.strokePath()
        }

        return (ctx.makeImage(), sz)
    }

    private func renderSplashBeadSprite(scale: CGFloat, isDark: Bool) -> CGImage? {
        let pt: CGFloat = 10
        let px = max(6, Int(ceil(pt * scale)))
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
        let rgb: (CGFloat, CGFloat, CGFloat) = isDark ? (0.86, 0.95, 1.0) : (0.38, 0.62, 0.82)
        if let grad = CGGradient(
            colorsSpace: cs,
            colors: [
                CGColor(red: 1, green: 1, blue: 1, alpha: 0.96),
                CGColor(red: rgb.0, green: rgb.1, blue: rgb.2, alpha: 0.86),
                CGColor(red: rgb.0, green: rgb.1, blue: rgb.2, alpha: 0.0),
            ] as CFArray,
            locations: [0.0, 0.45, 1.0]
        ) {
            ctx.drawRadialGradient(grad, startCenter: c, startRadius: 0, endCenter: c, endRadius: pt * 0.48, options: [])
        }
        return ctx.makeImage()
    }

    private func renderWaterShimmerSprite(scale: CGFloat, isDark: Bool) -> CGImage? {
        let w: CGFloat = 96
        let h: CGFloat = 6
        let cs = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: Int(ceil(w * scale)),
            height: Int(ceil(h * scale)),
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        ctx.scaleBy(x: scale, y: scale)
        let rgb: (CGFloat, CGFloat, CGFloat) = isDark ? (0.90, 0.96, 1.0) : (1.0, 1.0, 1.0)
        if let grad = CGGradient(
            colorsSpace: cs,
            colors: [
                CGColor(red: rgb.0, green: rgb.1, blue: rgb.2, alpha: 0.0),
                CGColor(red: rgb.0, green: rgb.1, blue: rgb.2, alpha: isDark ? 0.68 : 0.90),
                CGColor(red: rgb.0, green: rgb.1, blue: rgb.2, alpha: 0.0),
            ] as CFArray,
            locations: [0.0, 0.5, 1.0]
        ) {
            ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: h * 0.5), end: CGPoint(x: w, y: h * 0.5), options: [])
        }
        return ctx.makeImage()
    }

    private func renderFlowMistWispSprite(scale: CGFloat, isDark: Bool) -> CGImage? {
        let w: CGFloat = 240
        let h: CGFloat = 64
        let cs = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: Int(ceil(w * scale)),
            height: Int(ceil(h * scale)),
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        ctx.scaleBy(x: scale, y: scale)
        ctx.saveGState()
        let rx = w * 0.5
        let ry = h * 0.5
        ctx.translateBy(x: rx, y: ry)
        ctx.scaleBy(x: 1.0, y: ry / rx)
        if let grad = CGGradient(
            colorsSpace: cs,
            colors: isDark
                ? [
                    CGColor(red: 0.88, green: 0.95, blue: 1.0, alpha: 0.26),
                    CGColor(red: 0.80, green: 0.90, blue: 0.98, alpha: 0.11),
                    CGColor(red: 0.80, green: 0.90, blue: 0.98, alpha: 0.0),
                ] as CFArray
                : [
                    CGColor(red: 0.58, green: 0.76, blue: 0.92, alpha: 0.28),
                    CGColor(red: 0.72, green: 0.86, blue: 0.96, alpha: 0.12),
                    CGColor(red: 0.72, green: 0.86, blue: 0.96, alpha: 0.0),
                ] as CFArray,
            locations: [0.0, 0.55, 1.0]
        ) {
            ctx.drawRadialGradient(grad, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: rx, options: [])
        }
        ctx.restoreGState()
        return ctx.makeImage()
    }

    private func renderRippleRingSprite(scale: CGFloat, isDark: Bool) -> CGImage? {
        let w: CGFloat = 112
        let h: CGFloat = 28
        let cs = CGColorSpaceCreateDeviceRGB()

        guard let ctx = CGContext(
            data: nil,
            width: Int(ceil(w * scale)),
            height: Int(ceil(h * scale)),
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        ctx.scaleBy(x: scale, y: scale)
        ctx.setAllowsAntialiasing(true)

        let rect = CGRect(x: 3.0, y: 3.0, width: w - 6.0, height: h - 6.0)
        let rgb: (CGFloat, CGFloat, CGFloat) = isDark
            ? (0.84, 0.93, 0.99)
            : (0.37, 0.59, 0.78)

        ctx.setStrokeColor(red: 1, green: 1, blue: 1, alpha: isDark ? 0.28 : 0.44)
        ctx.setLineWidth(2.6)
        ctx.strokeEllipse(in: rect)

        ctx.setStrokeColor(red: rgb.0, green: rgb.1, blue: rgb.2, alpha: 0.96)
        ctx.setLineWidth(1.45)
        ctx.strokeEllipse(in: rect)

        return ctx.makeImage()
    }

    private func renderRainCornerHaze(size: CGSize, scale: CGFloat, isDark: Bool) -> CGImage? {
        let cs = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: max(1, Int(ceil(size.width * scale))),
            height: max(1, Int(ceil(size.height * scale))),
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        ctx.scaleBy(x: scale, y: scale)
        let origin = CGPoint(x: size.width, y: 0)
        let radius = min(size.width, size.height) * 0.95

        if let grad = CGGradient(
            colorsSpace: cs,
            colors: isDark
                ? [
                    CGColor(red: 0.74, green: 0.87, blue: 0.95, alpha: 0.22),
                    CGColor(red: 0.72, green: 0.85, blue: 0.93, alpha: 0.08),
                    CGColor(red: 0.72, green: 0.85, blue: 0.93, alpha: 0.00),
                ] as CFArray
                : [
                    CGColor(red: 0.40, green: 0.62, blue: 0.80, alpha: 0.24),
                    CGColor(red: 0.45, green: 0.66, blue: 0.82, alpha: 0.09),
                    CGColor(red: 0.45, green: 0.66, blue: 0.82, alpha: 0.00),
                ] as CFArray,
            locations: [0.0, 0.48, 1.0]
        ) {
            ctx.drawRadialGradient(grad, startCenter: origin, startRadius: 0, endCenter: origin, endRadius: radius, options: [])
        }
        return ctx.makeImage()
    }
}
