import AppKit

/// Manages one transparent, click-through overlay NSPanel per connected display,
/// supporting both Foreground (floating above windows & macOS Full-Screen Spaces)
/// and Behind-Windows (desktop wallpaper layer) depth modes, plus permission-free
/// window-top snow accumulation, shake-to-shed physics, and cursor wind interaction.
final class OverlayWindowController {
    private var windows: [NSPanel] = []
    private var snowViews: [SnowOverlayView] = []
    private var rainViews: [RainOverlayView] = []
    private var interactionViews: [DesktopInteractionView] = []

    private let windowTracker = WindowTracker()
    private let cursorWindMonitor = CursorWindMonitor()
    private var lastAppliedLayerDepth: OverlayLayerDepth?

    init() {
        windowTracker.onUpdate = { [weak self] tracked, events, dt in
            self?.interactionViews.forEach { $0.applyWindowUpdate(windows: tracked, events: events, dt: dt) }
        }
        cursorWindMonitor.onCursorWind = { [weak self] pt, delta in
            self?.interactionViews.forEach { $0.handleCursorWind(globalPoint: pt, delta: delta) }
        }

        rebuildWindows()
        windowTracker.updateActiveState()
        cursorWindMonitor.updateActiveState()

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleScreenChange),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleStateChange),
            name: AppState.didChangeNotification,
            object: nil
        )
        DistributedNotificationCenter.default().addObserver(
            self,
            selector: #selector(handleAppearanceChange),
            name: Notification.Name("AppleInterfaceThemeChangedNotification"),
            object: nil
        )
        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(handleSpaceChange),
            name: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil
        )
    }

    deinit {
        windowTracker.stop()
        cursorWindMonitor.stop()
        NotificationCenter.default.removeObserver(self)
        DistributedNotificationCenter.default().removeObserver(self)
        NSWorkspace.shared.notificationCenter.removeObserver(self)
    }

    func rebuildWindows() {
        for w in windows {
            w.orderOut(nil)
            w.close()
        }
        windows.removeAll()
        snowViews.removeAll()
        rainViews.removeAll()
        interactionViews.removeAll()

        for screen in NSScreen.screens {
            let frame = screen.frame
            // IMPORTANT: pass screen: nil when using global screen.frame so AppKit does NOT double-add screen.frame.origin!
            let panel = NSPanel(
                contentRect: frame,
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false,
                screen: nil
            )
            panel.setFrame(frame, display: false)
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.hasShadow = false
            panel.ignoresMouseEvents = true
            panel.hidesOnDeactivate = false
            panel.isFloatingPanel = true
            panel.canBecomeVisibleWithoutLogin = true
            panel.isReleasedWhenClosed = false

            let container = NSView(frame: NSRect(origin: .zero, size: frame.size))
            let containerLayer = CALayer()
            containerLayer.backgroundColor = NSColor.clear.cgColor
            container.layer = containerLayer
            container.wantsLayer = true

            let snowView = SnowOverlayView(frame: container.bounds)
            snowView.autoresizingMask = [.width, .height]

            let rainView = RainOverlayView(frame: container.bounds)
            rainView.autoresizingMask = [.width, .height]

            let interactionView = DesktopInteractionView(frame: container.bounds, screenFrame: frame)
            interactionView.autoresizingMask = [.width, .height]

            container.addSubview(snowView)
            container.addSubview(rainView)
            container.addSubview(interactionView)

            panel.contentView = container
            applyLayerDepth(to: panel)

            windows.append(panel)
            snowViews.append(snowView)
            rainViews.append(rainView)
            interactionViews.append(interactionView)
        }
        lastAppliedLayerDepth = AppState.shared.layerDepth
    }

    private func applyLayerDepth(to panel: NSPanel) {
        switch AppState.shared.layerDepth {
        case .foreground:
            // Level 25 (.statusBar) floats above normal AND macOS Full-Screen Space windows,
            // while remaining below NSPopover (.popUpMenu = 101) so our control panel stays on top.
            panel.level = .statusBar
            panel.collectionBehavior = [
                .canJoinAllSpaces,
                .stationary,
                .ignoresCycle,
                .fullScreenAuxiliary,
            ]
            panel.orderFrontRegardless()

        case .behindWindows:
            // Sits softly right above the desktop wallpaper behind all normal application windows
            let desktopOverlayLevel = Int(CGWindowLevelForKey(.desktopWindow)) + 1
            panel.level = NSWindow.Level(rawValue: desktopOverlayLevel)
            panel.collectionBehavior = [
                .canJoinAllSpaces,
                .stationary,
                .ignoresCycle,
            ]
            panel.orderFrontRegardless()
        }
    }

    @objc private func handleScreenChange() {
        rebuildWindows()
        windowTracker.updateActiveState()
    }

    @objc private func handleSpaceChange() {
        windows.forEach { applyLayerDepth(to: $0) }
        lastAppliedLayerDepth = AppState.shared.layerDepth
    }

    @objc private func handleStateChange() {
        let currentDepth = AppState.shared.layerDepth
        if lastAppliedLayerDepth != currentDepth {
            windows.forEach { applyLayerDepth(to: $0) }
            lastAppliedLayerDepth = currentDepth
        }
        snowViews.forEach { $0.handleStateChanged() }
        rainViews.forEach { $0.handleStateChanged() }
        interactionViews.forEach { $0.handleStateChanged() }
        windowTracker.updateActiveState()
        cursorWindMonitor.updateActiveState()
    }

    @objc private func handleAppearanceChange() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            self?.snowViews.forEach { $0.handleAppearanceChanged() }
            self?.rainViews.forEach { $0.handleAppearanceChanged() }
            self?.interactionViews.forEach { $0.handleStateChanged() }
        }
    }
}
