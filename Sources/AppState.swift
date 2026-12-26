import AppKit
import Combine

enum WeatherMode: String, CaseIterable, Identifiable {
    case snow = "snow"
    case rain = "rain"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .snow: return "微雪"
        case .rain: return "细雨"
        }
    }

    var symbolName: String {
        switch self {
        case .snow: return "snowflake"
        case .rain: return "cloud.drizzle"
        }
    }
}

enum DisplayMode: String, CaseIterable, Identifiable {
    case fullScreen = "fullScreen"
    case bottomEdge = "bottomEdge"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .fullScreen: return "全屏"
        case .bottomEdge: return "仅底边"
        }
    }
}

enum DensityPreset: String, CaseIterable, Identifiable {
    case minimal = "minimal"
    case refined = "refined"
    case gentle = "gentle"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .minimal: return "小雪"
        case .refined: return "中雪"
        case .gentle: return "大雪"
        }
    }

    var densityScale: Float {
        switch self {
        case .minimal: return 0.52
        case .refined: return 1.05
        case .gentle: return 2.10
        }
    }

    var speedScale: CGFloat {
        switch self {
        case .minimal: return 0.88
        case .refined: return 1.00
        case .gentle: return 1.24
        }
    }
}

enum CrystalFrequency: String, CaseIterable, Identifiable {
    case sparse = "sparse"
    case medium = "medium"
    case rich = "rich"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .sparse: return "偶发"
        case .medium: return "适中"
        case .rich: return "丰富"
        }
    }

    var concurrentCount: Float {
        switch self {
        case .sparse: return 4.5
        case .medium: return 9.5
        case .rich: return 16.0
        }
    }
}

enum SnowSpeed: String, CaseIterable, Identifiable {
    case slow = "slow"
    case natural = "natural"
    case brisk = "brisk"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .slow: return "舒缓"
        case .natural: return "自然"
        case .brisk: return "轻快"
        }
    }

    var multiplier: CGFloat {
        switch self {
        case .slow: return 1.15
        case .natural: return 2.10
        case .brisk: return 3.30
        }
    }
}

enum RainSize: String, CaseIterable, Identifiable {
    case delicate = "delicate"
    case medium = "medium"
    case bold = "bold"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .delicate: return "纤细"
        case .medium: return "适中"
        case .bold: return "明显"
        }
    }

    var scaleFactor: CGFloat {
        switch self {
        case .delicate: return 0.90
        case .medium: return 1.35
        case .bold: return 1.80
        }
    }

    var alphaBoost: Float {
        switch self {
        case .delicate: return 1.0
        case .medium: return 1.32
        case .bold: return 1.55
        }
    }
}

enum DriftThickness: String, CaseIterable, Identifiable {
    case thin = "thin"
    case medium = "medium"
    case lush = "lush"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .thin: return "轻薄"
        case .medium: return "适中"
        case .lush: return "丰盈"
        }
    }

    var heightScale: CGFloat {
        switch self {
        case .thin: return 0.62
        case .medium: return 1.00
        case .lush: return 1.88
        }
    }

    var richnessScale: Float {
        switch self {
        case .thin: return 0.78
        case .medium: return 1.00
        case .lush: return 1.28
        }
    }
}

enum RainDensity: String, CaseIterable, Identifiable {
    case sparse = "sparse"
    case gentle = "gentle"
    case misty = "misty"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .sparse: return "微雨"
        case .gentle: return "细雨"
        case .misty: return "烟雨"
        }
    }

    var streakFactor: Float {
        switch self {
        case .sparse: return 0.55
        case .gentle: return 1.0
        case .misty: return 1.65
        }
    }

    var rippleInterval: TimeInterval {
        switch self {
        case .sparse: return 1.15
        case .gentle: return 0.68
        case .misty: return 0.42
        }
    }
}

enum RainPace: String, CaseIterable, Identifiable {
    case slow = "slow"
    case calm = "calm"
    case brisk = "brisk"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .slow: return "舒缓"
        case .calm: return "自然"
        case .brisk: return "轻快"
        }
    }

    var velocity: CGFloat {
        switch self {
        case .slow: return 145
        case .calm: return 225
        case .brisk: return 340
        }
    }

    var angleRadians: CGFloat {
        switch self {
        case .slow: return 0.10
        case .calm: return 0.14
        case .brisk: return 0.19
        }
    }

    var rippleDuration: CFTimeInterval {
        switch self {
        case .slow: return 2.3
        case .calm: return 1.75
        case .brisk: return 1.25
        }
    }
}

enum ColorTone: String, CaseIterable, Identifiable {
    case auto = "auto"
    case iceBlue = "iceBlue"
    case moonWhite = "moonWhite"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .auto: return "自动"
        case .iceBlue: return "冰蓝"
        case .moonWhite: return "月白"
        }
    }
}

enum OverlayLayerDepth: String, CaseIterable, Identifiable {
    case foreground = "foreground"
    case behindWindows = "behindWindows"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .foreground: return "悬浮于窗口"
        case .behindWindows: return "置于背景"
        }
    }
}

enum BottomSnowStyle: String, CaseIterable, Identifiable {
    case classicMist = "classicMist"
    case frostRimOnly = "frostRimOnly"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .classicMist: return "柔雾"
        case .frostRimOnly: return "霜光"
        }
    }
}

enum WindowSnowSize: String, CaseIterable, Identifiable {
    case tiny = "tiny"
    case small = "small"
    case medium = "medium"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .tiny: return "极薄"
        case .small: return "轻盈"
        case .medium: return "适中"
        }
    }

    var maxHeightPt: CGFloat {
        switch self {
        case .tiny: return 14.0
        case .small: return 20.0
        case .medium: return 26.0
        }
    }

    var rimMaxHeightPt: CGFloat {
        switch self {
        case .tiny: return 13.0
        case .small: return 17.0
        case .medium: return 22.0
        }
    }
}

enum PanelTheme: String, CaseIterable, Identifiable {
    case dark = "dark"
    case light = "light"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .dark: return "可可炭黑"
        case .light: return "暖瓷浅白"
        }
    }
}

enum HolidayMenuBarStyle: String, CaseIterable, Identifiable {
    case color = "color"
    case monochrome = "monochrome"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .color: return "彩色"
        case .monochrome: return "纯色"
        }
    }
}

enum HolidayIconMode: String, CaseIterable, Identifiable {
    case auto = "auto"
    case off = "off"
    case newYear = "newYear"
    case springFestival = "springFestival"
    case lanternFestival = "lanternFestival"
    case valentine = "valentine"
    case qingming = "qingming"
    case duanwu = "duanwu"
    case qixi = "qixi"
    case midAutumn = "midAutumn"
    case nationalDay = "nationalDay"
    case halloween = "halloween"
    case christmas = "christmas"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .auto: return "跟随日历"
        case .off: return "日常"
        case .newYear: return "元旦"
        case .springFestival: return "春节"
        case .lanternFestival: return "元宵"
        case .valentine: return "情人节"
        case .qingming: return "清明"
        case .duanwu: return "端午"
        case .qixi: return "七夕"
        case .midAutumn: return "中秋"
        case .nationalDay: return "国庆"
        case .halloween: return "万圣"
        case .christmas: return "圣诞"
        }
    }
}

final class AppState: ObservableObject {
    static let shared = AppState()
    static let didChangeNotification = Notification.Name("FrostVeilStateDidChange")
    static let didRerollSnowShapesNotification = Notification.Name("FrostVeilDidRerollSnowShapes")
    static let didRequestResetHardwarePositionNotification = Notification.Name("FrostVeilResetHardwarePosition")
    static let didCloseFloatingPanelNotification = Notification.Name("FrostVeilDidCloseFloatingPanel")

    private let defaults = UserDefaults.standard

    @Published var isEnabled: Bool {
        didSet { defaults.set(isEnabled, forKey: "isEnabled"); notify() }
    }

    @Published var weatherMode: WeatherMode {
        didSet {
            defaults.set(weatherMode.rawValue, forKey: "weatherMode")
            if oldValue != weatherMode {
                AudioMixer.shared.stopAllForWeatherSwitch()
            }
            notify()
        }
    }

    @Published var displayMode: DisplayMode {
        didSet { defaults.set(displayMode.rawValue, forKey: "displayMode"); notify() }
    }

    @Published var colorTone: ColorTone {
        didSet { defaults.set(colorTone.rawValue, forKey: "colorTone"); notify() }
    }

    @Published var layerDepth: OverlayLayerDepth {
        didSet { defaults.set(layerDepth.rawValue, forKey: "layerDepth"); notify() }
    }

    // v4: Desktop interaction & bottom edge style
    @Published var bottomSnowStyle: BottomSnowStyle {
        didSet { defaults.set(bottomSnowStyle.rawValue, forKey: "bottomSnowStyle"); notify() }
    }
    @Published var enableWindowSnow: Bool {
        didSet { defaults.set(enableWindowSnow, forKey: "enableWindowSnow"); notify() }
    }
    @Published var windowSnowSize: WindowSnowSize {
        didSet { defaults.set(windowSnowSize.rawValue, forKey: "windowSnowSize"); notify() }
    }
    @Published var enableCursorWind: Bool {
        didSet { defaults.set(enableCursorWind, forKey: "enableCursorWind"); notify() }
    }
    @Published var holidayIconMode: HolidayIconMode {
        didSet { defaults.set(holidayIconMode.rawValue, forKey: "holidayIconMode"); notify() }
    }
    @Published var holidayMenuBarStyle: HolidayMenuBarStyle {
        didSet { defaults.set(holidayMenuBarStyle.rawValue, forKey: "holidayMenuBarStyle"); notify() }
    }

    // V5 Draggable Hardware instrument panel preferences
    @Published var panelTheme: PanelTheme {
        didSet { defaults.set(panelTheme.rawValue, forKey: "panelTheme"); notify() }
    }
    @Published var enableKeySound: Bool {
        didSet { defaults.set(enableKeySound, forKey: "enableKeySound") }
    }
    @Published var enableSpeakerGlow: Bool {
        didSet { defaults.set(enableSpeakerGlow, forKey: "enableSpeakerGlow") }
    }
    @Published var panelAlwaysOnTop: Bool {
        didSet { defaults.set(panelAlwaysOnTop, forKey: "panelAlwaysOnTop"); notify() }
    }
    @Published var isHardwarePinnedOnDesk: Bool = false
    @Published var isHardwarePanelVisible: Bool = false

    // Snow modules (B + D + S4)
    @Published var density: DensityPreset {
        didSet { defaults.set(density.rawValue, forKey: "density"); notify() }
    }
    @Published var snowSpeed: SnowSpeed {
        didSet { defaults.set(snowSpeed.rawValue, forKey: "snowSpeed"); notify() }
    }
    @Published var crystalFrequency: CrystalFrequency {
        didSet { defaults.set(crystalFrequency.rawValue, forKey: "crystalFrequency"); notify() }
    }
    @Published var showFineSnow: Bool {
        didSet { defaults.set(showFineSnow, forKey: "showFineSnow"); notify() }
    }
    @Published var showHeroCrystals: Bool {
        didSet { defaults.set(showHeroCrystals, forKey: "showHeroCrystals"); notify() }
    }
    @Published var showBottomMist: Bool {
        didSet { defaults.set(showBottomMist, forKey: "showBottomMist"); notify() }
    }
    @Published var showCornerHaze: Bool {
        didSet { defaults.set(showCornerHaze, forKey: "showCornerHaze"); notify() }
    }
    @Published var showCornerSparkle: Bool {
        didSet { defaults.set(showCornerSparkle, forKey: "showCornerSparkle"); notify() }
    }
    @Published var showLivingSnow: Bool {
        didSet { defaults.set(showLivingSnow, forKey: "showLivingSnow"); notify() }
    }
    @Published var showSnowStars: Bool {
        didSet { defaults.set(showSnowStars, forKey: "showSnowStars"); notify() }
    }
    @Published var driftThickness: DriftThickness {
        didSet { defaults.set(driftThickness.rawValue, forKey: "driftThickness"); notify() }
    }

    // Rain modules (R1 + R3 Fusion)
    @Published var rainDensity: RainDensity {
        didSet { defaults.set(rainDensity.rawValue, forKey: "rainDensity"); notify() }
    }
    @Published var rainPace: RainPace {
        didSet { defaults.set(rainPace.rawValue, forKey: "rainPace"); notify() }
    }
    @Published var rainSize: RainSize {
        didSet { defaults.set(rainSize.rawValue, forKey: "rainSize"); notify() }
    }
    @Published var showRainStreaks: Bool {
        didSet { defaults.set(showRainStreaks, forKey: "showRainStreaks"); notify() }
    }
    @Published var showRainRipples: Bool {
        didSet { defaults.set(showRainRipples, forKey: "showRainRipples"); notify() }
    }
    @Published var showRainMist: Bool {
        didSet { defaults.set(showRainMist, forKey: "showRainMist"); notify() }
    }
    @Published var showRainCorner: Bool {
        didSet { defaults.set(showRainCorner, forKey: "showRainCorner"); notify() }
    }
    @Published var showRainShimmerSplash: Bool {
        didSet { defaults.set(showRainShimmerSplash, forKey: "showRainShimmerSplash"); notify() }
    }
    @Published var showRainFlowMist: Bool {
        didSet { defaults.set(showRainFlowMist, forKey: "showRainFlowMist"); notify() }
    }

    var resolvedIsDarkPalette: Bool {
        switch colorTone {
        case .iceBlue:
            return false
        case .moonWhite:
            return true
        case .auto:
            let appearance = NSApp?.effectiveAppearance ?? NSAppearance.currentDrawing()
            return appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        }
    }

    private init() {
        defaults.register(defaults: [
            "isEnabled": true,
            "weatherMode": WeatherMode.snow.rawValue,
            "displayMode": DisplayMode.fullScreen.rawValue,
            "colorTone": ColorTone.iceBlue.rawValue,
            "layerDepth": OverlayLayerDepth.foreground.rawValue,
            "bottomSnowStyle": BottomSnowStyle.classicMist.rawValue,
            "enableWindowSnow": true,
            "windowSnowSize": WindowSnowSize.tiny.rawValue,
            "enableCursorWind": true,
            "holidayIconMode": HolidayIconMode.auto.rawValue,
            "holidayMenuBarStyle": HolidayMenuBarStyle.color.rawValue,
            "panelTheme": PanelTheme.light.rawValue,
            "enableKeySound": true,
            "enableSpeakerGlow": true,
            "panelAlwaysOnTop": false,
            "density": DensityPreset.refined.rawValue,
            "snowSpeed": SnowSpeed.natural.rawValue,
            "crystalFrequency": CrystalFrequency.medium.rawValue,
            "showFineSnow": true,
            "showHeroCrystals": true,
            "showBottomMist": true,
            "showCornerHaze": true,
            "showCornerSparkle": true,
            "showLivingSnow": true,
            "showSnowStars": true,
            "driftThickness": DriftThickness.medium.rawValue,
            "rainDensity": RainDensity.gentle.rawValue,
            "rainPace": RainPace.calm.rawValue,
            "rainSize": RainSize.medium.rawValue,
            "showRainStreaks": true,
            "showRainRipples": true,
            "showRainMist": true,
            "showRainCorner": true,
            "showRainShimmerSplash": true,
            "showRainFlowMist": true,
        ])

        self.isEnabled = defaults.bool(forKey: "isEnabled")
        self.weatherMode = WeatherMode(rawValue: defaults.string(forKey: "weatherMode") ?? "") ?? .snow
        self.displayMode = DisplayMode(rawValue: defaults.string(forKey: "displayMode") ?? "") ?? .fullScreen
        self.colorTone = ColorTone(rawValue: defaults.string(forKey: "colorTone") ?? "") ?? .iceBlue
        self.layerDepth = OverlayLayerDepth(rawValue: defaults.string(forKey: "layerDepth") ?? "") ?? .foreground
        self.bottomSnowStyle = BottomSnowStyle(rawValue: defaults.string(forKey: "bottomSnowStyle") ?? "") ?? .classicMist
        self.enableWindowSnow = defaults.bool(forKey: "enableWindowSnow")
        self.windowSnowSize = WindowSnowSize(rawValue: defaults.string(forKey: "windowSnowSize") ?? "") ?? .tiny
        self.enableCursorWind = defaults.bool(forKey: "enableCursorWind")
        let rawHoliday = defaults.string(forKey: "holidayIconMode") ?? ""
        if rawHoliday == "christmasColor" {
            self.holidayIconMode = .christmas
            self.holidayMenuBarStyle = .color
        } else if rawHoliday == "christmasMono" {
            self.holidayIconMode = .christmas
            self.holidayMenuBarStyle = .monochrome
        } else {
            self.holidayIconMode = HolidayIconMode(rawValue: rawHoliday) ?? .auto
            self.holidayMenuBarStyle = HolidayMenuBarStyle(rawValue: defaults.string(forKey: "holidayMenuBarStyle") ?? "") ?? .color
        }
        self.panelTheme = PanelTheme(rawValue: defaults.string(forKey: "panelTheme") ?? "") ?? .light
        self.enableKeySound = defaults.bool(forKey: "enableKeySound")
        self.enableSpeakerGlow = defaults.bool(forKey: "enableSpeakerGlow")
        self.panelAlwaysOnTop = defaults.bool(forKey: "panelAlwaysOnTop")
        self.density = DensityPreset(rawValue: defaults.string(forKey: "density") ?? "") ?? .refined
        self.snowSpeed = SnowSpeed(rawValue: defaults.string(forKey: "snowSpeed") ?? "") ?? .natural
        self.crystalFrequency = CrystalFrequency(rawValue: defaults.string(forKey: "crystalFrequency") ?? "") ?? .medium
        self.showFineSnow = defaults.bool(forKey: "showFineSnow")
        self.showHeroCrystals = defaults.bool(forKey: "showHeroCrystals")
        self.showBottomMist = defaults.bool(forKey: "showBottomMist")
        self.showCornerHaze = defaults.bool(forKey: "showCornerHaze")
        self.showCornerSparkle = defaults.bool(forKey: "showCornerSparkle")
        self.showLivingSnow = defaults.bool(forKey: "showLivingSnow")
        self.showSnowStars = defaults.bool(forKey: "showSnowStars")
        self.driftThickness = DriftThickness(rawValue: defaults.string(forKey: "driftThickness") ?? "") ?? .medium
        self.rainDensity = RainDensity(rawValue: defaults.string(forKey: "rainDensity") ?? "") ?? .gentle
        self.rainPace = RainPace(rawValue: defaults.string(forKey: "rainPace") ?? "") ?? .calm
        self.rainSize = RainSize(rawValue: defaults.string(forKey: "rainSize") ?? "") ?? .medium
        self.showRainStreaks = defaults.bool(forKey: "showRainStreaks")
        self.showRainRipples = defaults.bool(forKey: "showRainRipples")
        self.showRainMist = defaults.bool(forKey: "showRainMist")
        self.showRainCorner = defaults.bool(forKey: "showRainCorner")
        self.showRainShimmerSplash = defaults.bool(forKey: "showRainShimmerSplash")
        self.showRainFlowMist = defaults.bool(forKey: "showRainFlowMist")
    }

    func notify() {
        NotificationCenter.default.post(name: Self.didChangeNotification, object: nil)
    }

    func rerollSnowShapes() {
        NotificationCenter.default.post(name: Self.didRerollSnowShapesNotification, object: nil)
    }

    func resetHardwarePanelPosition() {
        NotificationCenter.default.post(name: Self.didRequestResetHardwarePositionNotification, object: nil)
    }
}
