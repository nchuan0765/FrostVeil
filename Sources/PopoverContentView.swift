import AppKit
import SwiftUI

private enum BackSettingsTab: String, CaseIterable, Identifiable {
    case visual = "visual"
    case general = "general"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .visual:  return "画面"
        case .general: return "通用"
        }
    }
}

struct PopoverContentView: View {
    @ObservedObject var state: AppState
    @ObservedObject var mixer: AudioMixer

    @State private var showBackPanel: Bool = false
    @State private var activeTab: BackSettingsTab = .visual

    private var palette: V5Palette {
        V5Palette.forTheme(state.panelTheme)
    }

    private var panelSize: NSSize {
        V5InstrumentFrontView.size(for: state.panelTheme)
    }

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [palette.bgTop, palette.bgBottom],
                startPoint: .top,
                endPoint: .bottom
            )

            // Keep both front and back pre-mounted so opening/closing Settings is a pure 120Hz GPU slide (zero view rebuild!)
            V5InstrumentFrontView(
                state: state,
                mixer: mixer,
                isFrontVisible: state.isHardwarePanelVisible && !showBackPanel,
                onOpenSettings: {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
                        showBackPanel = true
                    }
                }
            )
            .scaleEffect(showBackPanel ? 0.968 : 1.0)
            .opacity(showBackPanel ? 0.0 : 1.0)
            .allowsHitTesting(!showBackPanel)
            .animation(.easeOut(duration: 0.20), value: showBackPanel)

            V5BackSettingsView(
                state: state,
                mixer: mixer,
                activeTab: $activeTab,
                isBackVisible: state.isHardwarePanelVisible && showBackPanel,
                onBack: {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
                        showBackPanel = false
                    }
                }
            )
            .offset(y: showBackPanel ? 0 : panelSize.height)
            .opacity(showBackPanel ? 1.0 : 0.0)
            .allowsHitTesting(showBackPanel)
            .animation(.spring(response: 0.28, dampingFraction: 0.88), value: showBackPanel)
        }
        .frame(width: panelSize.width, height: panelSize.height)
        .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .stroke(
                    state.panelTheme == .dark
                        ? Color.white.opacity(0.09)
                        : Color.black.opacity(0.08),
                    lineWidth: 0.75
                )
        )
        .preferredColorScheme(state.panelTheme == .dark ? .dark : .light)
        .onAppear {
            TactileSoundEngine.shared.prewarmIfNeeded()
        }
        .onReceive(NotificationCenter.default.publisher(for: AppState.didCloseFloatingPanelNotification)) { _ in
            if showBackPanel {
                showBackPanel = false
            }
        }
    }
}

// MARK: - V5 Matching Back Settings Panel (Sliding 画面 <-> 通用 + T3 / M3 / Q7 / S1)

private struct V5BackSettingsView: View {
    @ObservedObject var state: AppState
    @ObservedObject var mixer: AudioMixer
    @Binding var activeTab: BackSettingsTab
    let isBackVisible: Bool
    let onBack: () -> Void

    @State private var isDetailsExpanded: Bool = false
    @State private var isHolidayGalleryExpanded: Bool = false
    @State private var rerolledFlash: Bool = false
    @State private var tabDragProgress: CGFloat? = nil

    private var palette: V5Palette {
        V5Palette.forTheme(state.panelTheme)
    }

    private var activeHoliday: ResolvedHoliday {
        HolidayIconRenderer.resolveHoliday(mode: state.holidayIconMode)
    }

    private var dominantSoundLight: ElementLight? {
        guard mixer.isAnyPlaying else { return nil }
        let activeTracks = mixer.tracks.filter { mixer.activeTrackIDs.contains($0.id) }
        guard let lead = activeTracks.max(by: { mixer.volume(for: $0.id) < mixer.volume(for: $1.id) }) else {
            return nil
        }
        return ElementLight.forTrackID(lead.id, isDark: palette.isDark)
    }

    var body: some View {
        let size = V5InstrumentFrontView.size(for: state.panelTheme)
        let pageProgress: CGFloat = tabDragProgress ?? (activeTab == .visual ? 0.0 : 1.0)

        VStack(spacing: 0) {
            topNavBar

            V5EtchedDivider(palette: palette)

            // Smooth Horizontal Sliding Two-Page Viewport synced directly with the pushable top shuttle!
            GeometryReader { geo in
                let pageW = geo.size.width
                HStack(spacing: 0) {
                    ScrollView(.vertical, showsIndicators: false) {
                        visualTabContent
                            .padding(.horizontal, 13)
                            .padding(.top, 10)
                            .padding(.bottom, 14)
                            .frame(minWidth: pageW, minHeight: geo.size.height, alignment: .top)
                            .background(V5NativeWindowDragView())
                    }
                    .frame(width: pageW, height: geo.size.height)

                    ScrollView(.vertical, showsIndicators: false) {
                        generalTabContent
                            .padding(.horizontal, 13)
                            .padding(.top, 10)
                            .padding(.bottom, 14)
                            .frame(minWidth: pageW, minHeight: geo.size.height, alignment: .top)
                            .background(V5NativeWindowDragView())
                    }
                    .frame(width: pageW, height: geo.size.height)
                }
                .offset(x: -pageProgress * pageW)
                .animation(
                    tabDragProgress == nil ? .spring(response: 0.34, dampingFraction: 0.84) : .none,
                    value: pageProgress
                )
            }
            .clipped()
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            V5EtchedDivider(palette: palette)

            bottomUtilityBar
        }
        .frame(width: size.width, height: size.height)
        .background(
            ZStack {
                LinearGradient(
                    colors: [palette.bgTop, palette.bgBottom],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                Image(nsImage: V5SurfaceGrain.shared.image(isDark: palette.isDark))
                    .resizable(resizingMode: .tile)
                    .opacity(palette.isDark ? 0.45 : 0.34)
                    .blendMode(.overlay)
                    .allowsHitTesting(false)
            }
        )
    }

    // MARK: - Top Navigation Bar (Back + Pushable 画面/通用 Shuttle + T3 Halo Theme Coin)

    private var topNavBar: some View {
        HStack(spacing: 10) {
            V5CircularIconButton(
                systemName: "chevron.left",
                palette: palette,
                helpText: "返回正面机身"
            ) {
                TactileSoundEngine.shared.play(.keyPress)
                onBack()
            }

            V5SegmentedRocker(
                options: BackSettingsTab.allCases.map { ($0, $0.title) },
                selection: $activeTab,
                palette: palette,
                height: 24,
                fontSize: 11.5,
                onDragProgress: { prog in
                    tabDragProgress = prog
                }
            )

            // T3 · Halo Ring Rotating Sun/Moon Theme Coin
            V5ThemeHaloButton(
                isDark: state.panelTheme == .dark,
                palette: palette
            ) {
                TactileSoundEngine.shared.play(.keyPress)
                withAnimation(.easeInOut(duration: 0.24)) {
                    state.panelTheme = state.panelTheme == .dark ? .light : .dark
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(V5NativeWindowDragView())
    }

    // MARK: - Tab 1: 画面 (Automatically follows front panel weather mode)

    private var visualTabContent: some View {
        let modeCaption: String = {
            let base = state.weatherMode == .snow ? "微雪画面" : "细雨画面"
            return state.isEnabled ? base : "\(base) · 已关闭"
        }()

        return VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8) {
                    sectionCaption(modeCaption)
                    Spacer(minLength: 4)
                    if state.weatherMode == .snow {
                        Button {
                            TactileSoundEngine.shared.play(.keyPress)
                            state.rerollSnowShapes()
                            rerolledFlash = true
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {
                                rerolledFlash = false
                            }
                        } label: {
                            HStack(spacing: 3.5) {
                                Image(systemName: "arrow.triangle.2.circlepath")
                                    .font(.system(size: 9, weight: .semibold))
                                Text(rerolledFlash ? "已换新" : "换雪形")
                                    .font(.system(size: 10, weight: .medium))
                            }
                            .foregroundStyle(palette.textPrimary)
                            .padding(.horizontal, 8)
                            .frame(height: 23)
                            .background(tactileCapBackground(cornerRadius: 6.5))
                        }
                        .buttonStyle(.plain)
                        .fixedSize()
                        .help("重新随机生成一组雪堆轮廓")
                    }
                }
                .padding(.bottom, 4)

                if state.weatherMode == .snow {
                    snowVisualControls
                } else {
                    rainVisualControls
                }
            }

            V5EtchedDivider(palette: palette)

            VStack(alignment: .leading, spacing: 0) {
                sectionCaption("桌面互动")
                    .padding(.bottom, 4)

                V5ToggleRow(
                    title: state.weatherMode == .snow ? "窗顶积雪" : "窗顶落雨",
                    subtitle: state.layerDepth == .behindWindows && state.enableWindowSnow
                        ? "当前置于背景，切回悬浮于窗口后可见"
                        : (state.weatherMode == .snow ? "晃动窗口可抖落积雪" : "窗口顶边轻溅水花"),
                    isOn: $state.enableWindowSnow,
                    palette: palette,
                    tone: .iceBlue
                )

                if state.weatherMode == .snow && state.enableWindowSnow {
                    thinDivider
                    segmentRow("雪层", selection: $state.windowSnowSize)
                }

                if state.weatherMode == .snow {
                    thinDivider
                    V5ToggleRow(
                        title: "微风拂雪",
                        subtitle: "鼠标划过轻拂雪花",
                        isOn: $state.enableCursorWind,
                        palette: palette,
                        tone: .iceBlue
                    )
                }
            }
        }
    }

    private var snowVisualControls: some View {
        VStack(alignment: .leading, spacing: 0) {
            segmentRow("雪势", selection: $state.density)
            thinDivider
            segmentRow("飘速", selection: $state.snowSpeed)
            thinDivider
            segmentRow("积雪", selection: $state.driftThickness)
            thinDivider
            detailsDisclosureHeader

            if isDetailsExpanded {
                VStack(alignment: .leading, spacing: 0) {
                    thinDivider
                    segmentRow("冰晶", selection: crystalFrequencyBinding)
                    thinDivider
                    V5ToggleRow(title: "底边积雪与星芒", isOn: snowBottomBinding, palette: palette, tone: .iceBlue)
                    thinDivider
                    V5ToggleRow(title: "氛围柔雾与霜尘", isOn: snowHazeBinding, palette: palette, tone: .iceBlue)
                }
                .transition(.opacity)
            }
        }
    }

    private var rainVisualControls: some View {
        VStack(alignment: .leading, spacing: 0) {
            segmentRow("雨势", selection: $state.rainDensity)
            thinDivider
            segmentRow("节奏", selection: $state.rainPace)
            thinDivider
            segmentRow("雨丝", selection: $state.rainSize)
            thinDivider
            detailsDisclosureHeader

            if isDetailsExpanded {
                VStack(alignment: .leading, spacing: 0) {
                    thinDivider
                    V5ToggleRow(title: "落点涟漪与水花", isOn: rainRippleBinding, palette: palette, tone: .iceBlue)
                    thinDivider
                    V5ToggleRow(title: "氤氲雨雾", isOn: rainMistBinding, palette: palette, tone: .iceBlue)
                }
                .transition(.opacity)
            }
        }
    }

    private var detailsDisclosureHeader: some View {
        Button {
            TactileSoundEngine.shared.play(.softTap)
            withAnimation(.easeInOut(duration: 0.16)) {
                isDetailsExpanded.toggle()
            }
        } label: {
            HStack {
                Text("画面细节")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(palette.textSecondary)
                Spacer()
                HStack(spacing: 3) {
                    Text(isDetailsExpanded ? "收起" : "展开")
                        .font(.system(size: 10))
                    Image(systemName: isDetailsExpanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 8.5, weight: .semibold))
                }
                .foregroundStyle(palette.textMuted)
            }
            .padding(.vertical, 7)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Tab 2: 通用

    private var generalTabContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 0) {
                sectionCaption("声音与机身")
                    .padding(.bottom, 6)

                V5AnalogTunerVolume(
                    value: $mixer.masterVolume,
                    palette: palette
                )

                thinDivider

                V5ToggleRow(
                    title: "实体按键音效",
                    subtitle: "旋钮与推子操作时触发微动声",
                    isOn: $state.enableKeySound,
                    palette: palette,
                    tone: .iceBlue,
                    forceSound: true
                )

                thinDivider

                V5ToggleRow(
                    title: "窗口置顶",
                    subtitle: "关闭后可被其他应用自然遮挡",
                    isOn: $state.panelAlwaysOnTop,
                    palette: palette,
                    tone: .iceBlue
                )
            }

            V5EtchedDivider(palette: palette)

            holidayGallerySection

            V5EtchedDivider(palette: palette)

            VStack(alignment: .leading, spacing: 0) {
                sectionCaption("显示设置")
                    .padding(.bottom, 4)

                segmentRow("范围", selection: $state.displayMode)
                thinDivider
                segmentRow("层级", selection: $state.layerDepth)
                thinDivider
                segmentRow("色调", selection: $state.colorTone)
            }
        }
    }

    private var holidayGallerySection: some View {
        let current = activeHoliday
        let statusTitle: String = {
            switch state.holidayIconMode {
            case .auto:
                return current == .normal ? "跟随日历 · 日常" : "跟随日历 · \(current.displayName)"
            case .off:
                return "日常"
            default:
                return state.holidayIconMode.title
            }
        }()
        let statusSubtitle: String = {
            switch state.holidayIconMode {
            case .auto: return "公历与农历节日自动换装，节后还原"
            case .off: return "保持日常极简雪标"
            default: return "已固定显示所选节日图标"
            }
        }()

        return VStack(alignment: .leading, spacing: 8) {
            sectionCaption("节日外观")

            HStack(spacing: 9) {
                if let img = HolidayIconRenderer.previewIconImage(for: current) {
                    Image(nsImage: img)
                        .resizable()
                        .interpolation(.high)
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 26, height: 26)
                }

                VStack(alignment: .leading, spacing: 1.5) {
                    Text(statusTitle)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(palette.textPrimary)
                        .lineLimit(1)
                    Text(statusSubtitle)
                        .font(.system(size: 9.5))
                        .foregroundStyle(palette.textSecondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                Button {
                    TactileSoundEngine.shared.play(.softTap)
                    withAnimation(.easeInOut(duration: 0.16)) {
                        isHolidayGalleryExpanded.toggle()
                    }
                } label: {
                    HStack(spacing: 3) {
                        Text(isHolidayGalleryExpanded ? "收起" : "更换")
                            .font(.system(size: 10, weight: .medium))
                        Image(systemName: isHolidayGalleryExpanded ? "chevron.up" : "chevron.down")
                            .font(.system(size: 8.5, weight: .semibold))
                    }
                    .foregroundStyle(palette.textPrimary)
                    .padding(.horizontal, 8)
                    .frame(height: 24)
                    .background(tactileCapBackground(cornerRadius: 6.5))
                }
                .buttonStyle(.plain)
            }

            if isHolidayGalleryExpanded {
                VStack(spacing: 8) {
                    HStack(spacing: 8) {
                        Button {
                            TactileSoundEngine.shared.play(.keyPress)
                            state.holidayIconMode = .auto
                        } label: {
                            HStack(spacing: 5) {
                                Circle()
                                    .fill(state.holidayIconMode == .auto ? palette.masterLedRing : palette.textMuted.opacity(0.4))
                                    .frame(width: 5, height: 5)
                                    .shadow(
                                        color: state.holidayIconMode == .auto ? palette.masterLedGlow.opacity(0.8) : .clear,
                                        radius: 2
                                    )
                                Text("跟随日历")
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundStyle(palette.textPrimary)
                            }
                            .padding(.horizontal, 9)
                            .frame(height: 24)
                            .background(tactileCapBackground(cornerRadius: 6.5, highlighted: state.holidayIconMode == .auto))
                        }
                        .buttonStyle(.plain)

                        Spacer()

                        if state.holidayIconMode != .off {
                            V5SegmentedRocker(
                                options: HolidayMenuBarStyle.allCases.map { ($0, $0.title) },
                                selection: $state.holidayMenuBarStyle,
                                palette: palette,
                                height: 22,
                                fontSize: 9.5
                            )
                            .frame(width: 96)
                        }
                    }

                    let columns = Array(repeating: GridItem(.flexible(), spacing: 5), count: 4)
                    LazyVGrid(columns: columns, spacing: 5) {
                        ForEach(ResolvedHoliday.allCases) { item in
                            let isSelected: Bool = {
                                if state.holidayIconMode == .auto {
                                    return item == current
                                }
                                return state.holidayIconMode == item.iconMode
                            }()

                            Button {
                                TactileSoundEngine.shared.play(.keyPress)
                                state.holidayIconMode = item.iconMode
                            } label: {
                                VStack(spacing: 2.5) {
                                    if let thumb = HolidayIconRenderer.previewIconImage(for: item) {
                                        Image(nsImage: thumb)
                                            .resizable()
                                            .interpolation(.high)
                                            .aspectRatio(contentMode: .fit)
                                            .frame(width: 32, height: 32)
                                    }
                                    Text(item.displayName)
                                        .font(.system(size: 9.5, weight: isSelected ? .semibold : .regular))
                                        .foregroundStyle(isSelected ? palette.textPrimary : palette.textSecondary)
                                        .lineLimit(1)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 4.5)
                                .background(
                                    Group {
                                        if isSelected {
                                            RoundedRectangle(cornerRadius: 7.5, style: .continuous)
                                                .fill(LinearGradient(colors: [palette.segCapTop, palette.segCapBottom], startPoint: .top, endPoint: .bottom))
                                                .overlay(
                                                    RoundedRectangle(cornerRadius: 7.5, style: .continuous)
                                                        .stroke(
                                                            LinearGradient(
                                                                colors: [
                                                                    Color.white.opacity(palette.isDark ? 0.16 : 0.85),
                                                                    Color.clear,
                                                                    Color.black.opacity(palette.isDark ? 0.36 : 0.10)
                                                                ],
                                                                startPoint: .top,
                                                                endPoint: .bottom
                                                            ),
                                                            lineWidth: 0.85
                                                        )
                                                )
                                                .shadow(color: palette.knobShadow.opacity(0.68), radius: 2.0, y: 1.1)
                                        } else {
                                            Color.clear
                                        }
                                    }
                                )
                                .contentShape(RoundedRectangle(cornerRadius: 7.5, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(6)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(palette.wellFill.opacity(palette.isDark ? 0.78 : 0.55))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .stroke(
                                        LinearGradient(
                                            colors: [palette.wellInnerShadow.opacity(0.65), palette.wellBottomRim.opacity(0.75)],
                                            startPoint: .top,
                                            endPoint: .bottom
                                        ),
                                        lineWidth: 0.8
                                    )
                            )
                    )
                }
                .transition(.opacity)
            }
        }
    }

    // MARK: - Bottom Utility Bar (Left: M3 Live Soundwave Round Button | Right: Q7 Subtle Hover-Coral Exit Icon)

    private var bottomUtilityBar: some View {
        HStack {
            V5SoundwaveMuteButton(
                isPlaying: mixer.isAnyPlaying,
                isPanelVisible: isBackVisible,
                palette: palette
            ) {
                let willMute = mixer.isAnyPlaying
                TactileSoundEngine.shared.play(willMute ? .toggleOff : .toggleOn)
                mixer.toggleMasterAudio(for: state.weatherMode)
            }

            Spacer()

            V5SubtleExitButton(palette: palette) {
                TactileSoundEngine.shared.play(.softTap)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) {
                    NSApp.terminate(nil)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 7)
        .background(V5NativeWindowDragView())
    }

    // MARK: - Grouped Detail Bindings

    private var crystalFrequencyBinding: Binding<CrystalFrequency> {
        Binding(
            get: { state.crystalFrequency },
            set: { newVal in
                state.showHeroCrystals = true
                state.crystalFrequency = newVal
            }
        )
    }

    private var snowBottomBinding: Binding<Bool> {
        Binding(
            get: { state.showLivingSnow || state.showSnowStars },
            set: { newVal in
                state.showLivingSnow = newVal
                state.showSnowStars = newVal
            }
        )
    }

    private var snowHazeBinding: Binding<Bool> {
        Binding(
            get: { state.showBottomMist || state.showCornerHaze || state.showCornerSparkle },
            set: { newVal in
                state.showBottomMist = newVal
                state.showCornerHaze = newVal
                state.showCornerSparkle = newVal
            }
        )
    }

    private var rainRippleBinding: Binding<Bool> {
        Binding(
            get: { state.showRainRipples || state.showRainShimmerSplash },
            set: { newVal in
                state.showRainRipples = newVal
                state.showRainShimmerSplash = newVal
            }
        )
    }

    private var rainMistBinding: Binding<Bool> {
        Binding(
            get: { state.showRainFlowMist || state.showRainMist || state.showRainCorner },
            set: { newVal in
                state.showRainFlowMist = newVal
                state.showRainMist = newVal
                state.showRainCorner = newVal
            }
        )
    }

    // MARK: - Helpers

    private var thinDivider: some View {
        V5EtchedDivider(palette: palette).opacity(0.52)
    }

    private func sectionCaption(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(palette.textMuted)
            .tracking(0.3)
    }

    private func tactileCapBackground(cornerRadius: CGFloat, highlighted: Bool = false) -> some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .fill(LinearGradient(colors: [palette.segCapTop, palette.segCapBottom], startPoint: .top, endPoint: .bottom))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(
                        highlighted
                            ? (palette.isDark ? Color(red: 0.96, green: 0.74, blue: 0.42).opacity(0.55) : Color(red: 0.56, green: 0.54, blue: 0.50).opacity(0.32))
                            : palette.segCapRim,
                        lineWidth: 0.85
                    )
            )
            .shadow(color: palette.knobShadow.opacity(0.7), radius: 1.8, y: 1)
    }

    private func segmentRow<T: Hashable & CaseIterable & Identifiable>(
        _ label: String,
        selection: Binding<T>
    ) -> some View where T.AllCases: RandomAccessCollection {
        HStack(spacing: 7) {
            Text(label)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(palette.textPrimary)
                .frame(width: 40, alignment: .leading)

            V5SegmentedRocker(
                options: T.allCases.map { ($0, titleFor($0)) },
                selection: selection,
                palette: palette,
                height: 22,
                fontSize: 9.5
            )
        }
        .padding(.vertical, 6)
    }

    private func titleFor<T>(_ item: T) -> String {
        switch item {
        case let v as DisplayMode:         return v.title
        case let v as OverlayLayerDepth:   return v.title
        case let v as ColorTone:           return v.title
        case let v as HolidayMenuBarStyle: return v.title
        case let v as BottomSnowStyle:     return v.title
        case let v as WindowSnowSize:      return v.title
        case let v as DensityPreset:       return v.title
        case let v as SnowSpeed:           return v.title
        case let v as CrystalFrequency:    return v.title
        case let v as DriftThickness:      return v.title
        case let v as RainDensity:         return v.title
        case let v as RainPace:            return v.title
        case let v as RainSize:            return v.title
        default:                           return ""
        }
    }
}

// MARK: - Tactile Circular Back Button

private struct V5CircularIconButton: View {
    let systemName: String
    let palette: V5Palette
    let helpText: String
    let action: () -> Void

    @State private var isPressed = false

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: palette.isDark
                                ? [Color(red: 0.060, green: 0.058, blue: 0.055), Color(red: 0.115, green: 0.110, blue: 0.104)]
                                : [Color(red: 0.745, green: 0.726, blue: 0.688), Color(red: 0.865, green: 0.848, blue: 0.812)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 29, height: 29)
                    .overlay(
                        Circle()
                            .stroke(
                                LinearGradient(
                                    colors: [Color.black.opacity(palette.isDark ? 0.75 : 0.16), Color.white.opacity(palette.isDark ? 0.09 : 0.78)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                lineWidth: 0.75
                            )
                    )

                Circle()
                    .fill(
                        LinearGradient(
                            colors: [palette.knobTop, palette.knobBottom],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 24, height: 24)
                    .overlay(
                        Circle()
                            .stroke(
                                LinearGradient(
                                    colors: [
                                        Color.white.opacity(palette.isDark ? 0.16 : 0.80),
                                        Color.clear,
                                        Color.black.opacity(palette.isDark ? 0.45 : 0.14)
                                    ],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                lineWidth: 0.8
                            )
                    )
                    .shadow(color: Color.black.opacity(palette.isDark ? 0.65 : 0.24), radius: 2.0, x: 0.6, y: 1.3)
                    .scaleEffect(isPressed ? 0.94 : 1.0)

                Image(systemName: systemName)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(palette.textPrimary)
            }
            .frame(width: 29, height: 29)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(helpText)
    }
}

// MARK: - T3 · Halo Ring Rotating Sun/Moon Theme Coin

private struct V5ThemeHaloButton: View {
    let isDark: Bool
    let palette: V5Palette
    let action: () -> Void

    @State private var isHovered: Bool = false

    var body: some View {
        // Warm sun-amber halo matching the sun/moon glyph (zero jarring blue border!)
        let haloColor = isDark
            ? Color(red: 0.96, green: 0.74, blue: 0.40)
            : Color(red: 0.88, green: 0.62, blue: 0.26)
        let glyphColor = isDark
            ? Color(red: 0.96, green: 0.74, blue: 0.40)
            : Color(red: 0.88, green: 0.60, blue: 0.22)

        Button(action: action) {
            ZStack {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: palette.isDark
                                ? [Color(red: 0.060, green: 0.058, blue: 0.055), Color(red: 0.115, green: 0.110, blue: 0.104)]
                                : [Color(red: 0.745, green: 0.726, blue: 0.688), Color(red: 0.865, green: 0.848, blue: 0.812)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 29, height: 29)

                Circle()
                    .fill(
                        LinearGradient(
                            colors: [palette.knobTop, palette.knobBottom],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 24, height: 24)
                    .overlay(
                        Circle()
                            .stroke(
                                isHovered
                                    ? haloColor.opacity(0.62)
                                    : haloColor.opacity(isDark ? 0.30 : 0.26),
                                lineWidth: 1.0
                            )
                    )
                    .shadow(color: haloColor.opacity(isHovered ? 0.28 : 0.08), radius: isHovered ? 3.2 : 1.2)
                    .shadow(color: Color.black.opacity(palette.isDark ? 0.60 : 0.20), radius: 1.8, x: 0.5, y: 1.2)

                Image(systemName: isDark ? "moon.fill" : "sun.max.fill")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(glyphColor)
                    .rotationEffect(.degrees(isDark ? 180 : 0))
                    .animation(.spring(response: 0.38, dampingFraction: 0.74), value: isDark)
            }
            .frame(width: 29, height: 29)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help(isDark ? "切换暖瓷浅白机身" : "切换可可炭黑机身")
    }
}

// MARK: - M3 · Compact Circular Breathing Soundwave Mute / Resume Button

private struct V5SoundwaveMuteButton: View {
    let isPlaying: Bool
    let isPanelVisible: Bool
    let palette: V5Palette
    let action: () -> Void

    @State private var isHovered: Bool = false
    @State private var animatingBars: Bool = false

    private var shouldAnimate: Bool {
        isPlaying && isPanelVisible
    }

    var body: some View {
        let waveColor = isPlaying
            ? (palette.isDark
                ? Color(red: 0.95, green: 0.68, blue: 0.32)
                : Color(red: 0.43, green: 0.59, blue: 0.75))
            : palette.textMuted.opacity(0.62)

        Button(action: action) {
            ZStack {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: palette.isDark
                                ? [Color(red: 0.060, green: 0.058, blue: 0.055), Color(red: 0.115, green: 0.110, blue: 0.104)]
                                : [Color(red: 0.745, green: 0.726, blue: 0.688), Color(red: 0.865, green: 0.848, blue: 0.812)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 29, height: 29)

                Circle()
                    .fill(
                        LinearGradient(
                            colors: [palette.knobTop, palette.knobBottom],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 24, height: 24)
                    .overlay(
                        Circle()
                            .stroke(
                                isPlaying
                                    ? waveColor.opacity(isHovered ? 0.65 : 0.34)
                                    : Color.white.opacity(palette.isDark ? 0.10 : 0.70),
                                lineWidth: 1.0
                            )
                    )
                    .shadow(color: Color.black.opacity(palette.isDark ? 0.60 : 0.20), radius: 1.8, x: 0.5, y: 1.2)

                // Pure GPU repeating bar pulse (0% CPU, silky 120Hz when playing & visible)
                HStack(alignment: .center, spacing: 2.2) {
                    Capsule(style: .continuous)
                        .fill(waveColor)
                        .frame(width: 2.1, height: isPlaying ? 9.5 : 2.5)
                        .scaleEffect(y: shouldAnimate ? (animatingBars ? 1.0 : 0.42) : 1.0, anchor: .center)
                        .animation(
                            shouldAnimate
                                ? .easeInOut(duration: 0.58).repeatForever(autoreverses: true)
                                : .easeOut(duration: 0.18),
                            value: animatingBars
                        )
                    Capsule(style: .continuous)
                        .fill(waveColor)
                        .frame(width: 2.1, height: isPlaying ? 11.0 : 2.5)
                        .scaleEffect(y: shouldAnimate ? (animatingBars ? 0.40 : 1.0) : 1.0, anchor: .center)
                        .animation(
                            shouldAnimate
                                ? .easeInOut(duration: 0.48).repeatForever(autoreverses: true)
                                : .easeOut(duration: 0.18),
                            value: animatingBars
                        )
                    Capsule(style: .continuous)
                        .fill(waveColor)
                        .frame(width: 2.1, height: isPlaying ? 9.0 : 2.5)
                        .scaleEffect(y: shouldAnimate ? (animatingBars ? 0.92 : 0.38) : 1.0, anchor: .center)
                        .animation(
                            shouldAnimate
                                ? .easeInOut(duration: 0.66).repeatForever(autoreverses: true)
                                : .easeOut(duration: 0.18),
                            value: animatingBars
                        )
                }
                .frame(height: 12, alignment: .center)
            }
            .frame(width: 29, height: 29)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .onAppear {
            animatingBars = shouldAnimate
        }
        .onChange(of: shouldAnimate) { active in
            animatingBars = active
        }
        .help(isPlaying ? "静音全部声景" : "恢复声景播放")
    }
}

// MARK: - Q7 · Minimal Baseless Soft-Coral Hover Exit Glyph

private struct V5SubtleExitButton: View {
    let palette: V5Palette
    let action: () -> Void

    @State private var isHovered: Bool = false

    var body: some View {
        let coral = Color(red: 0.85, green: 0.36, blue: 0.30)

        Button(action: action) {
            ZStack {
                Circle()
                    .fill(coral.opacity(isHovered ? (palette.isDark ? 0.22 : 0.13) : 0.0))
                    .frame(width: 27, height: 27)
                    .animation(.easeInOut(duration: 0.18), value: isHovered)

                Image(systemName: "rectangle.portrait.and.arrow.right")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(isHovered ? coral : palette.textSecondary.opacity(0.75))
                    .animation(.easeInOut(duration: 0.18), value: isHovered)
            }
            .frame(width: 27, height: 27)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help("退出 FrostVeil")
    }
}
