import AppKit
import SwiftUI

/// Exact per-theme coordinate specification measured from the 2.5x Retina single-unit V5 masters
/// (755×913 px light & 770×846 px dark), guaranteeing zero stretching and pixel-accurate alignment.
struct V5MasterGeometry {
    let srcW: CGFloat
    let srcH: CGFloat
    let viewW: CGFloat
    let viewH: CGFloat
    let scale: CGFloat

    let pillCenter: CGPoint
    let pillLedOffsetX: CGFloat
    let pillThumbOnOffsetX: CGFloat
    let pillThumbOffOffsetX: CGFloat
    let thumbSize: CGFloat

    let glassRect: CGRect
    let glassCornerR: CGFloat

    let knobCenter: CGPoint
    let knobSize: CGFloat
    let arcRadius: CGFloat

    let slotCenters: [CGFloat]
    let iconCy: CGFloat
    let iconSize: CGSize
    let dotY: CGFloat
    let slotTopY: CGFloat
    let slotBottomY: CGFloat
    let capTopY: CGFloat
    let capBottomY: CGFloat
    let capSize: CGSize
    let dividerY: CGFloat
    let latchCenter: CGPoint

    func s(_ px: CGFloat) -> CGFloat { px * scale }

    static let exactV5: V5MasterGeometry = {
        // Exact 2x super-res coordinates of original locked V5 (551x606 * 2 = 1102x1212 -> 310x341 pt)
        let srcW: CGFloat = 1102
        let srcH: CGFloat = 1212
        let viewW: CGFloat = 310
        let scale = viewW / srcW // 0.2813 -> 3.55x source pixels
        let viewH = round(srcH * scale) // 341 pt
        return V5MasterGeometry(
            srcW: srcW, srcH: srcH, viewW: viewW, viewH: viewH, scale: scale,
            pillCenter: CGPoint(x: 892, y: 130),
            pillLedOffsetX: -66,
            pillThumbOnOffsetX: 70,
            pillThumbOffOffsetX: -62,
            thumbSize: 88,
            glassRect: CGRect(x: 113, y: 273, width: 540, height: 243),
            glassCornerR: 16,
            knobCenter: CGPoint(x: 886, y: 418),
            knobSize: 192,
            arcRadius: 116,
            slotCenters: [166, 358, 550, 742, 934],
            iconCy: 678,
            iconSize: CGSize(width: 124, height: 104),
            dotY: 754,
            slotTopY: 814,
            slotBottomY: 1088,
            capTopY: 840,
            capBottomY: 1036,
            capSize: CGSize(width: 138, height: 100),
            dividerY: 606,
            latchCenter: CGPoint(x: 550, y: 1172)
        )
    }()

    static func forTheme(_ theme: PanelTheme) -> V5MasterGeometry {
        exactV5
    }
}

/// Hybrid 2.5x Retina Photorealistic V5 Hardware Instrument View:
/// - Real 2.5x Retina raytraced V5 chassis, knurled rotary dial, sculpted matte ceramic/cocoa fader caps,
///   circular toggle thumb, and authentic V5 debossed winter icons (100% authentic V5 materiality & proportions!)
/// - Layered with crisp Retina 90+ multi-depth live snow window, rain window, vintage powered-off radio LCD screen,
///   flush sunken pinpoint jewel LEDs, and slim translucent milky backlit slot light pipes.
struct V5InstrumentFrontView: View {
    @ObservedObject var state: AppState
    @ObservedObject var mixer: AudioMixer
    let isFrontVisible: Bool
    let onOpenSettings: () -> Void

    static func size(for theme: PanelTheme) -> NSSize {
        let g = V5MasterGeometry.forTheme(theme)
        return NSSize(width: g.viewW, height: g.viewH)
    }

    @State private var hudText: String? = nil
    @State private var hudToken: Int = 0
    @State private var isLatchHovered: Bool = false

    private var isDark: Bool { state.panelTheme == .dark }
    private var palette: V5Palette { V5Palette.forTheme(state.panelTheme) }
    private var g: V5MasterGeometry { V5MasterGeometry.forTheme(state.panelTheme) }

    private var currentTracks: [SoundTrackInfo] {
        let group: SoundGroup = state.weatherMode == .snow ? .winter : .rain
        return mixer.tracks.filter { $0.group == group }
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            // 1. Native 120Hz WindowServer drag surface behind chassis + 2.5x Retina V5 Chassis Base
            // Clicking any empty chassis surface triggers macOS hardware window drag without ever hijacking faders/knob!
            V5NativeWindowDragView()
                .frame(width: g.viewW, height: g.viewH)

            Group {
                if let chassis = V5SpriteLibrary.shared.chassis(isDark: isDark) {
                    Image(nsImage: chassis)
                        .resizable()
                        .interpolation(.high)
                        .frame(width: g.viewW, height: g.viewH)
                } else {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(LinearGradient(colors: [palette.bgTop, palette.bgBottom], startPoint: .top, endPoint: .bottom))
                        .frame(width: g.viewW, height: g.viewH)
                }
            }
            .allowsHitTesting(false)

            // 2. Top-Right Master Component Power Pill Switch (ON / OFF FrostVeil)
            topPowerSwitchLayer

            // 3. Live Crisp Retina Weather Window / Vintage Powered-Off Radio LCD Screen
            liveWeatherWindowLayer

            // 4. Rotating 2.5x Retina Knurled 3-Position Mode Dial (OFF · SNOW · RAIN)
            rotaryDialLayer

            // 5. 5-Channel Real V5 Debossed Icons + Flush Sunken Jewel LEDs + Slim Milky Light Pipes + Real V5 Fader Caps
            fiveChannelFaderDeck

            // 6. Featherlight Transient Status Pill (Only while actively dragging/switching)
            if let text = hudText {
                Text(text)
                    .font(.system(size: 9.5, weight: .medium, design: .rounded))
                    .foregroundStyle(isDark ? Color(red: 0.94, green: 0.90, blue: 0.84) : Color(red: 0.24, green: 0.22, blue: 0.19))
                    .padding(.horizontal, 8.5)
                    .padding(.vertical, 2.5)
                    .background(
                        Capsule(style: .continuous)
                            .fill(isDark ? Color(red: 0.12, green: 0.11, blue: 0.10).opacity(0.92) : Color(red: 0.98, green: 0.96, blue: 0.93).opacity(0.95))
                            .shadow(color: Color.black.opacity(isDark ? 0.50 : 0.15), radius: 4, y: 1.5)
                    )
                    .position(x: g.viewW * 0.5, y: g.s(g.dividerY))
                    .allowsHitTesting(false)
                    .transition(.opacity)
            }

            // 7. Bottom-Center Symmetrical Machined Drawer Latch Hit Area
            bottomDrawerLatchLayer
        }
        .frame(width: g.viewW, height: g.viewH)
    }

    // MARK: - Top-Right Master Component Power Pill Switch

    private var topPowerSwitchLayer: some View {
        let isPowerOn = state.isEnabled
        let isRain = (state.weatherMode == .rain)
        // Snow stays 100% locked (original V5 ice-blue / dark amber); Rain switches gracefully to soft rain-mist pale green!
        let ledCore: Color = isRain
            ? (isDark ? Color(red: 0.88, green: 0.99, blue: 0.92) : Color(red: 0.94, green: 0.995, blue: 0.96))
            : palette.masterLedCore
        let ledRing: Color = isRain
            ? (isDark ? Color(red: 0.42, green: 0.84, blue: 0.62) : Color(red: 0.48, green: 0.84, blue: 0.68))
            : palette.masterLedRing
        let ledGlow: Color = isRain
            ? (isDark ? Color(red: 0.36, green: 0.78, blue: 0.56) : Color(red: 0.44, green: 0.80, blue: 0.64))
            : palette.masterLedGlow

        return ZStack {
            // Subtle tight backlit whisper right around left slit (NO big spotlight blob washing the cavity!)
            if isPowerOn {
                Circle()
                    .fill(ledGlow.opacity(isDark ? 0.28 : 0.14))
                    .frame(width: g.s(32), height: g.s(32))
                    .blur(radius: 3.0)
                    .offset(x: g.s(g.pillLedOffsetX))
                    .animation(.easeInOut(duration: 0.28), value: isRain)
            }

            // Exact measured V5 white-core recessed LED vertical slit (measured from V5 pixels: core 8x34px, ring 13x39px!)
            ZStack {
                if isPowerOn {
                    Capsule(style: .continuous)
                        .fill(ledRing.opacity(isDark ? 0.85 : 0.55))
                        .frame(width: g.s(13.0), height: g.s(39.0))
                        .blur(radius: 0.95)
                        .shadow(color: ledGlow.opacity(isDark ? 0.80 : 0.45), radius: 2.0)
                    Capsule(style: .continuous)
                        .fill(ledCore)
                        .frame(width: g.s(8.0), height: g.s(34.0))
                        .blur(radius: 0.25)
                } else {
                    Capsule(style: .continuous)
                        .fill(Color.black.opacity(isDark ? 0.55 : 0.22))
                        .frame(width: g.s(7.5), height: g.s(30.0))
                }
            }
            .offset(x: g.s(g.pillLedOffsetX))
            .animation(.easeInOut(duration: 0.28), value: isRain)

            // Real 2.5x Retina V5 matte circular thumb knob sliding smoothly left (OFF) <-> right (ON)
            Group {
                if let thumbImg = V5SpriteLibrary.shared.toggleThumb(isDark: isDark) {
                    Image(nsImage: thumbImg)
                        .resizable()
                        .interpolation(.high)
                        .frame(width: g.s(g.thumbSize), height: g.s(g.thumbSize))
                } else {
                    Circle()
                        .fill(LinearGradient(colors: [palette.knobTop, palette.knobBottom], startPoint: .top, endPoint: .bottom))
                        .frame(width: g.s(60), height: g.s(60))
                }
            }
            .shadow(color: Color.black.opacity(isDark ? 0.72 : 0.28), radius: 2.2, x: 0.9, y: 1.5)
            .offset(x: isPowerOn ? g.s(g.pillThumbOnOffsetX) : g.s(g.pillThumbOffOffsetX))
            .animation(.spring(response: 0.22, dampingFraction: 0.78), value: isPowerOn)
        }
        .frame(width: g.s(248), height: g.s(112))
        .contentShape(Capsule())
        .onTapGesture {
            let nextOn = !state.isEnabled
            TactileSoundEngine.shared.play(nextOn ? .toggleOn : .toggleOff)
            withAnimation(.easeInOut(duration: 0.32)) {
                state.isEnabled = nextOn
            }
            if nextOn {
                mixer.resumeAfterPowerOn()
                flashHUD("\(state.weatherMode.title) · 已开启")
            } else {
                mixer.suspendForPowerOff()
                flashHUD("组件已关闭")
            }
        }
        .position(x: g.s(g.pillCenter.x), y: g.s(g.pillCenter.y))
        .help(isPowerOn ? "关闭 FrostVeil（休眠熄屏）" : "开启 FrostVeil")
    }

    // MARK: - Live Crisp Retina Weather Window / Vintage Powered-Off Radio Screen

    private var liveWeatherWindowLayer: some View {
        let winW = g.s(g.glassRect.width)
        let winH = g.s(g.glassRect.height)
        let cornerR = g.s(g.glassCornerR)

        return ZStack {
            V5RetinaWeatherWindow(
                weather: state.weatherMode,
                isActive: state.isEnabled,
                isDark: isDark,
                isPanelVisible: isFrontVisible
            )

            // Subtle glass-seating inner edge shadow hugging the real 3D sloped V5 bezel
            RoundedRectangle(cornerRadius: cornerR, style: .continuous)
                .stroke(
                    LinearGradient(
                        colors: [
                            Color.black.opacity(state.isEnabled ? (isDark ? 0.50 : 0.16) : 0.65),
                            Color.black.opacity(state.isEnabled ? (isDark ? 0.18 : 0.05) : 0.28),
                            Color.white.opacity(isDark ? 0.06 : 0.25)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1.1
                )
                .allowsHitTesting(false)
        }
        .frame(width: winW, height: winH)
        .clipShape(RoundedRectangle(cornerRadius: cornerR, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: cornerR, style: .continuous))
        .onTapGesture {
            if !state.isEnabled {
                withAnimation(.easeInOut(duration: 0.32)) {
                    state.isEnabled = true
                }
                mixer.resumeAfterPowerOn()
                TactileSoundEngine.shared.play(.toggleOn)
                flashHUD(state.weatherMode.title)
            } else {
                state.weatherMode = state.weatherMode == .snow ? .rain : .snow
                TactileSoundEngine.shared.play(.keyPress)
                flashHUD(state.weatherMode.title)
            }
        }
        .position(x: g.s(g.glassRect.midX), y: g.s(g.glassRect.midY))
        .help(state.isEnabled ? "点击切换冬日微雪 / 静谧雨景" : "点击唤醒屏幕并开启组件")
    }

    // MARK: - Rotating 2.5x Retina Knurled 3-Position Mode Dial (Isolated View for Locked 120Hz GPU Spin)

    private var rotaryDialLayer: some View {
        let modelDetentIdx: Int = !state.isEnabled ? 0 : (state.weatherMode == .snow ? 1 : 2)
        return V5RotaryModeDialView(
            modelDetentIdx: modelDetentIdx,
            g: g,
            isDark: isDark,
            palette: palette,
            onCommit: { targetIdx in
                let enabled = (targetIdx != 0)
                let weather: WeatherMode = (targetIdx == 1) ? .snow : (targetIdx == 2 ? .rain : state.weatherMode)
                let wasEnabled = state.isEnabled
                state.isEnabled = enabled
                state.weatherMode = weather
                if wasEnabled && !enabled {
                    mixer.suspendForPowerOff()
                } else if !wasEnabled && enabled {
                    mixer.resumeAfterPowerOn()
                }
                flashHUD(enabled ? weather.title : "组件已关闭")
            }
        )
    }

    // MARK: - 5-Channel Vertical Hardware Faders

    private var fiveChannelFaderDeck: some View {
        let tracks = currentTracks
        return ZStack(alignment: .topLeading) {
            ForEach(Array(tracks.prefix(5).enumerated()), id: \.element.id) { idx, track in
                V5HybridChannel(
                    track: track,
                    centerX: g.s(g.slotCenters[idx]),
                    g: g,
                    isDark: isDark,
                    palette: palette,
                    mixer: mixer,
                    onHUD: { text in flashHUD(text) }
                )
            }
        }
    }

    // MARK: - Bottom-Center Symmetrical Drawer Latch Hit Area

    private var bottomDrawerLatchLayer: some View {
        ZStack {
            if isLatchHovered {
                Capsule(style: .continuous)
                    .fill(isDark ? Color(red: 0.94, green: 0.88, blue: 0.78).opacity(0.20) : Color.black.opacity(0.08))
                    .frame(width: g.s(92), height: g.s(14))
                    .transition(.opacity)
            }
        }
        .frame(width: g.s(160), height: g.s(44))
        .contentShape(Rectangle())
        .onHover { hovering in
            withAnimation(.easeInOut(duration: 0.14)) { isLatchHovered = hovering }
        }
        .onTapGesture {
            TactileSoundEngine.shared.play(.keyPress)
            onOpenSettings()
        }
        .position(x: g.s(g.latchCenter.x), y: g.s(g.latchCenter.y))
        .help("打开视觉与通用设置")
    }

    private func flashHUD(_ text: String) {
        hudToken += 1
        let token = hudToken
        withAnimation(.easeOut(duration: 0.14)) { hudText = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.15) {
            if hudToken == token {
                withAnimation(.easeInOut(duration: 0.24)) { hudText = nil }
            }
        }
    }
}

// MARK: - World-Space Lit Rotating Pointer Groove (Fixed Top-Left Studio Light at Any Angle!)

// MARK: - Isolated 120Hz GPU Rotary Mode Dial (Zero Parent Re-renders During Spin / Drag)

private struct V5RotaryModeDialView: View {
    let modelDetentIdx: Int
    let g: V5MasterGeometry
    let isDark: Bool
    let palette: V5Palette
    let onCommit: (Int) -> Void

    @State private var visualDetentIdx: Int? = nil
    @State private var dragAngle: Double? = nil
    @State private var dragStartAngle: Double? = nil
    @State private var dragDetentIdx: Int? = nil
    @State private var detentPressed: Bool = false
    @State private var commitToken: Int = 0

    private var activeDetentIdx: Int {
        dragDetentIdx ?? visualDetentIdx ?? modelDetentIdx
    }

    private func angle(for idx: Int) -> Double {
        switch idx {
        case 0: return -48
        case 1: return 0
        default: return 48
        }
    }

    private func detentIndex(forAngle deg: Double) -> Int {
        if deg < -24 { return 0 }
        if deg > 24 { return 2 }
        return 1
    }

    private func rubberBandAngle(_ raw: Double, limit: Double = 48.0) -> Double {
        if raw > limit { return limit + (raw - limit) * 0.16 }
        if raw < -limit { return -limit + (raw + limit) * 0.16 }
        return raw
    }

    private func arcPt(_ deg: Double, _ extraR: CGFloat = 0) -> CGPoint {
        let rad: Double = (deg - 90.0) * .pi / 180.0
        let r = g.arcRadius + extraR
        return CGPoint(
            x: g.s(g.knobCenter.x + CGFloat(Foundation.cos(rad)) * r),
            y: g.s(g.knobCenter.y + CGFloat(Foundation.sin(rad)) * r)
        )
    }

    var body: some View {
        let idx = activeDetentIdx
        let isSnow = (idx == 1)
        let isRain = (idx == 2)
        let knobPtSize = g.s(g.knobSize)
        let displayAngle = dragAngle ?? angle(for: visualDetentIdx ?? modelDetentIdx)

        ZStack {
            if !isSnow {
                ZStack {
                    Circle()
                        .fill(isDark ? Color(red: 0.25, green: 0.25, blue: 0.25) : Color(red: 0.91, green: 0.90, blue: 0.875))
                        .frame(width: 6.2, height: 6.2)
                    Circle()
                        .fill(isDark ? Color(red: 0.36, green: 0.35, blue: 0.34) : Color(red: 0.54, green: 0.51, blue: 0.46))
                        .frame(width: 2.7, height: 2.7)
                }
                .position(arcPt(0))
            }

            if isSnow {
                ZStack {
                    Circle().fill(Color(red: 0.58, green: 0.84, blue: 0.98).opacity(0.65)).frame(width: 8, height: 8).blur(radius: 2.0)
                    Circle().fill(Color(red: 0.96, green: 0.99, blue: 1.0)).frame(width: 3.4, height: 3.4)
                }
                .position(arcPt(0))
            } else if isRain {
                ZStack {
                    Circle().fill(Color(red: 0.48, green: 0.84, blue: 0.72).opacity(0.62)).frame(width: 6.4, height: 6.4).blur(radius: 1.4)
                    Circle().fill(Color(red: 0.95, green: 1.0, blue: 0.98)).frame(width: 3.4, height: 3.4)
                }
                .position(x: g.s(971), y: g.s(335))
            }

            // Generous direct-click zones over OFF / SNOW / RAIN arc labels
            Color.clear.frame(width: 36, height: 26).contentShape(Rectangle())
                .onTapGesture { spinAndCommit(to: 0) }
                .position(arcPt(-48, 20))
                .help("关闭组件 (OFF)")

            Color.clear.frame(width: 40, height: 24).contentShape(Rectangle())
                .onTapGesture { spinAndCommit(to: 1) }
                .position(arcPt(0, 22))
                .help("冬日微雪 (SNOW)")

            Color.clear.frame(width: 36, height: 26).contentShape(Rectangle())
                .onTapGesture { spinAndCommit(to: 2) }
                .position(arcPt(48, 20))
                .help("静谧雨景 (RAIN)")

            // Ceramic knob + pure GPU-rotated sheen & pointer groove
            ZStack {
                if let knobImg = V5SpriteLibrary.shared.knob(isDark: isDark) {
                    Image(nsImage: knobImg)
                        .resizable()
                        .interpolation(.high)
                        .frame(width: knobPtSize, height: knobPtSize)
                } else {
                    Circle()
                        .fill(LinearGradient(colors: [palette.knobTop, palette.knobBottom], startPoint: .top, endPoint: .bottom))
                        .frame(width: g.s(134), height: g.s(134))
                }

                ZStack {
                    Circle()
                        .fill(
                            AngularGradient(
                                colors: [
                                    Color.white.opacity(isDark ? 0.03 : 0.055),
                                    Color.clear,
                                    Color.black.opacity(isDark ? 0.045 : 0.025),
                                    Color.clear,
                                    Color.white.opacity(isDark ? 0.03 : 0.055)
                                ],
                                center: .center,
                                angle: .degrees(-35)
                            )
                        )
                        .frame(width: g.s(154), height: g.s(154))

                    V5KnobPointerGroove(scale: g.scale, isDark: isDark)
                        .frame(width: knobPtSize, height: knobPtSize)
                }
                .rotationEffect(.degrees(displayAngle))
                .animation(
                    dragAngle != nil ? nil : .spring(response: 0.20, dampingFraction: 0.82),
                    value: displayAngle
                )
                .allowsHitTesting(false)
            }
            .frame(width: knobPtSize, height: knobPtSize)
            .scaleEffect(detentPressed ? 0.974 : 1.0)
            .animation(.spring(response: 0.13, dampingFraction: 0.68), value: detentPressed)
            .contentShape(Circle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { val in
                        if dragStartAngle == nil {
                            let cur = visualDetentIdx ?? modelDetentIdx
                            dragStartAngle = angle(for: cur)
                            dragDetentIdx = cur
                        }
                        let dx = Double(val.translation.width)
                        if dragAngle != nil || abs(dx) >= 5.0 {
                            let base = dragStartAngle ?? angle(for: modelDetentIdx)
                            let clamped = rubberBandAngle(base + dx * 1.45, limit: 48.0)
                            dragAngle = clamped
                            let nextIdx = detentIndex(forAngle: clamped)
                            if nextIdx != dragDetentIdx {
                                dragDetentIdx = nextIdx
                                TactileSoundEngine.shared.play(.segmentClick)
                            }
                        }
                    }
                    .onEnded { val in
                        let wasDragging = (dragAngle != nil)
                        let finalAngle = dragAngle ?? angle(for: visualDetentIdx ?? modelDetentIdx)
                        dragAngle = nil
                        dragStartAngle = nil
                        dragDetentIdx = nil

                        if wasDragging {
                            spinAndCommit(to: detentIndex(forAngle: finalAngle))
                        } else {
                            // Full 3-way cyclic left/right turn:
                            // Tap left half  (逆时针): RAIN -> SNOW -> OFF -> RAIN
                            // Tap right half (顺时针): OFF -> SNOW -> RAIN -> OFF
                            let tappedLeft = val.location.x < knobPtSize * 0.5
                            let cur = visualDetentIdx ?? modelDetentIdx
                            let targetIdx = tappedLeft ? (cur + 2) % 3 : (cur + 1) % 3
                            spinAndCommit(to: targetIdx)
                        }
                    }
            )
            .position(x: g.s(g.knobCenter.x), y: g.s(g.knobCenter.y))
            .help("点左半逆时针切、右半顺时针切，或左右拖动自由旋转（OFF / SNOW / RAIN）")
        }
        .onChange(of: modelDetentIdx) { newVal in
            if visualDetentIdx == newVal {
                visualDetentIdx = nil
            }
        }
    }

    private func spinAndCommit(to targetIdx: Int) {
        let cur = visualDetentIdx ?? modelDetentIdx
        let changed = (targetIdx != cur) || (targetIdx != modelDetentIdx)
        visualDetentIdx = targetIdx
        commitToken += 1
        let token = commitToken

        TactileSoundEngine.shared.play(changed ? (targetIdx == 0 ? .toggleOff : .toggleOn) : .softTap)
        if changed {
            detentPressed = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.075) {
                detentPressed = false
            }
        }

        // Wait 165ms so the isolated 120Hz GPU knob rotation completes silkily before heavy full-screen weather rebuild runs!
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.165) {
            guard commitToken == token else { return }
            onCommit(targetIdx)
            visualDetentIdx = nil
        }
    }
}

private struct V5KnobPointerGroove: View {
    let scale: CGFloat
    let isDark: Bool

    var body: some View {
        // Exact measured V5 pointer groove: 9.2px x 42px centered 53px above knob center.
        // Rendered once as a static GPU layer and rotated via parent .rotationEffect() for silky 120Hz motion!
        let w = 9.2 * scale
        let h = 42.0 * scale
        let radialOffset = 53.0 * scale

        let grooveFill = isDark
            ? Color(red: 0.20, green: 0.20, blue: 0.21)
            : Color(red: 0.56, green: 0.54, blue: 0.51)
        let innerDark = isDark
            ? Color.black.opacity(0.82)
            : Color(red: 0.22, green: 0.19, blue: 0.16).opacity(0.58)
        let rimLight = isDark
            ? Color.white.opacity(0.16)
            : Color.white.opacity(0.72)

        ZStack {
            Capsule(style: .continuous)
                .fill(rimLight)
                .frame(width: w, height: h)
                .offset(x: 0.45, y: -radialOffset + 0.50)

            Capsule(style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [innerDark, grooveFill],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: w, height: h)
                .offset(y: -radialOffset)
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Single 2.5x Retina V5 Hybrid Channel (Real V5 Icon + Flush Pinhole LED + Slim Milky Pipe + Real V5 Cap)

private struct V5HybridChannel: View {
    let track: SoundTrackInfo
    let centerX: CGFloat
    let g: V5MasterGeometry
    let isDark: Bool
    let palette: V5Palette
    @ObservedObject var mixer: AudioMixer
    let onHUD: (String) -> Void

    @State private var lastTickStep = -1
    @State private var isIconHovered = false

    private var isPlaying: Bool {
        mixer.activeTrackIDs.contains(track.id)
    }

    private var volume: Double {
        mixer.volume(for: track.id)
    }

    private var capCenterY: CGFloat {
        let level = isPlaying ? max(0.06, min(1.0, volume)) : 0.0
        let py = g.capBottomY - CGFloat(level) * (g.capBottomY - g.capTopY)
        return g.s(py)
    }

    var body: some View {
        let light = ElementLight.forTrackID(track.id, isDark: isDark)
        let slotBottomY = g.s(g.slotBottomY)
        let litHeight = isPlaying ? max(4, slotBottomY - capCenterY) : 0

        ZStack {
            // 1. Real 2.5x Retina V5 Debossed Winter Icon (or matched delicate Rain debossed icon)
            Button {
                let willPlay = !isPlaying
                TactileSoundEngine.shared.play(willPlay ? .keyPress : .toggleOff)
                mixer.toggleTrack(track.id)
                let pct = Int(round(mixer.volume(for: track.id) * 100))
                onHUD(willPlay ? "\(track.title) · \(pct)%" : "\(track.title) · 已关")
            } label: {
                channelIconView
                    .frame(width: g.s(g.iconSize.width), height: g.s(g.iconSize.height))
                    .opacity(isIconHovered ? 1.0 : 0.96)
                    .scaleEffect(isIconHovered ? 1.04 : 1.0)
                    .animation(.easeOut(duration: 0.12), value: isIconHovered)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { isIconHovered = $0 }
            .position(x: centerX, y: g.s(g.iconCy))
            .help("\(track.title)（\(track.subtitle)）")

            // 2. TRUE CONCAVE SUNKEN 5.2pt Pinhole LED (NO external bulging halo! Shaded top-left socket wall + recessed glowing center!)
            ZStack {
                // Dark mode only gets a tiny tight specular glow; Light mode stays strictly inside its sunken pinhole (ZERO convex bulge!)
                if isPlaying && isDark {
                    Circle()
                        .fill(light.glow.opacity(0.45))
                        .frame(width: 9.0, height: 9.0)
                        .blur(radius: 2.0)
                }

                // Sunken circular pinhole socket (darker shaded top-left inner wall, glowing milky-pastel floor strictly INSIDE!)
                Circle()
                    .fill(
                        isPlaying
                            ? RadialGradient(
                                stops: [
                                    .init(color: light.ledCenter, location: 0.0),
                                    .init(color: light.ledCenter, location: 0.42),
                                    .init(color: light.ledRing.opacity(isDark ? 0.95 : 0.82), location: 0.78),
                                    .init(color: isDark ? light.ledRing.opacity(0.65) : Color(red: 0.52, green: 0.49, blue: 0.45).opacity(0.55), location: 1.0)
                                ],
                                center: UnitPoint(x: 0.54, y: 0.54),
                                startRadius: 0.2,
                                endRadius: 2.8
                              )
                            : RadialGradient(
                                colors: isDark
                                    ? [Color(red: 0.04, green: 0.04, blue: 0.04), Color(red: 0.14, green: 0.13, blue: 0.12)]
                                    : [Color(red: 0.22, green: 0.21, blue: 0.19), Color(red: 0.36, green: 0.35, blue: 0.33)],
                                center: UnitPoint(x: 0.35, y: 0.35),
                                startRadius: 0.3,
                                endRadius: 3.1
                              )
                    )
                    .frame(width: 5.2, height: 5.2)
                    // Recessed concave socket wall shadow (darker top-left interior rim, subtle bottom-right ceramic edge)
                    .overlay(
                        Circle()
                            .stroke(
                                LinearGradient(
                                    colors: [
                                        Color.black.opacity(isPlaying ? (isDark ? 0.32 : 0.34) : (isDark ? 0.85 : 0.50)),
                                        Color.clear,
                                        Color.white.opacity(isDark ? 0.12 : 0.68)
                                    ],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                lineWidth: 0.75
                            )
                    )
            }
            .allowsHitTesting(false)
            .position(x: centerX, y: g.s(g.dotY))

            // 3. REAL 2x Ray-Traced V5 Lit-Slot Unified Seamless Sprite (100% genuine V5 ceramic GI glow — ZERO subpixel horizontal seam!)
            if isPlaying && litHeight > 1,
               let slices = V5SpriteLibrary.shared.litSlotSlices(forTrackID: track.id, isDark: isDark) {
                // Anchor bottom strictly at y = 1105 (matching exact original V5 oval bottom); top starts right beneath the fader cap skirt
                let spriteW = g.s(72)
                let spriteBottomY = g.s(1105)
                let skirtRevealY = capCenterY + g.s(30) // tucked 14px cleanly behind the lower cap skirt (zero seam!)
                let visibleH = max(2, spriteBottomY - skirtRevealY)
                let visibleSrcPx = Int(round(visibleH / g.scale))

                Group {
                    if visibleSrcPx >= 88,
                       let unified = V5SpriteLibrary.shared.stitchedLitSlot(forTrackID: track.id, isDark: isDark, srcPixelHeight: visibleSrcPx) {
                        Image(nsImage: unified)
                            .resizable()
                            .interpolation(.high)
                            .frame(width: spriteW, height: visibleH)
                    } else {
                        // Low-volume reveal: anchor the real bottom bowl at spriteBottomY and smoothly slide out from under the cap skirt
                        Image(nsImage: slices.full)
                            .resizable()
                            .interpolation(.high)
                            .frame(width: spriteW, height: g.s(148))
                            .frame(width: spriteW, height: visibleH, alignment: .bottom)
                            .clipped()
                    }
                }
                .allowsHitTesting(false)
                .position(x: centerX, y: spriteBottomY - visibleH * 0.5)
            }

            // 4. Full-Skirt 2x Sculpted V5 Fader Cap + Studio Key-Light Cast Shadow
            //    Note: When lit, the real V5 lit-slot sprite ALREADY contains the exact ray-traced under-cap shadow pocket inside the slot,
            //    so the directional cap shadow only gently grounds the outer ceramic sides & bottom-right chamfer!
            ZStack {
                RoundedRectangle(cornerRadius: 6.2, style: .continuous)
                    .fill(Color(red: 0.14, green: 0.13, blue: 0.11).opacity(isDark ? 0.65 : (isPlaying ? 0.22 : 0.30)))
                    .frame(width: g.s(g.capSize.width) - 2, height: g.s(g.capSize.height) - 2)
                    .blur(radius: 4.4)
                    .offset(x: 3.2, y: 5.0)

                RoundedRectangle(cornerRadius: 6.0, style: .continuous)
                    .fill(Color(red: 0.10, green: 0.09, blue: 0.08).opacity(isDark ? 0.72 : (isPlaying ? 0.24 : 0.36)))
                    .frame(width: g.s(g.capSize.width) - 2, height: g.s(g.capSize.height) - 3)
                    .blur(radius: 1.6)
                    .offset(x: 1.4, y: 2.4)

                if let capImg = V5SpriteLibrary.shared.faderCap(isDark: isDark) {
                    Image(nsImage: capImg)
                        .resizable()
                        .interpolation(.high)
                        .frame(width: g.s(g.capSize.width), height: g.s(g.capSize.height))
                } else {
                    RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                        .fill(LinearGradient(colors: [palette.knobTop, palette.knobBottom], startPoint: .top, endPoint: .bottom))
                        .frame(width: g.s(130), height: g.s(94))
                }
            }
            .allowsHitTesting(false)
            .position(x: centerX, y: capCenterY)

            // 5. Full Vertical Drag Track Hit Area
            let trackMidY = g.s((g.slotTopY + g.slotBottomY) * 0.5)
            let trackH = g.s(g.slotBottomY - g.slotTopY + 34)
            Color.clear
                .frame(width: 44, height: trackH)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { drag in
                            let ryTop = g.slotTopY - 17
                            let ry = ryTop + (drag.location.y / g.scale)
                            let raw = Double((g.capBottomY - ry) / (g.capBottomY - g.capTopY))
                            let clamped = max(0.0, min(1.0, raw))

                            if clamped < 0.045 {
                                if isPlaying {
                                    mixer.stopTrack(track.id)
                                    TactileSoundEngine.shared.play(.toggleOff)
                                    onHUD("\(track.title) · 已关")
                                    lastTickStep = 0
                                }
                            } else {
                                if !isPlaying {
                                    mixer.setVolume(clamped, for: track.id)
                                    mixer.startTrack(track.id)
                                    TactileSoundEngine.shared.play(.toggleOn)
                                    lastTickStep = Int(round(clamped * 20))
                                } else {
                                    mixer.setVolume(clamped, for: track.id)
                                    let step = Int(round(clamped * 20))
                                    if step != lastTickStep {
                                        lastTickStep = step
                                        TactileSoundEngine.shared.play(.sliderTick)
                                    }
                                }
                                onHUD("\(track.title) · \(Int(round(clamped * 100)))%")
                            }
                        }
                        .onEnded { _ in
                            lastTickStep = -1
                        }
                )
                .position(x: centerX, y: trackMidY)
                .help("上下拖动调节「\(track.title)」音量，拉到底自动静音")
        }
    }

    @ViewBuilder
    private var channelIconView: some View {
        if let v5Icon = V5SpriteLibrary.shared.winterIcon(trackID: track.id, isDark: isDark) {
            Image(nsImage: v5Icon)
                .resizable()
                .interpolation(.high)
                .frame(width: g.s(g.iconSize.width), height: g.s(g.iconSize.height))
        } else {
            // Bespoke Industrial-Engraved Rain Icons (calibrated 1:1 to real V5 Snow icons in stone-taupe tone, concave carving & weight!)
            // 1. 三落水滴 (细雨) · 2. 四格窗棂 (窗雨 - preserved!) · 3. 露叶脉络 (叶雨) · 4. 骤雨轻云 (大雨) · 5. 几何雷电 (雷声)
            V5RainEngravedIcon(trackID: track.id, isDark: isDark)
                .frame(width: 22, height: 22)
        }
    }
}

// MARK: - Bespoke Minimalist Industrial-Engraved Rain Icons (Braun / V5 Porcelain Deboss Language)

private struct V5RainEngravedIcon: View {
    let trackID: String
    let isDark: Bool

    var body: some View {
        let baseFill = isDark
            ? Color(red: 0.56, green: 0.55, blue: 0.54)
            : Color(red: 0.635, green: 0.598, blue: 0.560)
        let topLipShadow = isDark
            ? Color.black.opacity(0.70)
            : Color(red: 0.30, green: 0.26, blue: 0.22).opacity(0.46)
        let bottomRimCatch = isDark
            ? Color.white.opacity(0.10)
            : Color.white.opacity(0.50)

        let carvedStyle = baseFill.shadow(
            .inner(color: topLipShadow, radius: 0.65, x: 0.32, y: 0.60)
        )

        ZStack {
            iconView(for: trackID, style: bottomRimCatch)
                .offset(x: 0.25, y: 0.50)
                .blur(radius: 0.22)

            iconView(for: trackID, style: carvedStyle)
        }
    }

    @ViewBuilder
    private func iconView<S: ShapeStyle>(for id: String, style: S) -> some View {
        switch id {
        case "lightRain":
            RainDropletsShape().fill(style)
        case "windowRain":
            RainWindowShape().fill(style)
        case "leavesRain":
            // Leaf A: sleek single rain leaf with true even-odd carved curved midrib vein!
            RainLeafShape().fill(style, style: FillStyle(eoFill: true))
        case "heavyRain":
            HeavyRainShape().fill(style)
        case "thunder":
            // Design 2: Sculpted solid storm cloud with carved inner negative-space lightning bolt (even-odd)
            ThunderBoltShape().fill(style, style: FillStyle(eoFill: true))
        default:
            RainDropletsShape().fill(style)
        }
    }
}

/// Three graceful falling teardrops arranged in a poetic diagonal rhythm
private struct RainDropletsShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let w = rect.width, h = rect.height
        func addDrop(cx: CGFloat, topY: CGFloat, rx: CGFloat, ry: CGFloat) {
            let botY = topY + ry * 2.0
            p.move(to: CGPoint(x: cx, y: topY))
            p.addCurve(
                to: CGPoint(x: cx + rx, y: botY - rx),
                control1: CGPoint(x: cx + rx * 0.22, y: topY + ry * 0.65),
                control2: CGPoint(x: cx + rx, y: botY - rx * 1.65)
            )
            p.addArc(
                center: CGPoint(x: cx, y: botY - rx),
                radius: rx,
                startAngle: .degrees(0),
                endAngle: .degrees(180),
                clockwise: false
            )
            p.addCurve(
                to: CGPoint(x: cx, y: topY),
                control1: CGPoint(x: cx - rx, y: botY - rx * 1.65),
                control2: CGPoint(x: cx - rx * 0.22, y: topY + ry * 0.65)
            )
            p.closeSubpath()
        }
        // Main foreground raindrop (lower-left)
        addDrop(cx: w * 0.36, topY: h * 0.26, rx: w * 0.165, ry: h * 0.28)
        // Upper-right light raindrop
        addDrop(cx: w * 0.72, topY: h * 0.12, rx: w * 0.115, ry: h * 0.20)
        // Lower-right trailing mist drop
        addDrop(cx: w * 0.70, topY: h * 0.56, rx: w * 0.105, ry: h * 0.175)
        return p
    }
}

/// Refined architectural 4-pane window with crisp sill line (preserves the user's favorite window motif)
private struct RainWindowShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let w = rect.width, h = rect.height
        let lw = w * 0.088
        let frame = CGRect(x: w * 0.18, y: h * 0.13, width: w * 0.64, height: h * 0.66)

        // Outer rounded window frame stroke
        let outer = Path(roundedRect: frame, cornerRadius: w * 0.09)
        p.addPath(outer.strokedPath(StrokeStyle(lineWidth: lw, lineCap: .round, lineJoin: .round)))

        // Inner cross mullions
        var cross = Path()
        cross.move(to: CGPoint(x: frame.midX, y: frame.minY))
        cross.addLine(to: CGPoint(x: frame.midX, y: frame.maxY))
        cross.move(to: CGPoint(x: frame.minX, y: frame.midY))
        cross.addLine(to: CGPoint(x: frame.maxX, y: frame.midY))
        p.addPath(cross.strokedPath(StrokeStyle(lineWidth: lw * 0.82, lineCap: .butt)))

        // Architectural window sill
        var sill = Path()
        sill.move(to: CGPoint(x: w * 0.12, y: h * 0.855))
        sill.addLine(to: CGPoint(x: w * 0.88, y: h * 0.855))
        p.addPath(sill.strokedPath(StrokeStyle(lineWidth: lw * 1.05, lineCap: .round)))
        return p
    }
}

/// Leaf A: Sleek botanical rain-leaf silhouette with true even-odd carved curved central vein + slender stem
private struct RainLeafShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let w = rect.width, h = rect.height

        // Outer graceful leaf blade
        p.move(to: CGPoint(x: w * 0.84, y: h * 0.14))
        p.addCurve(
            to: CGPoint(x: w * 0.22, y: h * 0.72),
            control1: CGPoint(x: w * 0.42, y: h * 0.12),
            control2: CGPoint(x: w * 0.18, y: h * 0.40)
        )
        p.addCurve(
            to: CGPoint(x: w * 0.84, y: h * 0.14),
            control1: CGPoint(x: w * 0.56, y: h * 0.80),
            control2: CGPoint(x: w * 0.86, y: h * 0.52)
        )
        p.closeSubpath()

        // Carved slender curved central vein cutout (even-odd)
        var vein = Path()
        vein.move(to: CGPoint(x: w * 0.30, y: h * 0.65))
        vein.addQuadCurve(to: CGPoint(x: w * 0.68, y: h * 0.29), control: CGPoint(x: w * 0.47, y: h * 0.46))
        p.addPath(vein.strokedPath(StrokeStyle(lineWidth: w * 0.068, lineCap: .round)))

        // Delicate curved stem extending bottom-left
        var stem = Path()
        stem.move(to: CGPoint(x: w * 0.24, y: h * 0.70))
        stem.addQuadCurve(to: CGPoint(x: w * 0.13, y: h * 0.86), control: CGPoint(x: w * 0.17, y: h * 0.78))
        p.addPath(stem.strokedPath(StrokeStyle(lineWidth: w * 0.072, lineCap: .round)))
        return p
    }
}

/// Crisp minimalist cloud outline canopy + 4 slanted heavy-rain streaks (lightweight geometric engraving, never a heavy dark blob!)
private struct HeavyRainShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let w = rect.width, h = rect.height
        let lw = w * 0.088

        // Clean sculpted cloud canopy outline
        var cloud = Path()
        cloud.move(to: CGPoint(x: w * 0.25, y: h * 0.56))
        cloud.addLine(to: CGPoint(x: w * 0.76, y: h * 0.56))
        cloud.addCurve(
            to: CGPoint(x: w * 0.74, y: h * 0.31),
            control1: CGPoint(x: w * 0.90, y: h * 0.56),
            control2: CGPoint(x: w * 0.90, y: h * 0.33)
        )
        cloud.addCurve(
            to: CGPoint(x: w * 0.34, y: h * 0.28),
            control1: CGPoint(x: w * 0.70, y: h * 0.13),
            control2: CGPoint(x: w * 0.40, y: h * 0.12)
        )
        cloud.addCurve(
            to: CGPoint(x: w * 0.25, y: h * 0.56),
            control1: CGPoint(x: w * 0.14, y: h * 0.28),
            control2: CGPoint(x: w * 0.11, y: h * 0.56)
        )
        cloud.closeSubpath()
        p.addPath(cloud.strokedPath(StrokeStyle(lineWidth: lw, lineCap: .round, lineJoin: .round)))

        // Four rhythmic slanted downpour rain streaks
        var streaks = Path()
        let xs: [CGFloat] = [0.27, 0.44, 0.61, 0.77]
        for (i, x) in xs.enumerated() {
            let yTop: CGFloat = (i % 2 == 0) ? 0.67 : 0.65
            let yBot: CGFloat = (i % 2 == 0) ? 0.87 : 0.83
            streaks.move(to: CGPoint(x: w * x, y: h * yTop))
            streaks.addLine(to: CGPoint(x: w * (x - 0.085), y: h * yBot))
        }
        p.addPath(streaks.strokedPath(StrokeStyle(lineWidth: lw * 0.90, lineCap: .round)))
        return p
    }
}

/// Design 2: Sculpted solid storm cloud with crisp carved negative-space lightning bolt cutout (matches Leaf A & Snow Flame!)
private struct ThunderBoltShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let w = rect.width, h = rect.height
        // Sleek sculpted solid storm cloud body
        p.move(to: CGPoint(x: w * 0.24, y: h * 0.72))
        p.addLine(to: CGPoint(x: w * 0.76, y: h * 0.72))
        p.addCurve(
            to: CGPoint(x: w * 0.75, y: h * 0.39),
            control1: CGPoint(x: w * 0.92, y: h * 0.72),
            control2: CGPoint(x: w * 0.92, y: h * 0.41)
        )
        p.addCurve(
            to: CGPoint(x: w * 0.33, y: h * 0.36),
            control1: CGPoint(x: w * 0.71, y: h * 0.16),
            control2: CGPoint(x: w * 0.39, y: h * 0.15)
        )
        p.addCurve(
            to: CGPoint(x: w * 0.24, y: h * 0.72),
            control1: CGPoint(x: w * 0.12, y: h * 0.36),
            control2: CGPoint(x: w * 0.08, y: h * 0.72)
        )
        p.closeSubpath()

        // Crisp negative-space lightning bolt carved cleanly through the cloud center-bottom (even-odd!)
        p.move(to: CGPoint(x: w * 0.55, y: h * 0.30))
        p.addLine(to: CGPoint(x: w * 0.38, y: h * 0.55))
        p.addLine(to: CGPoint(x: w * 0.51, y: h * 0.55))
        p.addLine(to: CGPoint(x: w * 0.44, y: h * 0.78))
        p.addLine(to: CGPoint(x: w * 0.64, y: h * 0.50))
        p.addLine(to: CGPoint(x: w * 0.51, y: h * 0.50))
        p.closeSubpath()
        return p
    }
}

// MARK: - Crisp Retina Atmospheric Weather Window (True-Randomness Pure GPU CALayer Snow & Tapered Rain — Low CPU/Memory)

private final class V5GPUWeatherCanvasNSView: NSView {
    private static func makeRadialSprite(size px: Int, r: CGFloat, g: CGFloat, b: CGFloat, midAlpha: CGFloat) -> CGImage? {
        guard let cs = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0, space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        let c = CGPoint(x: CGFloat(px) * 0.5, y: CGFloat(px) * 0.5)
        let colors = [
            CGColor(red: r, green: g, blue: b, alpha: 1.0),
            CGColor(red: r, green: g, blue: b, alpha: midAlpha),
            CGColor(red: r, green: g, blue: b, alpha: 0.0)
        ] as CFArray
        if let grad = CGGradient(colorsSpace: cs, colors: colors, locations: [0.0, 0.48, 1.0]) {
            ctx.drawRadialGradient(grad, startCenter: c, startRadius: 0, endCenter: c, endRadius: CGFloat(px) * 0.5, options: [])
        }
        return ctx.makeImage()
    }

    private static func makeCrispDotSprite(size px: Int, r: CGFloat, g: CGFloat, b: CGFloat) -> CGImage? {
        guard let cs = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0, space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.setAllowsAntialiasing(true)
        ctx.setFillColor(CGColor(red: r, green: g, blue: b, alpha: 1.0))
        ctx.fillEllipse(in: CGRect(x: 1, y: 1, width: px - 2, height: px - 2))
        return ctx.makeImage()
    }

    /// Delicate tapered rain streak (bright droplet tip at bottom-left, softly fading tail at top-right).
    private static func makeTaperedRainSprite(r: CGFloat, g: CGFloat, b: CGFloat, lineWidth: CGFloat) -> CGImage? {
        let w = 12, h = 28
        guard let cs = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.setAllowsAntialiasing(true)
        ctx.setLineCap(.round)
        ctx.setLineWidth(lineWidth)
        // Standard unflipped CG coords: top-right (9.2, 26) -> bottom-left (2.8, 2)
        let start = CGPoint(x: 9.2, y: 26.0)
        let end = CGPoint(x: 2.8, y: 2.0)
        ctx.move(to: start)
        ctx.addLine(to: end)
        ctx.replacePathWithStrokedPath()
        ctx.clip()
        let colors = [
            CGColor(red: r, green: g, blue: b, alpha: 0.04),
            CGColor(red: r, green: g, blue: b, alpha: 0.58),
            CGColor(red: r, green: g, blue: b, alpha: 1.00)
        ] as CFArray
        if let grad = CGGradient(colorsSpace: cs, colors: colors, locations: [0.0, 0.55, 1.0]) {
            ctx.drawLinearGradient(grad, start: start, end: end, options: [])
        }
        return ctx.makeImage()
    }

    private static let bokehLight   = makeRadialSprite(size: 40, r: 1.0, g: 1.0, b: 1.0, midAlpha: 0.28)
    private static let bokehDark    = makeRadialSprite(size: 40, r: 1.0, g: 0.98, b: 0.94, midAlpha: 0.28)
    private static let dotLight     = makeCrispDotSprite(size: 12, r: 1.0, g: 1.0, b: 1.0)
    private static let dotDark      = makeCrispDotSprite(size: 12, r: 1.0, g: 0.98, b: 0.94)
    private static let rainFarLight = makeTaperedRainSprite(r: 1.0, g: 1.0, b: 1.0, lineWidth: 1.15)
    private static let rainMidLight = makeTaperedRainSprite(r: 1.0, g: 1.0, b: 1.0, lineWidth: 1.65)
    private static let rainFarDark  = makeTaperedRainSprite(r: 0.86, g: 0.95, b: 0.98, lineWidth: 1.15)
    private static let rainMidDark  = makeTaperedRainSprite(r: 0.86, g: 0.95, b: 0.98, lineWidth: 1.65)

    private let contentLayer = CALayer()
    private var currentWeather: WeatherMode = .snow
    private var currentDark: Bool = false
    private var currentRunning: Bool = false
    private var hasConfigured: Bool = false
    private var builtSize: CGSize = .zero
    private var generation: Int = 0

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        let root = CALayer()
        root.masksToBounds = true
        self.layer = root
        self.wantsLayer = true

        contentLayer.masksToBounds = true
        root.addSublayer(contentLayer)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        generation += 1
    }

    override func layout() {
        super.layout()
        guard bounds.width > 1, bounds.height > 1 else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        contentLayer.frame = bounds
        if abs(bounds.width - builtSize.width) > 0.5 || abs(bounds.height - builtSize.height) > 0.5 {
            builtSize = bounds.size
            if currentRunning {
                startFreshScene()
            }
        }
        CATransaction.commit()
    }

    func update(weather: WeatherMode, isDark: Bool, running: Bool) {
        let modeChanged = !hasConfigured || weather != currentWeather || isDark != currentDark
        let runChanged = !hasConfigured || running != currentRunning
        guard modeChanged || runChanged else { return }

        hasConfigured = true
        currentWeather = weather
        currentDark = isDark
        currentRunning = running

        if !running {
            stopScene()
            return
        }

        guard bounds.width > 1, bounds.height > 1 else { return }
        builtSize = bounds.size
        startFreshScene()
    }

    private func stopScene() {
        generation += 1
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        contentLayer.sublayers?.forEach {
            $0.removeAllAnimations()
            $0.removeFromSuperlayer()
        }
        CATransaction.commit()
    }

    private func startFreshScene() {
        stopScene()
        let gen = generation

        if currentWeather == .snow {
            // 12 dreamy bokeh + 30 soft mid flakes + 46 crisp foreground specks (true random respawn every cycle!)
            for _ in 0..<12 {
                let layer = CALayer()
                layer.contentsScale = 2.0
                contentLayer.addSublayer(layer)
                launchSnowCycle(layer: layer, depth: 0, initialScatter: true, gen: gen)
            }
            for _ in 0..<30 {
                let layer = CALayer()
                layer.contentsScale = 2.0
                contentLayer.addSublayer(layer)
                launchSnowCycle(layer: layer, depth: 1, initialScatter: true, gen: gen)
            }
            for _ in 0..<46 {
                let layer = CALayer()
                layer.contentsScale = 2.0
                contentLayer.addSublayer(layer)
                launchSnowCycle(layer: layer, depth: 2, initialScatter: true, gen: gen)
            }
        } else {
            // 18 delicate far streaks + 18 crisp mid streaks (fresh random X, length, speed & pause every cycle!)
            for i in 0..<36 {
                let layer = CALayer()
                layer.contentsScale = 2.0
                contentLayer.addSublayer(layer)
                launchRainCycle(layer: layer, isMid: i % 2 == 0, initialScatter: true, gen: gen)
            }
        }
    }

    private func launchSnowCycle(layer: CALayer, depth: Int, initialScatter: Bool, gen: Int) {
        guard gen == generation, currentRunning, bounds.width > 1, bounds.height > 1 else { return }
        let w = bounds.width
        let h = bounds.height

        let radius: CGFloat
        let alpha: Float
        let speedFrac: Double
        let breeze: CGFloat
        let swayAmp: CGFloat

        if depth == 0 {
            radius = CGFloat.random(in: 4.5...9.5)
            alpha = Float.random(in: 0.10...0.22)
            speedFrac = Double.random(in: 0.045...0.092)
            breeze = CGFloat.random(in: 4.0...10.0)
            swayAmp = CGFloat.random(in: 3.0...5.5)
        } else if depth == 1 {
            radius = CGFloat.random(in: 0.85...1.75)
            alpha = Float.random(in: 0.30...0.68)
            speedFrac = Double.random(in: 0.088...0.185)
            breeze = CGFloat.random(in: 5.0...12.0)
            swayAmp = CGFloat.random(in: 4.0...7.0)
        } else {
            radius = CGFloat.random(in: 0.44...1.02)
            alpha = Float.random(in: 0.50...0.96)
            speedFrac = Double.random(in: 0.135...0.300)
            breeze = CGFloat.random(in: 8.0...16.0)
            swayAmp = CGFloat.random(in: 4.0...7.5)
        }

        let d = radius * 2.0
        let topY = h + radius + 4.0
        let botY = -(radius + 4.0)
        let startX = CGFloat.random(in: (-10.0)...(w + 4.0))
        let endX = startX + breeze

        // Scatter uniformly top-to-bottom on frame 0; subsequent cycles spawn fresh at top edge
        let p: CGFloat = initialScatter ? CGFloat.random(in: 0.02...0.98) : 0.0
        let curX = startX + (endX - startX) * p
        let curY = topY + (botY - topY) * p
        let fullDur = 1.0 / speedFrac
        let remDur = max(0.35, fullDur * Double(1.0 - p))

        let sway = CABasicAnimation(keyPath: "transform.translation.x")
        let dir: CGFloat = Bool.random() ? 1.0 : -1.0
        sway.fromValue = -swayAmp * dir
        sway.toValue = swayAmp * dir
        sway.duration = Double.random(in: 2.2...4.4)
        sway.autoreverses = true
        sway.repeatCount = .infinity
        sway.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        sway.isRemovedOnCompletion = false

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.removeAllAnimations()
        layer.bounds = CGRect(x: 0, y: 0, width: d, height: d)
        layer.contents = (depth == 2)
            ? (currentDark ? Self.dotDark : Self.dotLight)
            : (currentDark ? Self.bokehDark : Self.bokehLight)
        layer.opacity = alpha
        layer.position = CGPoint(x: curX, y: curY)
        layer.add(sway, forKey: "sway")
        if depth == 2 {
            let twinkle = CABasicAnimation(keyPath: "opacity")
            twinkle.fromValue = alpha * Float.random(in: 0.42...0.62)
            twinkle.toValue = alpha
            twinkle.duration = Double.random(in: 1.0...2.0)
            twinkle.autoreverses = true
            twinkle.repeatCount = .infinity
            twinkle.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            twinkle.isRemovedOnCompletion = false
            layer.add(twinkle, forKey: "twinkle")
        }
        CATransaction.commit()

        // Put finite fall animation in its own isolated CATransaction so completionBlock fires reliably!
        let move = CABasicAnimation(keyPath: "position")
        move.fromValue = NSValue(point: CGPoint(x: curX, y: curY))
        move.toValue = NSValue(point: CGPoint(x: endX, y: botY))
        move.duration = remDur
        move.timingFunction = CAMediaTimingFunction(name: .linear)
        move.fillMode = .forwards
        move.isRemovedOnCompletion = false

        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self, weak layer] in
            guard let self, let layer, gen == self.generation, self.currentRunning else { return }
            self.launchSnowCycle(layer: layer, depth: depth, initialScatter: false, gen: gen)
        }
        layer.add(move, forKey: "fall")
        CATransaction.commit()
    }

    private func launchRainCycle(layer: CALayer, isMid: Bool, initialScatter: Bool, gen: Int) {
        guard gen == generation, currentRunning, bounds.width > 1, bounds.height > 1 else { return }
        let w = bounds.width
        let h = bounds.height

        let streakH: CGFloat = isMid ? CGFloat.random(in: 9.0...13.5) : CGFloat.random(in: 6.5...9.5)
        let streakW: CGFloat = streakH * (12.0 / 28.0)
        let alpha: Float = isMid
            ? Float.random(in: 0.42...0.72)
            : Float.random(in: 0.20...0.40)

        let topY = h + streakH * 0.6 + 4.0
        let botY = -(streakH * 0.6 + 4.0)
        let travelY = topY - botY
        let dx = -(travelY * (6.4 / 24.0)) // Matches exact slant angle of tapered rain sprite!
        let startX = CGFloat.random(in: 4.0...(w + abs(dx) + 6.0))
        let endX = startX + dx

        let p: CGFloat = initialScatter ? CGFloat.random(in: 0.02...0.98) : 0.0
        let curX = startX + (endX - startX) * p
        let curY = topY + (botY - topY) * p

        let speed: CGFloat = isMid ? CGFloat.random(in: 82.0...118.0) : CGFloat.random(in: 54.0...80.0)
        let dist = hypot(endX - curX, botY - curY)
        let remDur = max(0.18, Double(dist / speed))

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.removeAllAnimations()
        layer.bounds = CGRect(x: 0, y: 0, width: streakW, height: streakH)
        if currentDark {
            layer.contents = isMid ? Self.rainMidDark : Self.rainFarDark
        } else {
            layer.contents = isMid ? Self.rainMidLight : Self.rainFarLight
        }
        layer.opacity = alpha
        layer.position = CGPoint(x: curX, y: curY)
        CATransaction.commit()

        let move = CABasicAnimation(keyPath: "position")
        move.fromValue = NSValue(point: CGPoint(x: curX, y: curY))
        move.toValue = NSValue(point: CGPoint(x: endX, y: botY))
        move.duration = remDur
        move.timingFunction = CAMediaTimingFunction(name: .linear)
        move.fillMode = .forwards
        move.isRemovedOnCompletion = false

        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self, weak layer] in
            guard let self, let layer, gen == self.generation, self.currentRunning else { return }
            let pause = Double.random(in: 0.02...0.24)
            DispatchQueue.main.asyncAfter(deadline: .now() + pause) { [weak self, weak layer] in
                guard let self, let layer, gen == self.generation, self.currentRunning else { return }
                self.launchRainCycle(layer: layer, isMid: isMid, initialScatter: false, gen: gen)
            }
        }
        layer.add(move, forKey: "rainFall")
        CATransaction.commit()
    }
}

private struct V5GPUWeatherCanvasView: NSViewRepresentable {
    let weather: WeatherMode
    let isDark: Bool
    let running: Bool

    func makeNSView(context: Context) -> V5GPUWeatherCanvasNSView {
        let v = V5GPUWeatherCanvasNSView()
        v.update(weather: weather, isDark: isDark, running: running)
        return v
    }

    func updateNSView(_ nsView: V5GPUWeatherCanvasNSView, context: Context) {
        nsView.update(weather: weather, isDark: isDark, running: running)
    }
}

private struct V5RetinaWeatherWindow: View {
    let weather: WeatherMode
    let isActive: Bool
    let isDark: Bool
    let isPanelVisible: Bool

    var body: some View {
        ZStack {
            ZStack {
                if weather == .snow {
                    snowAtmosphericBackdrop
                } else {
                    rainAtmosphericBackdrop
                }

                V5GPUWeatherCanvasView(
                    weather: weather,
                    isDark: isDark,
                    running: isActive && isPanelVisible
                )
                .allowsHitTesting(false)

                Image(nsImage: V5SurfaceGrain.shared.image(isDark: isDark))
                    .resizable(resizingMode: .tile)
                    .opacity(isDark ? 0.04 : 0.03)
                    .blendMode(.overlay)
                    .allowsHitTesting(false)

                RadialGradient(
                    colors: [Color.clear, Color(red: 0.28, green: 0.36, blue: 0.44).opacity(isDark ? 0.38 : 0.24)],
                    center: UnitPoint(x: 0.52, y: 0.36),
                    startRadius: 34,
                    endRadius: 96
                )
                .allowsHitTesting(false)
            }
            .opacity(isActive ? 1.0 : 0.0)

            vintagePoweredOffScreen
                .opacity(isActive ? 0.0 : 1.0)

            LinearGradient(
                colors: [Color.white.opacity(isActive ? (isDark ? 0.07 : 0.16) : 0.05), Color.clear],
                startPoint: .top,
                endPoint: .center
            )
            .allowsHitTesting(false)
        }
        .animation(.easeInOut(duration: 0.34), value: isActive)
    }

    private var snowAtmosphericBackdrop: some View {
        ZStack {
            LinearGradient(
                colors: isDark
                    ? [
                        Color(red: 0.20, green: 0.26, blue: 0.32),
                        Color(red: 0.28, green: 0.33, blue: 0.38),
                        Color(red: 0.43, green: 0.39, blue: 0.34)
                      ]
                    : [
                        Color(red: 0.61, green: 0.70, blue: 0.78),
                        Color(red: 0.72, green: 0.79, blue: 0.85),
                        Color(red: 0.64, green: 0.72, blue: 0.79)
                      ],
                startPoint: .top,
                endPoint: .bottom
            )

            RadialGradient(
                colors: [
                    Color.white.opacity(isDark ? 0.20 : 0.78),
                    Color(red: 0.90, green: 0.94, blue: 0.98).opacity(isDark ? 0.08 : 0.42),
                    Color.clear
                ],
                center: UnitPoint(x: 0.54, y: 0.24),
                startRadius: 4,
                endRadius: 72
            )

            RadialGradient(
                colors: [Color.white.opacity(isDark ? 0.08 : 0.32), Color.clear],
                center: UnitPoint(x: 0.22, y: 0.68),
                startRadius: 2,
                endRadius: 48
            )
        }
    }

    private var rainAtmosphericBackdrop: some View {
        ZStack {
            LinearGradient(
                colors: isDark
                    ? [
                        Color(red: 0.16, green: 0.22, blue: 0.27),
                        Color(red: 0.23, green: 0.30, blue: 0.34),
                        Color(red: 0.31, green: 0.34, blue: 0.35)
                      ]
                    : [
                        Color(red: 0.58, green: 0.69, blue: 0.75),
                        Color(red: 0.71, green: 0.79, blue: 0.83),
                        Color(red: 0.65, green: 0.74, blue: 0.78)
                      ],
                startPoint: .top,
                endPoint: .bottom
            )

            RadialGradient(
                colors: [Color.white.opacity(isDark ? 0.10 : 0.36), Color.clear],
                center: UnitPoint(x: 0.54, y: 0.25),
                startRadius: 4,
                endRadius: 78
            )
        }
    }

    private var vintagePoweredOffScreen: some View {
        ZStack {
            LinearGradient(
                colors: isDark
                    ? [
                        Color(red: 0.095, green: 0.105, blue: 0.108),
                        Color(red: 0.065, green: 0.072, blue: 0.074),
                        Color(red: 0.080, green: 0.088, blue: 0.090)
                      ]
                    : [
                        Color(red: 0.245, green: 0.270, blue: 0.275),
                        Color(red: 0.185, green: 0.208, blue: 0.214),
                        Color(red: 0.215, green: 0.236, blue: 0.240)
                      ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            Canvas { ctx, size in
                let step: CGFloat = 3.0
                let dotColor = Color.black.opacity(isDark ? 0.30 : 0.16)
                var y: CGFloat = 2
                while y < size.height {
                    var x: CGFloat = 2
                    while x < size.width {
                        ctx.fill(Path(CGRect(x: x, y: y, width: 0.9, height: 0.9)), with: .color(dotColor))
                        x += step
                    }
                    y += step
                }

                let baselineY = size.height - 12.5
                var baseLine = Path()
                baseLine.move(to: CGPoint(x: 13, y: baselineY))
                baseLine.addLine(to: CGPoint(x: size.width - 13, y: baselineY))
                ctx.stroke(baseLine, with: .color(Color(red: 0.72, green: 0.78, blue: 0.76).opacity(isDark ? 0.10 : 0.14)), lineWidth: 0.6)

                let ticks = 16
                for i in 0...ticks {
                    let tx = 13 + (size.width - 26) * CGFloat(i) / CGFloat(ticks)
                    let tall = (i % 4 == 0)
                    var tick = Path()
                    tick.move(to: CGPoint(x: tx, y: baselineY - (tall ? 3.5 : 2.0)))
                    tick.addLine(to: CGPoint(x: tx, y: baselineY))
                    ctx.stroke(tick, with: .color(Color(red: 0.72, green: 0.78, blue: 0.76).opacity(isDark ? 0.10 : 0.15)), lineWidth: 0.6)
                }
            }

            HStack(spacing: 5) {
                Text("STANDBY")
                    .font(.system(size: 7.5, weight: .semibold, design: .monospaced))
                    .tracking(1.6)
                Text("·")
                Text("OFF")
                    .font(.system(size: 7.5, weight: .semibold, design: .monospaced))
                    .tracking(1.2)
            }
            .foregroundStyle(Color(red: 0.74, green: 0.80, blue: 0.78).opacity(isDark ? 0.17 : 0.24))
            .padding(.bottom, 8)

            LinearGradient(
                colors: [
                    Color.white.opacity(isDark ? 0.05 : 0.11),
                    Color.white.opacity(0.015),
                    Color.clear,
                    Color.black.opacity(0.18)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            RadialGradient(
                colors: [Color.clear, Color.black.opacity(isDark ? 0.45 : 0.30)],
                center: .center,
                startRadius: 34,
                endRadius: 92
            )
        }
        .allowsHitTesting(false)
    }
}
