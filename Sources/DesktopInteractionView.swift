import AppKit
import CoreGraphics
import QuartzCore

/// Per-screen GPU interaction overlay handling:
/// 1) Window-top contourless undulating L3 ice-blue frost mist + breathing 4-point sparkles
///    (zero hard sticker outline, zero bottom gap, strictly tucked inside window rounded corners)
/// 2) Progressive local shake / drag / close shedding physics (smooth animated thinning + 3-tier falling snow)
/// 3) Cursor wind-breeze drifting snow motes & window-cap snow dust puffs
/// 4) Optional Rain mode window-top splashing droplets on the frontmost visible desktop window
final class DesktopInteractionView: NSView {
    private let screenFrame: CGRect

    private let windowCapsContainer = CALayer()
    private let sheddingContainer = CALayer()
    private let windMotesContainer = CALayer()

    private enum UndulationArchetype: CaseIterable {
        case u1DualSwell
        case u2TripleWave
        case u3WindSlope
        case u4VeilAndPillows
    }

    private struct MistCloudSpec {
        let u: CGFloat           // normalized horizontal position [0.06 ... 0.94]
        let rxFrac: CGFloat      // horizontal radius fraction of inner window width
        let hMul: CGFloat        // undulating height multiplier (swells + gentle valleys)
        let alphaMul: Float      // edge-tapered opacity multiplier
        let regrowRate: CGFloat  // slight per-cloud regrowth variation
        let isCorePillow: Bool   // uses brighter luminous milky-ice sprite for soft crests/pillows
        var target: CGFloat = 1.0
        var current: CGFloat = 1.0
        let layer: CALayer
    }

    private struct StarSpec {
        let u: CGFloat
        let yFrac: CGFloat
        let layer: CALayer
    }

    private final class WindowCapNode {
        let id: CGWindowID
        /// Soft bottom-feathered container so snow merges seamlessly onto the window top border with zero razor line & zero gap
        let container = CALayer()
        let bottomMask = CAGradientLayer()
        var clouds: [MistCloudSpec] = []
        var stars: [StarSpec] = []
        var archetype: UndulationArchetype = .u1DualSwell
        var regrowPauseUntil: CFTimeInterval = 0
        var pendingReroll: Bool = false
        var lastTopRect: CGRect = .zero
        var lastWindowFrame: CGRect = .zero
        var lastSpan: ClosedRange<CGFloat> = 0...0
        var lastLayoutKey: String = ""
        var needsRelayout: Bool = true

        init(id: CGWindowID) {
            self.id = id
            container.backgroundColor = NSColor.clear.cgColor
            container.masksToBounds = true
        }

        var averageRetention: CGFloat {
            guard !clouds.isEmpty else { return 0 }
            let sum = clouds.reduce(CGFloat(0)) { $0 + $1.current }
            return sum / CGFloat(clouds.count)
        }
    }

    private var capNodes: [CGWindowID: WindowCapNode] = [:]
    private var latestWindows: [TrackedWindowInfo] = []
    private var windowAccentTimer: Timer?
    private var lastDark: Bool?
    private var mistCloudSprite: CGImage?
    private var snowCoreSprite: CGImage?
    private var clumpSprite: CGImage?
    private var mistPuffSprite: CGImage?
    private var moteSprite: CGImage?
    private var starSprite: CGImage?
    private var activeShedCount = 0
    private var activeWindCount = 0

    override var isOpaque: Bool { false }

    init(frame frameRect: NSRect, screenFrame: CGRect) {
        self.screenFrame = screenFrame
        super.init(frame: frameRect)

        let backing = CALayer()
        backing.backgroundColor = NSColor.clear.cgColor
        self.layer = backing
        self.wantsLayer = true

        windowCapsContainer.frame = bounds
        sheddingContainer.frame = bounds
        windMotesContainer.frame = bounds

        backing.addSublayer(windowCapsContainer)
        backing.addSublayer(sheddingContainer)
        backing.addSublayer(windMotesContainer)

        ensureSprites()
        startWindowAccentTimer()

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleRerollShapes),
            name: AppState.didRerollSnowShapesNotification,
            object: nil
        )
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        windowAccentTimer?.invalidate()
        NotificationCenter.default.removeObserver(self)
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        windowCapsContainer.frame = bounds
        sheddingContainer.frame = bounds
        windMotesContainer.frame = bounds
        CATransaction.commit()
    }

    private func backingScale() -> CGFloat {
        window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2.0
    }

    func handleStateChanged() {
        ensureSprites()
        let state = AppState.shared
        let showCaps = state.isEnabled
            && state.weatherMode == .snow
            && state.enableWindowSnow
            && state.layerDepth == .foreground

        CATransaction.begin()
        CATransaction.setAnimationDuration(0.28)
        windowCapsContainer.opacity = showCaps ? 1.0 : 0.0
        windMotesContainer.opacity = (state.isEnabled && state.enableCursorWind) ? 1.0 : 0.0
        CATransaction.commit()

        if showCaps {
            refreshAllCapTexturesAndLayout(animated: true)
        }
    }

    @objc private func handleRerollShapes() {
        var lastKind: UndulationArchetype? = nil
        for node in capNodes.values {
            rebuildUndulatingProfile(for: node, initialRetention: 0.96, excluding: lastKind ?? node.archetype)
            lastKind = node.archetype
            node.needsRelayout = true
        }
        refreshAllCapTexturesAndLayout(animated: true)
    }

    // MARK: - U1–U4 Mixed-Pool Undulating Contourless L3 Cloud Profile Generator

    /// Randomly chooses from the 4 approved contourless L3 undulation archetypes (U1 Dual Swell,
    /// U2 Triple Wave, U3 Wind-Swept Slope, U4 Thin Veil + Soft Snow Pillows) so every window
    /// has distinct, poetic, non-repeating snow-drift undulation without any hard sticker edge.
    private func rebuildUndulatingProfile(
        for node: WindowCapNode,
        initialRetention: CGFloat,
        excluding: UndulationArchetype? = nil
    ) {
        node.clouds.forEach { $0.layer.removeFromSuperlayer() }
        node.stars.forEach { $0.layer.removeFromSuperlayer() }
        node.clouds.removeAll()
        node.stars.removeAll()

        let pool = excluding.map { ex in UndulationArchetype.allCases.filter { $0 != ex } } ?? UndulationArchetype.allCases
        let kind = pool.randomElement() ?? .u1DualSwell
        node.archetype = kind

        let scale = backingScale()

        func appendCloud(u: CGFloat, rxFrac: CGFloat, hMul: CGFloat, alphaMul: Float, rate: CGFloat, isCore: Bool) {
            let layer = CALayer()
            layer.contents = isCore ? snowCoreSprite : mistCloudSprite
            layer.contentsScale = scale
            layer.anchorPoint = CGPoint(x: 0.5, y: 0.5)

            let breathe = CABasicAnimation(keyPath: "transform.scale.y")
            breathe.fromValue = 0.95
            breathe.toValue = 1.05
            breathe.duration = Double.random(in: 3.4...5.6)
            breathe.autoreverses = true
            breathe.repeatCount = .infinity
            breathe.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            breathe.beginTime = CACurrentMediaTime() - Double.random(in: 0...4.0)
            breathe.isRemovedOnCompletion = false
            layer.add(breathe, forKey: "mistBreathe")

            node.container.addSublayer(layer)
            node.clouds.append(MistCloudSpec(
                u: u,
                rxFrac: rxFrac,
                hMul: hMul,
                alphaMul: alphaMul,
                regrowRate: rate,
                isCorePillow: isCore,
                target: initialRetention,
                current: initialRetention,
                layer: layer
            ))
        }

        switch kind {
        case .u1DualSwell:
            // U1: Asymmetric dual swells (left + right), calm low middle
            let c1 = CGFloat.random(in: 0.21...0.31)
            let c2 = CGFloat.random(in: 0.68...0.79)
            let h1 = CGFloat.random(in: 1.22...1.44)
            let h2 = CGFloat.random(in: 1.02...1.28)
            let n = 13
            for i in 0..<n {
                let u = (CGFloat(i) + 0.5) / CGFloat(n)
                let edge = pow(sin(u * .pi), 0.65)
                let s1 = h1 * exp(-pow((u - c1) / 0.145, 2))
                let s2 = h2 * exp(-pow((u - c2) / 0.155, 2))
                let peak = max(s1, s2)
                let hMul = max(0.28, (0.34 + peak) * edge)
                let a = Float(min(1.0, (0.72 + 0.26 * min(1.0, peak)) * edge))
                appendCloud(u: u, rxFrac: 0.125, hMul: hMul, alphaMul: a, rate: CGFloat.random(in: 0.095...0.145), isCore: false)
            }

        case .u2TripleWave:
            // U2: Triple uneven cloud waves (1 taller hero swell + 2 smaller flanking swells)
            let flip = Bool.random()
            let peaks: [(c: CGFloat, w: CGFloat, h: CGFloat)] = flip
                ? [(0.21, 0.105, 1.05), (0.49, 0.125, 1.42), (0.78, 0.10, 0.94)]
                : [(0.23, 0.115, 1.38), (0.55, 0.110, 1.06), (0.80, 0.095, 0.86)]
            let n = 15
            for i in 0..<n {
                let u = (CGFloat(i) + 0.5) / CGFloat(n)
                let edge = pow(sin(u * .pi), 0.62)
                var sw: CGFloat = 0
                for p in peaks { sw = max(sw, p.h * exp(-pow((u - p.c) / p.w, 2))) }
                let hMul = max(0.22, (0.24 + sw) * edge)
                let a = Float(min(1.0, (0.70 + 0.30 * min(1.0, sw)) * edge))
                appendCloud(u: u, rxFrac: 0.105, hMul: hMul, alphaMul: a, rate: CGFloat.random(in: 0.090...0.145), isCore: sw > 0.72)
            }

        case .u3WindSlope:
            // U3: Wind-swept asymmetric slope (fuller drift on one side + long silky tapering tail)
            let leftHeavy = Bool.random()
            let mainC = leftHeavy ? CGFloat.random(in: 0.25...0.33) : CGFloat.random(in: 0.66...0.74)
            let subC: CGFloat = leftHeavy ? 0.75 : 0.25
            let n = 14
            for i in 0..<n {
                let u = (CGFloat(i) + 0.5) / CGFloat(n)
                let edge = pow(sin(u * .pi), 0.65)
                let denom: CGFloat = (u > mainC) ? (leftHeavy ? 0.26 : 0.13) : (leftHeavy ? 0.13 : 0.26)
                let sMain = 1.36 * exp(-pow((u - mainC) / denom, 2))
                let sSub = 0.52 * exp(-pow((u - subC) / 0.13, 2))
                let hMul = max(0.24, (0.24 + max(sMain, sSub)) * edge)
                let a = Float(min(1.0, (0.68 + 0.30 * min(1.0, sMain)) * edge))
                appendCloud(u: u, rxFrac: 0.120, hMul: hMul, alphaMul: a, rate: CGFloat.random(in: 0.095...0.140), isCore: sMain > 0.80)
            }

        case .u4VeilAndPillows:
            // U4: Thin continuous frost veil base + 4 soft feathered luminous snow pillows on top
            for i in 0..<8 {
                let u = (CGFloat(i) + 0.5) / 8.0
                let edge = pow(sin(u * .pi), 0.70)
                appendCloud(u: u, rxFrac: 0.160, hMul: max(0.24, 0.44 * edge), alphaMul: Float(0.66 * edge), rate: 0.14, isCore: false)
            }
            for slot in [0.19, 0.41, 0.64, 0.82] as [CGFloat] {
                let u = slot + CGFloat.random(in: -0.025...0.025)
                let edge = pow(sin(u * .pi), 0.55)
                let hMul = CGFloat.random(in: 0.96...1.42) * edge
                let rx = CGFloat.random(in: 0.085...0.115)
                appendCloud(u: u, rxFrac: rx, hMul: hMul, alphaMul: Float(0.94 * edge), rate: CGFloat.random(in: 0.085...0.130), isCore: true)
            }
        }

        // Signature L3 breathing 4-point ice-crystal sparkles nestled inside the mist swells
        let now = CACurrentMediaTime()
        let starCount = 4
        for i in 0..<starCount {
            let u = 0.14 + (CGFloat(i) + CGFloat.random(in: 0.2...0.8)) / CGFloat(starCount) * 0.72
            let star = CALayer()
            let sz = CGFloat.random(in: 7.0...11.0)
            star.bounds = CGRect(x: 0, y: 0, width: sz, height: sz)
            star.contents = starSprite
            star.contentsScale = scale
            star.opacity = 0.0

            let op = CAKeyframeAnimation(keyPath: "opacity")
            op.values = [0.0, 0.06, 0.88, 0.08, 0.0]
            op.keyTimes = [0.0, 0.25, 0.50, 0.78, 1.0]
            let sc = CAKeyframeAnimation(keyPath: "transform.scale")
            sc.values = [0.55, 0.65, 1.15, 0.65, 0.55]
            sc.keyTimes = [0.0, 0.25, 0.50, 0.78, 1.0]

            let grp = CAAnimationGroup()
            grp.animations = [op, sc]
            grp.duration = Double.random(in: 3.0...5.2)
            grp.repeatCount = .infinity
            grp.beginTime = now - Double(i) * 1.25
            grp.isRemovedOnCompletion = false
            star.add(grp, forKey: "twinkle")

            node.container.addSublayer(star)
            node.stars.append(StarSpec(u: u, yFrac: CGFloat.random(in: 0.24...0.52), layer: star))
        }
    }

    // MARK: - Window Tracker Sync & Progressive Local Shake/Close Shedding

    func applyWindowUpdate(windows: [TrackedWindowInfo], events: [WindowPhysicsEvent], dt: CFTimeInterval) {
        let state = AppState.shared
        guard state.isEnabled && state.enableWindowSnow && state.layerDepth == .foreground else {
            clearWindowCaps()
            latestWindows = []
            return
        }

        let screenWindows = windows.filter { w in
            let midTop = CGPoint(x: (w.visibleTopSpan.lowerBound + w.visibleTopSpan.upperBound) * 0.5, y: w.frame.maxY - 2)
            return screenFrame.contains(midTop)
        }
        latestWindows = screenWindows

        let now = CACurrentMediaTime()

        // Process progressive shake / close physics events in Snow mode
        if state.weatherMode == .snow {
            for ev in events {
                switch ev {
                case let .shaken(id, frame, vx, vy, isHard):
                    if screenFrame.intersects(frame), let node = capNodes[id] {
                        handleProgressiveShake(node: node, globalRect: frame, velocityX: vx, velocityY: vy, isHard: isHard, now: now)
                    }
                case let .closed(_, lastFrame):
                    if screenFrame.intersects(lastFrame) {
                        spawnSheddingBurst(
                            globalMinX: lastFrame.minX + 12,
                            globalSpan: max(40, lastFrame.width - 24),
                            globalTopY: lastFrame.maxY,
                            velocityX: 0,
                            velocityY: -18,
                            count: 26
                        )
                    }
                }
            }
        }

        guard state.weatherMode == .snow else {
            clearWindowCaps()
            return
        }

        ensureSprites()

        let activeIDs = Set(screenWindows.map { $0.id })
        for (id, node) in capNodes where !activeIDs.contains(id) {
            node.container.removeFromSuperlayer()
            capNodes.removeValue(forKey: id)
        }

        let stateKey = "\(state.resolvedIsDarkPalette)|\(state.showSnowStars)|\(state.windowSnowSize.rawValue)"

        var lastAssignedArchetype: UndulationArchetype? = nil
        for info in screenWindows {
            let node: WindowCapNode
            var createdNew = false
            if let existing = capNodes[info.id] {
                node = existing
            } else {
                node = WindowCapNode(id: info.id)
                // Start cleanly at 0.06 so snow emerges smoothly & naturally in ~8–10s (中雪) instead of popping in or taking too long!
                rebuildUndulatingProfile(for: node, initialRetention: 0.06, excluding: lastAssignedArchetype)
                windowCapsContainer.addSublayer(node.container)
                capNodes[info.id] = node
                createdNew = true
            }
            lastAssignedArchetype = node.archetype

            // Pace natural snow accumulation by current snowfall density (小雪慢积 / 中雪自然 / 大雪稍快)
            let accumSpeedMul: CGFloat
            switch state.density {
            case .minimal: accumSpeedMul = 0.62
            case .refined: accumSpeedMul = 1.00
            case .gentle:  accumSpeedMul = 1.65
            }

            // Smoothly step retention toward targets & gradually accumulate over time
            var retentionChanged = false
            if now >= node.regrowPauseUntil {
                if node.pendingReroll && node.averageRetention < 0.05 {
                    rebuildUndulatingProfile(for: node, initialRetention: 0.02, excluding: node.archetype)
                    node.pendingReroll = false
                    retentionChanged = true
                }
                for i in node.clouds.indices {
                    if node.clouds[i].target < 1.0 {
                        node.clouds[i].target = min(1.0, node.clouds[i].target + node.clouds[i].regrowRate * accumSpeedMul * CGFloat(dt))
                    }
                }
            }

            for i in node.clouds.indices {
                let diff = node.clouds[i].target - node.clouds[i].current
                if abs(diff) > 0.006 {
                    let rate: Double = diff < 0 ? 7.0 : 1.8
                    let blend = CGFloat(1.0 - exp(-rate * dt))
                    node.clouds[i].current += diff * blend
                    retentionChanged = true
                } else if node.clouds[i].current != node.clouds[i].target {
                    node.clouds[i].current = node.clouds[i].target
                    retentionChanged = true
                }
            }

            let geomChanged = node.lastWindowFrame != info.frame
                || node.lastSpan != info.visibleTopSpan
                || node.lastLayoutKey != stateKey

            if createdNew || node.needsRelayout || geomChanged || retentionChanged {
                let pureTranslation = !createdNew
                    && !node.needsRelayout
                    && !retentionChanged
                    && node.lastLayoutKey == stateKey
                    && abs((node.lastSpan.upperBound - node.lastSpan.lowerBound) - (info.visibleTopSpan.upperBound - info.visibleTopSpan.lowerBound)) < 0.5

                if pureTranslation {
                    // Ultra-fast single-property GPU translation during window drag (zero sublayer churn!)
                    let localMinX = info.visibleTopSpan.lowerBound - screenFrame.origin.x
                    let localTopY = info.frame.maxY - screenFrame.origin.y
                    let spanW = max(80, info.visibleTopSpan.upperBound - info.visibleTopSpan.lowerBound)
                    let containerH = node.container.bounds.height
                    CATransaction.begin()
                    CATransaction.setDisableActions(true)
                    node.container.frame = CGRect(x: localMinX, y: localTopY - 1.5, width: spanW, height: containerH)
                    CATransaction.commit()
                    node.lastTopRect.origin = CGPoint(x: localMinX + 10.0, y: localTopY - 4.0)
                } else {
                    // Animate smoothly when thinning/regrowing; snap frame instantly when dragging window so zero lag!
                    let animateSoftly = retentionChanged && !geomChanged && !createdNew
                    layoutCapNode(node, info: info, animateClouds: animateSoftly)
                }
                node.lastWindowFrame = info.frame
                node.lastSpan = info.visibleTopSpan
                node.lastLayoutKey = stateKey
                node.needsRelayout = false
            }
        }
    }

    private func handleProgressiveShake(
        node: WindowCapNode,
        globalRect: CGRect,
        velocityX: CGFloat,
        velocityY: CGFloat,
        isHard: Bool,
        now: CFTimeInterval
    ) {
        guard node.averageRetention > 0.05 else { return }
        node.regrowPauseUntil = now + 1.25

        let inset: CGFloat = 12
        let innerMinX = globalRect.minX + inset
        let innerW = max(60, globalRect.width - inset * 2)

        // Pick 2 local crumble centers on light shake so snow visibly crumbles in natural patches,
        // or shed broadly across the entire top edge on a hard/vigorous shake!
        let centers: [CGFloat] = isHard
            ? [0.22, 0.50, 0.78]
            : [CGFloat.random(in: 0.16...0.44), CGFloat.random(in: 0.56...0.84)]

        var anyDropped = false
        for i in node.clouds.indices {
            let u = node.clouds[i].u
            let drop: CGFloat
            if isHard {
                drop = CGFloat.random(in: 0.86...1.05)
            } else {
                var hit: CGFloat = 0.14
                for c in centers {
                    let d = (u - c) / 0.21
                    hit = max(hit, 0.78 * exp(-d * d))
                }
                drop = hit * CGFloat.random(in: 0.78...1.12)
            }

            let before = node.clouds[i].target
            let after = max(0.0, before - drop)
            let delta = before - after
            node.clouds[i].target = after

            if delta > 0.08 {
                anyDropped = true
                let patchX = innerMinX + u * innerW
                let patchSpan = max(24, node.clouds[i].rxFrac * innerW)
                let spawnN = isHard ? 4 : max(2, Int(round(delta * 5.0)))
                spawnSheddingBurst(
                    globalMinX: patchX - patchSpan * 0.5,
                    globalSpan: patchSpan,
                    globalTopY: globalRect.maxY,
                    velocityX: velocityX,
                    velocityY: velocityY,
                    count: spawnN
                )
            }
        }

        if anyDropped {
            node.needsRelayout = true
        }
        if node.clouds.allSatisfy({ $0.target <= 0.04 }) {
            node.pendingReroll = true
        }
    }

    private func clearWindowCaps() {
        guard !capNodes.isEmpty else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        capNodes.values.forEach { $0.container.removeFromSuperlayer() }
        capNodes.removeAll()
        CATransaction.commit()
    }

    private func refreshAllCapTexturesAndLayout(animated: Bool) {
        for info in latestWindows {
            if let node = capNodes[info.id] {
                layoutCapNode(node, info: info, animateClouds: animated)
                node.lastWindowFrame = info.frame
                node.lastSpan = info.visibleTopSpan
                node.needsRelayout = false
            }
        }
    }

    private func layoutCapNode(_ node: WindowCapNode, info: TrackedWindowInfo, animateClouds: Bool) {
        let state = AppState.shared
        let scale = backingScale()
        let baseMaxH = state.windowSnowSize.maxHeightPt

        let localMinX = info.visibleTopSpan.lowerBound - screenFrame.origin.x
        let localMaxX = info.visibleTopSpan.upperBound - screenFrame.origin.x
        let spanW = max(80, localMaxX - localMinX)
        let localTopY = info.frame.maxY - screenFrame.origin.y

        // Strictly inside macOS rounded corners (never overflows past window border!)
        let cornerInset: CGFloat = 10.0
        let innerW = max(56, spanW - cornerInset * 2)
        let containerH = max(54, baseMaxH * 2.4)

        node.lastTopRect = CGRect(x: localMinX + cornerInset, y: localTopY - 4, width: innerW, height: baseMaxH * 1.4)

        // Flush 1.5pt onto top border of window so downward drags never open a bright slit under the snow
        let baseAnchorY: CGFloat = 0.0
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        node.container.frame = CGRect(x: localMinX, y: localTopY - 1.5, width: spanW, height: containerH)
        CATransaction.commit()

        // Cloud & sparkle updates animate smoothly during shake thinning & gentle regrowth!
        CATransaction.begin()
        CATransaction.setDisableActions(!animateClouds)
        if animateClouds {
            CATransaction.setAnimationDuration(0.24)
            CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeOut))
        }

        for spec in node.clouds {
            let ret = spec.current
            let cx = cornerInset + spec.u * innerW
            let diameterW = max(34, spec.rxFrac * innerW * 2.75)
            let radiusH = max(2.0, baseMaxH * spec.hMul * ret)
            let diameterH = radiusH * 2.0

            spec.layer.contents = spec.isCorePillow ? snowCoreSprite : mistCloudSprite
            spec.layer.contentsScale = scale
            spec.layer.bounds = CGRect(x: 0, y: 0, width: diameterW, height: diameterH)
            spec.layer.position = CGPoint(x: cx, y: baseAnchorY)
            spec.layer.opacity = ret <= 0.015 ? 0.0 : (spec.alphaMul * Float(min(1.0, 0.25 + ret * 0.75)))
        }

        let showStars = state.showSnowStars
        for st in node.stars {
            let nearest = node.clouds.min(by: { abs($0.u - st.u) < abs($1.u - st.u) })
            let localRet = nearest?.current ?? 0
            let localH = baseMaxH * (nearest?.hMul ?? 0.6) * localRet

            st.layer.contents = starSprite
            st.layer.contentsScale = scale
            st.layer.isHidden = !showStars || localRet < 0.35 || localH < 4.0
            let gx = cornerInset + st.u * innerW
            let gy = baseAnchorY + max(2.5, localH * st.yFrac)
            st.layer.position = CGPoint(x: gx, y: gy)
        }

        CATransaction.commit()
    }

    // MARK: - 3-Tier Natural Ice-Blue Snow Shedding Physics (Clumps + Flakes + Wispy Mist)

    private func spawnSheddingBurst(
        globalMinX: CGFloat,
        globalSpan: CGFloat,
        globalTopY: CGFloat,
        velocityX: CGFloat,
        velocityY: CGFloat,
        count: Int
    ) {
        guard activeShedCount < 110 else { return }
        ensureSprites()

        let scale = backingScale()
        let localMinX = globalMinX - screenFrame.origin.x
        let localTopY = globalTopY - screenFrame.origin.y
        let clampedVX = max(-140, min(140, velocityX * 0.32))

        for i in 0..<count {
            guard activeShedCount < 110 else { break }
            activeShedCount += 1

            let tier = (i % 4 == 0) ? 0 : ((i % 3 == 0) ? 1 : 2) // 0=clump, 1=mist puff, 2=flake
            let layer = CALayer()
            let sz: CGFloat = tier == 0
                ? CGFloat.random(in: 7.5...13.0)
                : (tier == 1 ? CGFloat.random(in: 12.0...20.0) : CGFloat.random(in: 4.0...7.0))
            layer.bounds = CGRect(x: 0, y: 0, width: sz, height: sz)
            layer.contents = tier == 1 ? mistPuffSprite : (tier == 0 ? clumpSprite : moteSprite)
            layer.contentsScale = scale

            let startX = localMinX + CGFloat.random(in: 0...max(4, globalSpan))
            let startY = localTopY + CGFloat.random(in: 0...8)
            layer.position = CGPoint(x: startX, y: startY)
            layer.opacity = 0.0

            let vx = clampedVX + CGFloat.random(in: -46...46)
            let peakVy: CGFloat = tier == 1
                ? CGFloat.random(in: 12...28)
                : (CGFloat.random(in: 6...22) + max(0, velocityY * 0.10))
            let dropDist: CGFloat = tier == 1
                ? CGFloat.random(in: 55...115)
                : (tier == 0 ? CGFloat.random(in: 135...265) : CGFloat.random(in: 105...210))
            let dur: Double = tier == 1
                ? Double.random(in: 0.72...1.15)
                : Double.random(in: 1.05...1.75)

            let path = CGMutablePath()
            path.move(to: CGPoint(x: startX, y: startY))
            path.addQuadCurve(
                to: CGPoint(x: startX + vx * CGFloat(dur), y: startY - dropDist),
                control: CGPoint(x: startX + vx * CGFloat(dur) * 0.48, y: startY + peakVy)
            )

            let move = CAKeyframeAnimation(keyPath: "position")
            move.path = path
            move.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 0.08, 0.82, 0.94)

            let peakAlpha: Float = tier == 1 ? 0.42 : 0.90
            let fade = CAKeyframeAnimation(keyPath: "opacity")
            fade.values = [0.0, peakAlpha, peakAlpha * 0.72, 0.0]
            fade.keyTimes = [0.0, 0.14, 0.64, 1.0]

            let scaleAnim = CABasicAnimation(keyPath: "transform.scale")
            scaleAnim.fromValue = tier == 1 ? 0.85 : 1.05
            scaleAnim.toValue = tier == 1 ? 1.45 : 0.45

            let grp = CAAnimationGroup()
            grp.animations = [move, fade, scaleAnim]
            grp.duration = dur
            grp.fillMode = .forwards
            grp.isRemovedOnCompletion = false

            sheddingContainer.addSublayer(layer)
            CATransaction.begin()
            CATransaction.setCompletionBlock { [weak self, weak layer] in
                layer?.removeFromSuperlayer()
                self?.activeShedCount = max(0, (self?.activeShedCount ?? 1) - 1)
            }
            layer.add(grp, forKey: "shed")
            CATransaction.commit()
        }
    }

    // MARK: - Cursor Wind Breeze Interaction

    func handleCursorWind(globalPoint: CGPoint, delta: CGVector) {
        let state = AppState.shared
        guard state.isEnabled && state.enableCursorWind else { return }
        guard screenFrame.contains(globalPoint) else { return }
        guard activeWindCount < 42 else { return }

        ensureSprites()

        let localPt = CGPoint(
            x: globalPoint.x - screenFrame.origin.x,
            y: globalPoint.y - screenFrame.origin.y
        )

        let brushingCap = (state.weatherMode == .snow) && capNodes.values.contains { $0.lastTopRect.insetBy(dx: -8, dy: -12).contains(localPt) }
        let burstCount = brushingCap ? 4 : 2
        let scale = backingScale()

        for _ in 0..<burstCount {
            guard activeWindCount < 42 else { break }
            activeWindCount += 1

            let layer = CALayer()
            let isRain = (state.weatherMode == .rain)
            let sz: CGFloat = brushingCap ? CGFloat.random(in: 5.5...9.5) : (isRain ? CGFloat.random(in: 3.5...6.0) : CGFloat.random(in: 4.5...8.0))
            layer.bounds = CGRect(x: 0, y: 0, width: sz, height: sz)
            layer.contents = brushingCap ? clumpSprite : moteSprite
            layer.contentsScale = scale

            let sx = localPt.x + CGFloat.random(in: -10...10)
            let sy = localPt.y + CGFloat.random(in: -10...10)
            layer.position = CGPoint(x: sx, y: sy)
            layer.opacity = 0.0

            let driftX = delta.dx * CGFloat.random(in: 1.4...2.4) + CGFloat.random(in: -18...18)
            let driftY = delta.dy * CGFloat.random(in: 0.7...1.3) + (brushingCap ? CGFloat.random(in: 10...28) : CGFloat.random(in: -22...12))
            let dur = Double.random(in: 0.42...0.78)

            let move = CABasicAnimation(keyPath: "position")
            move.fromValue = CGPoint(x: sx, y: sy)
            move.toValue = CGPoint(x: sx + driftX, y: sy + driftY)
            move.timingFunction = CAMediaTimingFunction(name: .easeOut)

            let op = CAKeyframeAnimation(keyPath: "opacity")
            op.values = [0.0, brushingCap ? 0.84 : 0.60, 0.0]
            op.keyTimes = [0.0, 0.22, 1.0]

            let sc = CABasicAnimation(keyPath: "transform.scale")
            sc.fromValue = 1.0
            sc.toValue = 0.35

            let grp = CAAnimationGroup()
            grp.animations = [move, op, sc]
            grp.duration = dur
            grp.fillMode = .forwards
            grp.isRemovedOnCompletion = false

            windMotesContainer.addSublayer(layer)
            CATransaction.begin()
            CATransaction.setCompletionBlock { [weak self, weak layer] in
                layer?.removeFromSuperlayer()
                self?.activeWindCount = max(0, (self?.activeWindCount ?? 1) - 1)
            }
            layer.add(grp, forKey: "windMote")
            CATransaction.commit()
        }
    }

    // MARK: - Window-Top Ambient Accents (Snow Wind-Swept Frost Wisps & Rain Splash Droplets)

    private func startWindowAccentTimer() {
        windowAccentTimer?.invalidate()
        let t = Timer(timeInterval: 0.52, repeats: true) { [weak self] _ in
            self?.spawnWindowAccentIfNeeded()
        }
        RunLoop.main.add(t, forMode: .common)
        windowAccentTimer = t
    }

    private func spawnWindowAccentIfNeeded() {
        let state = AppState.shared
        guard state.isEnabled,
              state.enableWindowSnow,
              state.layerDepth == .foreground else {
            return
        }
        if state.weatherMode == .rain {
            spawnRainWindowSplashIfNeeded()
        } else {
            spawnSnowWindowWispIfNeeded()
        }
    }

    /// Delicate wind-swept snow-dust wisp gently curling downwind off the frontmost snow-capped window.
    /// Zero extra textures or timers; reuses cached `mistPuffSprite` / `moteSprite` and `activeWindCount` cap.
    private func spawnSnowWindowWispIfNeeded() {
        let state = AppState.shared
        guard let front = latestWindows.first,
              let node = capNodes[front.id],
              node.averageRetention > 0.25,
              activeWindCount < 38 else {
            return
        }

        // Pace snow-dust wisp cadence & richness by snow-drift abundance (积雪丰盈程度: 轻薄 / 适中 / 丰盈)
        let spawnChance: Double
        let sizeMul: CGFloat
        let alphaMul: Float
        switch state.driftThickness {
        case .thin:
            spawnChance = 0.35
            sizeMul = 0.82
            alphaMul = 0.78
        case .medium:
            spawnChance = 0.70
            sizeMul = 1.00
            alphaMul = 1.00
        case .lush:
            spawnChance = 1.00
            sizeMul = 1.24
            alphaMul = 1.22
        }
        guard Double.random(in: 0...1) <= spawnChance else { return }

        let localMinX = front.visibleTopSpan.lowerBound - screenFrame.origin.x + 16
        let localMaxX = front.visibleTopSpan.upperBound - screenFrame.origin.x - 16
        guard localMaxX > localMinX + 48 else { return }

        ensureSprites()
        let scale = backingScale()
        let isDark = state.resolvedIsDarkPalette

        let u = CGFloat.random(in: 0.08...0.88)
        let startX = localMinX + u * (localMaxX - localMinX)
        let nearest = node.clouds.min(by: { abs($0.u - u) < abs($1.u - u) })
        let localCrestH = state.windowSnowSize.maxHeightPt * (nearest?.hMul ?? 0.65) * (nearest?.current ?? node.averageRetention)
        let startY = (front.frame.maxY - screenFrame.origin.y) + max(2.0, localCrestH * CGFloat.random(in: 0.35...0.75))

        let driftX = CGFloat.random(in: 22...50) * (0.90 + 0.12 * sizeMul)
        let liftY = CGFloat.random(in: 10...22) * sizeMul
        let dur = Double.random(in: 1.35...2.15)

        // 1. Primary wispy snow-dust veil curling softly downwind
        spawnSingleSnowWispParticle(
            sprite: mistPuffSprite,
            size: CGFloat.random(in: 11.0...18.5) * sizeMul,
            start: CGPoint(x: startX, y: startY),
            driftX: driftX,
            liftY: liftY,
            peakAlpha: min(0.72, (isDark ? Float.random(in: 0.34...0.48) : Float.random(in: 0.38...0.54)) * alphaMul),
            scaleFrom: 0.76,
            scaleTo: 1.38,
            duration: dur,
            scale: scale
        )

        // 2. Delicate companion sparkling powder speck trailing slightly behind
        if activeWindCount < 40 {
            spawnSingleSnowWispParticle(
                sprite: moteSprite,
                size: CGFloat.random(in: 4.0...6.5) * sizeMul,
                start: CGPoint(x: startX - CGFloat.random(in: 2...8), y: startY + CGFloat.random(in: 0...4)),
                driftX: driftX * CGFloat.random(in: 0.80...1.12),
                liftY: liftY * CGFloat.random(in: 0.75...1.18),
                peakAlpha: min(0.88, (isDark ? Float.random(in: 0.56...0.78) : Float.random(in: 0.52...0.72)) * alphaMul),
                scaleFrom: 0.95,
                scaleTo: 0.42,
                duration: dur * 0.88,
                scale: scale
            )
        }
    }

    private func spawnSingleSnowWispParticle(
        sprite: CGImage?,
        size: CGFloat,
        start: CGPoint,
        driftX: CGFloat,
        liftY: CGFloat,
        peakAlpha: Float,
        scaleFrom: CGFloat,
        scaleTo: CGFloat,
        duration: Double,
        scale: CGFloat
    ) {
        guard activeWindCount < 42, let sprite else { return }
        activeWindCount += 1

        let layer = CALayer()
        layer.bounds = CGRect(x: 0, y: 0, width: size, height: size)
        layer.contents = sprite
        layer.contentsScale = scale
        layer.position = start
        layer.opacity = 0.0

        let path = CGMutablePath()
        path.move(to: start)
        path.addQuadCurve(
            to: CGPoint(x: start.x + driftX, y: start.y + liftY * 0.42),
            control: CGPoint(x: start.x + driftX * 0.46, y: start.y + liftY)
        )

        let move = CAKeyframeAnimation(keyPath: "position")
        move.path = path
        move.timingFunction = CAMediaTimingFunction(name: .easeOut)

        let fade = CAKeyframeAnimation(keyPath: "opacity")
        fade.values = [0.0, peakAlpha, peakAlpha * 0.62, 0.0]
        fade.keyTimes = [0.0, 0.24, 0.65, 1.0]

        let sc = CABasicAnimation(keyPath: "transform.scale")
        sc.fromValue = scaleFrom
        sc.toValue = scaleTo

        let grp = CAAnimationGroup()
        grp.animations = [move, fade, sc]
        grp.duration = duration
        grp.fillMode = .forwards
        grp.isRemovedOnCompletion = false

        windMotesContainer.addSublayer(layer)
        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self, weak layer] in
            layer?.removeFromSuperlayer()
            self?.activeWindCount = max(0, (self?.activeWindCount ?? 1) - 1)
        }
        layer.add(grp, forKey: "snowWinWisp")
        CATransaction.commit()
    }

    private func spawnRainWindowSplashIfNeeded() {
        let state = AppState.shared
        guard state.isEnabled,
              state.weatherMode == .rain,
              state.enableWindowSnow,
              state.layerDepth == .foreground,
              let front = latestWindows.first else {
            return
        }

        let localMinX = front.visibleTopSpan.lowerBound - screenFrame.origin.x + 12
        let localMaxX = front.visibleTopSpan.upperBound - screenFrame.origin.x - 12
        guard localMaxX > localMinX + 40 else { return }

        let impactX = CGFloat.random(in: localMinX...localMaxX)
        let impactY = front.frame.maxY - screenFrame.origin.y
        let isDark = state.resolvedIsDarkPalette
        let scale = backingScale()

        for dir in [-1.0, 1.0] {
            guard activeWindCount < 42 else { break }
            activeWindCount += 1

            let drop = CALayer()
            let sz = CGFloat.random(in: 3.5...5.5)
            drop.bounds = CGRect(x: 0, y: 0, width: sz, height: sz)
            drop.contents = moteSprite
            drop.contentsScale = scale
            drop.position = CGPoint(x: impactX, y: impactY)
            drop.opacity = 0.0

            let hopX = CGFloat(dir) * CGFloat.random(in: 7...18)
            let hopH = CGFloat.random(in: 9...19)
            let path = CGMutablePath()
            path.move(to: CGPoint(x: impactX, y: impactY))
            path.addQuadCurve(
                to: CGPoint(x: impactX + hopX, y: impactY - 2),
                control: CGPoint(x: impactX + hopX * 0.5, y: impactY + hopH)
            )

            let move = CAKeyframeAnimation(keyPath: "position")
            move.path = path
            let fade = CAKeyframeAnimation(keyPath: "opacity")
            fade.values = [0.0, isDark ? 0.78 : 0.70, 0.0]
            fade.keyTimes = [0.0, 0.25, 1.0]

            let grp = CAAnimationGroup()
            grp.animations = [move, fade]
            grp.duration = Double.random(in: 0.34...0.52)
            grp.fillMode = .forwards
            grp.isRemovedOnCompletion = false

            windMotesContainer.addSublayer(drop)
            CATransaction.begin()
            CATransaction.setCompletionBlock { [weak self, weak drop] in
                drop?.removeFromSuperlayer()
                self?.activeWindCount = max(0, (self?.activeWindCount ?? 1) - 1)
            }
            drop.add(grp, forKey: "rainWinSplash")
            CATransaction.commit()
        }
    }

    // MARK: - Cached Retina Sprites (Cohesive FrostVeil Glacial Ice-Blue Palette)

    private func ensureSprites() {
        let isDark = AppState.shared.resolvedIsDarkPalette
        if lastDark == isDark && mistCloudSprite != nil && snowCoreSprite != nil && clumpSprite != nil && mistPuffSprite != nil && moteSprite != nil && starSprite != nil {
            return
        }
        let scale = backingScale()
        mistCloudSprite = makeL3MistCloudSprite(scale: scale, isDark: isDark, brightCore: false)
        snowCoreSprite = makeL3MistCloudSprite(scale: scale, isDark: isDark, brightCore: true)
        clumpSprite = makeSoftParticle(pt: 14, scale: scale, isDark: isDark, crispCore: true)
        mistPuffSprite = makeSoftParticle(pt: 20, scale: scale, isDark: isDark, crispCore: false)
        moteSprite = makeSoftParticle(pt: 10, scale: scale, isDark: isDark, crispCore: false)
        starSprite = makeStarSprite(pt: 16, scale: scale, isDark: isDark)
        lastDark = isDark
    }

    /// Ultra-feathered 3-strata radial frost-mist cloud matching FrostVeil's bottom L3 ice-blue palette.
    private func makeL3MistCloudSprite(scale: CGFloat, isDark: Bool, brightCore: Bool) -> CGImage? {
        let pt: CGFloat = 128
        let px = max(32, Int(ceil(pt * scale)))
        let cs = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0,
            space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        ctx.scaleBy(x: scale, y: scale)
        let c = CGPoint(x: pt * 0.5, y: pt * 0.5)
        let r = pt * 0.48

        let colors: [CGColor]
        if isDark {
            // On dark wallpapers: luminous moon-white ice core fading outward into glacial blue mist
            colors = [
                CGColor(red: 0.94, green: 0.97, blue: 1.00, alpha: brightCore ? 0.84 : 0.70),
                CGColor(red: 0.80, green: 0.90, blue: 1.00, alpha: brightCore ? 0.58 : 0.46),
                CGColor(red: 0.65, green: 0.82, blue: 0.98, alpha: brightCore ? 0.24 : 0.20),
                CGColor(red: 0.65, green: 0.82, blue: 0.98, alpha: 0.00),
            ]
        } else {
            // On light/white UI: SOLID glacial ice-blue core at the bottom border fading upward into pale ice mist
            // (NEVER a pure-white center inside a blue ring, which looks like hollow white gaps on white pages!)
            colors = [
                CGColor(red: brightCore ? 0.56 : 0.62, green: brightCore ? 0.76 : 0.80, blue: 0.97, alpha: brightCore ? 0.72 : 0.56),
                CGColor(red: brightCore ? 0.68 : 0.72, green: brightCore ? 0.83 : 0.86, blue: 0.98, alpha: brightCore ? 0.48 : 0.36),
                CGColor(red: 0.78, green: 0.89, blue: 0.99, alpha: brightCore ? 0.20 : 0.14),
                CGColor(red: 0.78, green: 0.89, blue: 0.99, alpha: 0.00),
            ]
        }

        if let grad = CGGradient(colorsSpace: cs, colors: colors as CFArray, locations: [0.0, 0.36, 0.70, 1.0]) {
            ctx.drawRadialGradient(grad, startCenter: c, startRadius: 0, endCenter: c, endRadius: r, options: [])
        }
        return ctx.makeImage()
    }

    private func makeSoftParticle(pt: CGFloat, scale: CGFloat, isDark: Bool, crispCore: Bool) -> CGImage? {
        let px = max(6, Int(ceil(pt * scale)))
        let cs = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0,
            space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        ctx.scaleBy(x: scale, y: scale)
        let c = CGPoint(x: pt * 0.5, y: pt * 0.5)
        let colors: [CGColor] = isDark
            ? [
                CGColor(red: 0.96, green: 0.99, blue: 1.0, alpha: crispCore ? 0.94 : 0.78),
                CGColor(red: 0.78, green: 0.90, blue: 1.0, alpha: crispCore ? 0.54 : 0.34),
                CGColor(red: 0.70, green: 0.86, blue: 1.0, alpha: 0.0),
            ]
            : [
                CGColor(red: 0.91, green: 0.96, blue: 1.0, alpha: crispCore ? 0.92 : 0.76),
                CGColor(red: 0.58, green: 0.78, blue: 0.98, alpha: crispCore ? 0.62 : 0.42),
                CGColor(red: 0.58, green: 0.78, blue: 0.98, alpha: 0.0),
            ]
        if let grad = CGGradient(colorsSpace: cs, colors: colors as CFArray, locations: [0.0, 0.45, 1.0]) {
            ctx.drawRadialGradient(grad, startCenter: c, startRadius: 0, endCenter: c, endRadius: pt * 0.48, options: [])
        }
        return ctx.makeImage()
    }

    private func makeStarSprite(pt: CGFloat, scale: CGFloat, isDark: Bool) -> CGImage? {
        let px = max(8, Int(ceil(pt * scale)))
        let cs = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0,
            space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        ctx.scaleBy(x: scale, y: scale)
        let c = CGPoint(x: pt * 0.5, y: pt * 0.5)
        let r = pt * 0.42
        if let grad = CGGradient(
            colorsSpace: cs,
            colors: [
                CGColor(red: 1, green: 1, blue: 1, alpha: isDark ? 0.58 : 0.50),
                CGColor(red: 0.64, green: 0.82, blue: 0.99, alpha: 0.0),
            ] as CFArray,
            locations: [0.0, 1.0]
        ) {
            ctx.drawRadialGradient(grad, startCenter: c, startRadius: 0, endCenter: c, endRadius: pt * 0.48, options: [])
        }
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
}
