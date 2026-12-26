import AppKit
import SwiftUI

/// Borderless, transparent, draggable floating panel for the V5 raytraced hardware instrument.
/// Eliminates the mismatched macOS NSPopover arrow and allows freely dragging the unit onto any desk corner.
private final class HardwareFloatingPanel: NSPanel {
    var onEscape: (() -> Void)?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .leftMouseDown && !AppState.shared.panelAlwaysOnTop {
            orderFrontRegardless()
        }
        super.sendEvent(event)
    }

    override func cancelOperation(_ sender: Any?) {
        onEscape?()
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private struct StatusIconCacheKey: Equatable {
        let weather: WeatherMode
        let isEnabled: Bool
        let holiday: ResolvedHoliday
        let menuBarStyle: HolidayMenuBarStyle
        let isDarkBar: Bool
    }

    private var statusItem: NSStatusItem!
    private var hardwarePanel: HardwareFloatingPanel!
    private var overlayController: OverlayWindowController!
    private var eventMonitor: Any?
    private var appearanceObservation: NSKeyValueObservation?
    private var holidayRefreshTimer: Timer?
    private var saveDeskOriginWorkItem: DispatchWorkItem?
    private var lastStatusIconKey: StatusIconCacheKey?
    private var lastStatusTooltip: String?
    private var lastSyncedAppHoliday: ResolvedHoliday?

    private var isProgrammaticMove: Bool = false
    private var lastAnchoredOrigin: NSPoint?

    private let deskXKey = "hardwarePanelDeskX"
    private let deskYKey = "hardwarePanelDeskY"
    private let deskPinnedKey = "hardwarePanelPinnedOnDesk"

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        overlayController = OverlayWindowController()
        restoreDeskPinState()
        setupHardwarePanel()
        setupStatusItem()

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(refreshStatusIcon),
            name: AppState.didChangeNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleResetHardwarePosition),
            name: AppState.didRequestResetHardwarePositionNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleHardwarePanelDidMove),
            name: NSWindow.didMoveNotification,
            object: hardwarePanel
        )
        DistributedNotificationCenter.default().addObserver(
            self,
            selector: #selector(refreshStatusIcon),
            name: Notification.Name("AppleInterfaceThemeChangedNotification"),
            object: nil
        )

        // Automatically check every 30 minutes so holiday accents cleanly expire right after midnight!
        let timer = Timer(timeInterval: 1800, repeats: true) { [weak self] _ in
            self?.refreshStatusIcon()
        }
        RunLoop.main.add(timer, forMode: .common)
        holidayRefreshTimer = timer
    }

    deinit {
        holidayRefreshTimer?.invalidate()
        appearanceObservation?.invalidate()
        stopOutsideClickMonitor()
    }

    // MARK: - Setup Hardware Floating Panel

    private func restoreDeskPinState() {
        let pinned = UserDefaults.standard.bool(forKey: deskPinnedKey)
        AppState.shared.isHardwarePinnedOnDesk = pinned
    }

    private func setupHardwarePanel() {
        let size = V5InstrumentFrontView.size(for: AppState.shared.panelTheme)
        let panel = HardwareFloatingPanel(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        // Keep false so AppKit never hijacks SwiftUI DragGestures on faders, rotary dial, or pushable tab sliders!
        panel.isMovableByWindowBackground = false
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.onEscape = { [weak self] in
            self?.closeHardwarePanel()
        }

        let rootView = PopoverContentView(state: AppState.shared, mixer: AudioMixer.shared)
        let hosting = NSHostingView(rootView: rootView)
        hosting.frame = NSRect(origin: .zero, size: size)
        panel.contentView = hosting
        hardwarePanel = panel
        syncHardwarePanelWindowLevel()
        syncHardwarePanelAppearance()
    }

    private func syncHardwarePanelWindowLevel() {
        guard let panel = hardwarePanel else { return }
        if AppState.shared.panelAlwaysOnTop {
            panel.isFloatingPanel = true
            // Level 27: strictly above .statusBar (25) snow/rain overlay while polite below system menus
            panel.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 2)
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        } else {
            panel.isFloatingPanel = false
            // Normal desktop window level: other apps naturally cover FrostVeil when focused
            panel.level = .normal
            panel.collectionBehavior = [.canJoinAllSpaces]
        }
    }

    /// Returns true if any other app's normal window above our panel currently overlaps its frame.
    private func isHardwarePanelOccludedByOtherWindow() -> Bool {
        guard let panel = hardwarePanel, panel.isVisible else { return false }
        let primaryH = NSScreen.screens.first(where: { $0.frame.origin == .zero })?.frame.height
            ?? NSScreen.screens.first?.frame.height ?? 1080
        let panelFrame = panel.frame
        let myPID = ProcessInfo.processInfo.processIdentifier
        let options: CGWindowListOption = [.optionOnScreenAboveWindow, .excludeDesktopElements]
        guard let list = CGWindowListCopyWindowInfo(options, CGWindowID(panel.windowNumber)) as? [[String: Any]] else {
            return false
        }
        for dict in list {
            guard let layer = dict[kCGWindowLayer as String] as? Int, layer == 0 else { continue }
            guard let pid = dict[kCGWindowOwnerPID as String] as? pid_t, pid != myPID else { continue }
            if let alpha = dict[kCGWindowAlpha as String] as? Double, alpha < 0.2 { continue }
            guard let boundsDict = dict[kCGWindowBounds as String] as? NSDictionary,
                  let cgRect = CGRect(dictionaryRepresentation: boundsDict) else { continue }
            let appKitRect = CGRect(
                x: cgRect.origin.x,
                y: primaryH - (cgRect.origin.y + cgRect.height),
                width: cgRect.width,
                height: cgRect.height
            )
            if appKitRect.intersects(panelFrame.insetBy(dx: 8, dy: 8)) {
                return true
            }
        }
        return false
    }

    private func syncHardwarePanelAppearance() {
        let theme = AppState.shared.panelTheme
        let desiredName: NSAppearance.Name = (theme == .dark) ? .darkAqua : .aqua
        if hardwarePanel?.appearance?.name != desiredName {
            hardwarePanel?.appearance = NSAppearance(named: desiredName)
        }
        let targetSize = V5InstrumentFrontView.size(for: theme)
        if let panel = hardwarePanel, panel.frame.size != targetSize {
            var frame = panel.frame
            frame.size = targetSize
            isProgrammaticMove = true
            panel.setFrame(frame, display: true)
            isProgrammaticMove = false
        }
    }

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: 26)
        if let button = statusItem.button {
            button.imagePosition = .imageOnly
            button.imageScaling = .scaleNone
            button.action = #selector(toggleHardwarePanel(_:))
            button.target = self
            appearanceObservation = button.observe(\.effectiveAppearance, options: [.new]) { [weak self] btn, _ in
                let isDarkBar = btn.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                DispatchQueue.main.async {
                    guard let self, self.lastStatusIconKey?.isDarkBar != isDarkBar else { return }
                    self.refreshStatusIcon()
                }
            }
        }
        refreshStatusIcon()
    }

    // MARK: - Toggle / Show / Hide

    @objc private func toggleHardwarePanel(_ sender: AnyObject?) {
        if hardwarePanel.isVisible {
            if !AppState.shared.panelAlwaysOnTop && isHardwarePanelOccludedByOtherWindow() {
                hardwarePanel.orderFrontRegardless()
                hardwarePanel.makeKey()
            } else {
                closeHardwarePanel()
            }
        } else {
            showHardwarePanel()
        }
    }

    private func showHardwarePanel() {
        syncHardwarePanelWindowLevel()
        syncHardwarePanelAppearance()
        let origin = desiredHardwarePanelOrigin()
        var frame = hardwarePanel.frame
        frame.origin = origin
        isProgrammaticMove = true
        hardwarePanel.setFrame(frame, display: true)
        isProgrammaticMove = false

        hardwarePanel.alphaValue = 0.0
        AppState.shared.isHardwarePanelVisible = true
        hardwarePanel.orderFrontRegardless()
        hardwarePanel.makeKey()
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.14
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            hardwarePanel.animator().alphaValue = 1.0
        }

        if AppState.shared.isHardwarePinnedOnDesk {
            stopOutsideClickMonitor()
        } else {
            startOutsideClickMonitor()
        }
    }

    private func closeHardwarePanel() {
        guard hardwarePanel.isVisible else { return }
        AppState.shared.isHardwarePanelVisible = false
        hardwarePanel.orderOut(nil)
        NotificationCenter.default.post(name: AppState.didCloseFloatingPanelNotification, object: nil)
        stopOutsideClickMonitor()
    }

    private func desiredHardwarePanelOrigin() -> NSPoint {
        let size = hardwarePanel.frame.size
        if AppState.shared.isHardwarePinnedOnDesk,
           UserDefaults.standard.object(forKey: deskXKey) != nil,
           UserDefaults.standard.object(forKey: deskYKey) != nil {
            let saved = NSPoint(
                x: UserDefaults.standard.double(forKey: deskXKey),
                y: UserDefaults.standard.double(forKey: deskYKey)
            )
            return clampedOrigin(saved, size: size)
        }
        let anchor = menuBarAnchoredOrigin(size: size)
        lastAnchoredOrigin = anchor
        return anchor
    }

    private func menuBarAnchoredOrigin(size: NSSize) -> NSPoint {
        let screen = statusItem.button?.window?.screen ?? NSScreen.main ?? NSScreen.screens.first!
        let vis = screen.visibleFrame
        let gap: CGFloat = 8.0

        if let button = statusItem.button, let btnWin = button.window {
            let btnRect = btnWin.convertToScreen(button.convert(button.bounds, to: nil))
            let x = round(btnRect.midX - size.width * 0.5)
            let y = round(btnRect.minY - gap - size.height)
            return clampedOrigin(NSPoint(x: x, y: y), size: size, in: vis)
        }

        return NSPoint(
            x: round(vis.maxX - size.width - 18),
            y: round(vis.maxY - size.height - gap)
        )
    }

    private func clampedOrigin(_ pt: NSPoint, size: NSSize, in preferredVisible: NSRect? = nil) -> NSPoint {
        let screen = preferredVisible
            ?? NSScreen.screens.first(where: { $0.frame.contains(NSPoint(x: pt.x + size.width * 0.5, y: pt.y + size.height * 0.5)) })?.visibleFrame
            ?? NSScreen.main?.visibleFrame
            ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let pad: CGFloat = 10
        let x = min(max(pt.x, screen.minX + pad), screen.maxX - size.width - pad)
        let y = min(max(pt.y, screen.minY + pad), screen.maxY - size.height - 6)
        return NSPoint(x: round(x), y: round(y))
    }

    // MARK: - Dragging & Desk Pinning

    @objc private func handleHardwarePanelDidMove() {
        guard !isProgrammaticMove, hardwarePanel.isVisible else { return }
        let cur = hardwarePanel.frame.origin

        if !AppState.shared.isHardwarePinnedOnDesk {
            if let anchor = lastAnchoredOrigin {
                let dist = hypot(cur.x - anchor.x, cur.y - anchor.y)
                if dist > 12 {
                    AppState.shared.isHardwarePinnedOnDesk = true
                    UserDefaults.standard.set(true, forKey: deskPinnedKey)
                    stopOutsideClickMonitor()
                }
            }
        }

        if AppState.shared.isHardwarePinnedOnDesk {
            saveDeskOriginWorkItem?.cancel()
            let xKey = deskXKey
            let yKey = deskYKey
            let pt = cur
            let work = DispatchWorkItem {
                UserDefaults.standard.set(Double(pt.x), forKey: xKey)
                UserDefaults.standard.set(Double(pt.y), forKey: yKey)
            }
            saveDeskOriginWorkItem = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: work)
        }
    }

    @objc private func handleResetHardwarePosition() {
        AppState.shared.isHardwarePinnedOnDesk = false
        UserDefaults.standard.set(false, forKey: deskPinnedKey)
        UserDefaults.standard.removeObject(forKey: deskXKey)
        UserDefaults.standard.removeObject(forKey: deskYKey)

        guard hardwarePanel.isVisible else { return }
        let anchor = menuBarAnchoredOrigin(size: hardwarePanel.frame.size)
        lastAnchoredOrigin = anchor
        var frame = hardwarePanel.frame
        frame.origin = anchor
        isProgrammaticMove = true
        hardwarePanel.setFrame(frame, display: true, animate: true)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
            self?.isProgrammaticMove = false
        }
        startOutsideClickMonitor()
    }

    // MARK: - Outside Click Monitor

    private func startOutsideClickMonitor() {
        stopOutsideClickMonitor()
        eventMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            guard let self else { return }
            if self.hardwarePanel.isVisible && !AppState.shared.isHardwarePinnedOnDesk {
                self.closeHardwarePanel()
            }
        }
    }

    private func stopOutsideClickMonitor() {
        if let monitor = eventMonitor {
            NSEvent.removeMonitor(monitor)
            eventMonitor = nil
        }
    }

    // MARK: - Status Bar Refresh

    @objc private func refreshStatusIcon() {
        guard let button = statusItem?.button else { return }
        let state = AppState.shared
        let mixer = AudioMixer.shared

        syncHardwarePanelWindowLevel()
        syncHardwarePanelAppearance()
        let isDarkBar = button.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let holiday = HolidayIconRenderer.resolveHoliday(mode: state.holidayIconMode)
        let cacheKey = StatusIconCacheKey(
            weather: state.weatherMode,
            isEnabled: state.isEnabled,
            holiday: holiday,
            menuBarStyle: state.holidayMenuBarStyle,
            isDarkBar: isDarkBar
        )

        if cacheKey != lastStatusIconKey {
            lastStatusIconKey = cacheKey
            let image = HolidayIconRenderer.renderMenuBarImage(
                weather: state.weatherMode,
                isEnabled: state.isEnabled,
                holiday: holiday,
                menuBarStyle: state.holidayMenuBarStyle,
                isDarkMenuBar: isDarkBar
            )
            button.image = image
            button.alphaValue = state.isEnabled ? 1.0 : 0.45
        }

        if holiday != lastSyncedAppHoliday {
            lastSyncedAppHoliday = holiday
            HolidayIconRenderer.syncApplicationIcon(for: holiday)
        }

        let weatherLabel = state.weatherMode.title
        let soundLabel = mixer.isAnyPlaying ? " · \(mixer.activeTrackIDs.count) 轨声景播放中" : ""
        let tip = "FrostVeil · \(weatherLabel)\(holiday.tooltipBadge)\(soundLabel)"
        if tip != lastStatusTooltip {
            lastStatusTooltip = tip
            button.toolTip = tip
        }
    }
}
