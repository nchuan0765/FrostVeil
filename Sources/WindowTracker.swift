import AppKit
import CoreGraphics
import QuartzCore

struct TrackedWindowInfo {
    let id: CGWindowID
    /// Global AppKit screen coordinates (bottom-left origin, +Y upward)
    let frame: CGRect
    /// Largest uncovered horizontal span along the window's top edge (global AppKit X)
    let visibleTopSpan: ClosedRange<CGFloat>
    let isFrontmost: Bool
}

enum WindowPhysicsEvent {
    case shaken(id: CGWindowID, frame: CGRect, velocityX: CGFloat, velocityY: CGFloat, isHard: Bool)
    case closed(id: CGWindowID, lastFrame: CGRect)
}

/// Multi-window permission-free tracker with:
/// - Tracks all visible non-maximized desktop windows across screens (up to 6 windows)
/// - Full-Screen Space guard (prevents Desktop Space windows from bleeding onto macOS Full-Screen apps)
/// - Same-PID ghost helper suppression (filters smaller background Electron helper windows behind a main window)
/// - 60 Hz drag lock-on during window drag/shake, idling smoothly at 2.5 Hz
final class WindowTracker {
    private struct Sample {
        var frame: CGRect
        var lastSampleTime: CFTimeInterval
        var lastMoveTime: CFTimeInterval
        var cumulativeMove: CGFloat
        var lastDxSign: CGFloat
        var reversals: Int
        var lastShedTime: CFTimeInterval
    }

    private var timer: Timer?
    private var fastDragTimer: Timer?
    private var dragEventMonitor: Any?
    private var samples: [CGWindowID: Sample] = [:]
    private var lastContextSwitchTime: CFTimeInterval = 0
    private var lastActivityTime: CFTimeInterval = 0
    private var lastPollTime: CFTimeInterval = 0
    private var isPolling: Bool = false
    private let pollQueue = DispatchQueue(label: "com.local.FrostVeil.windowTracker", qos: .userInteractive)
    private let myPID = ProcessInfo.processInfo.processIdentifier

    private let excludedOwners: Set<String> = [
        "FrostVeil",
        "Window Server",
        "WindowServer",
        "Dock",
        "Control Center",
        "Notification Center",
        "Spotlight",
        "Wallpaper",
        "SystemUIServer",
        "ScreenSaverEngine",
    ]

    var onUpdate: (([TrackedWindowInfo], [WindowPhysicsEvent], CFTimeInterval) -> Void)?

    init() {
        let ws = NSWorkspace.shared.notificationCenter
        ws.addObserver(
            self,
            selector: #selector(handleContextSwitch),
            name: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil
        )
        ws.addObserver(
            self,
            selector: #selector(handleContextSwitch),
            name: NSWorkspace.didActivateApplicationNotification,
            object: nil
        )
    }

    deinit {
        stop()
        NSWorkspace.shared.notificationCenter.removeObserver(self)
    }

    func updateActiveState() {
        let state = AppState.shared
        let shouldRun = state.isEnabled && state.enableWindowSnow && state.layerDepth == .foreground
        if shouldRun {
            startIfNeeded()
        } else {
            stop()
            onUpdate?([], [], 0.016)
        }
    }

    private func startIfNeeded() {
        guard timer == nil else { return }
        // Sleepy 0.35s idle timer (~0.0% CPU when not dragging windows)
        let t = Timer(timeInterval: 0.35, repeats: true) { [weak self] _ in
            self?.tick(isFastDrag: false)
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t

        // Instant high-frequency lock-on (120Hz) ONLY while mouse is actively dragging a window!
        if dragEventMonitor == nil {
            dragEventMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .leftMouseDragged, .leftMouseUp]) { [weak self] event in
                guard let self else { return }
                switch event.type {
                case .leftMouseDown, .leftMouseDragged:
                    self.startFastDragTracking()
                case .leftMouseUp:
                    self.lastActivityTime = CACurrentMediaTime()
                default:
                    break
                }
            }
        }

        lastPollTime = CACurrentMediaTime()
        pollWindows(dt: 0.016)
    }

    private func startFastDragTracking() {
        guard fastDragTimer == nil, timer != nil else { return }
        let ft = Timer(timeInterval: 1.0 / 120.0, repeats: true) { [weak self] _ in
            self?.tick(isFastDrag: true)
        }
        RunLoop.main.add(ft, forMode: .common)
        fastDragTimer = ft
        tick(isFastDrag: true)
    }

    private func stopFastDragTracking() {
        fastDragTimer?.invalidate()
        fastDragTimer = nil
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        stopFastDragTracking()
        if let mon = dragEventMonitor {
            NSEvent.removeMonitor(mon)
            dragEventMonitor = nil
        }
        isPolling = false
        pollQueue.async { [weak self] in
            self?.samples.removeAll()
        }
    }

    @objc private func handleContextSwitch() {
        lastContextSwitchTime = CACurrentMediaTime()
        lastActivityTime = lastContextSwitchTime
        pollWindows(dt: 0.016)
    }

    private func tick(isFastDrag: Bool) {
        let now = CACurrentMediaTime()
        let mouseDragging = (NSEvent.pressedMouseButtons & 1) != 0
        let recentlyMoved = (now - lastActivityTime) < 0.65

        if isFastDrag && !mouseDragging && !recentlyMoved {
            stopFastDragTracking()
            return
        }

        let minInterval: CFTimeInterval
        if mouseDragging {
            minInterval = 0.008 // ~120Hz ultra-tight tracking during active window drag (zero lag/gap!)
        } else if recentlyMoved {
            minInterval = 0.025
        } else {
            minInterval = 0.34
        }

        let dt = now - lastPollTime
        guard dt >= minInterval else { return }
        lastPollTime = now
        pollWindows(dt: min(0.45, max(0.008, dt)))
    }

    private func primaryScreenHeight(from screenFrames: [CGRect]) -> CGFloat {
        if let primary = screenFrames.first(where: { $0.origin == .zero }) {
            return primary.height
        }
        return screenFrames.first?.height ?? 1080
    }

    private func pollWindows(dt: CFTimeInterval) {
        guard !isPolling else { return }
        isPolling = true

        let screenFrames = NSScreen.screens.map { $0.frame }
        let primaryH = primaryScreenHeight(from: screenFrames)
        let contextSwitchTime = lastContextSwitchTime

        pollQueue.async { [weak self] in
            guard let self else { return }
            let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
            guard let rawList = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else {
                DispatchQueue.main.async { self.isPolling = false }
                return
            }

            let now = CACurrentMediaTime()
            var detectedActivity = false
            var seenLargePIDs: Set<pid_t> = []
            var occludingRects: [CGRect] = []
            var tracked: [TrackedWindowInfo] = []
            var currentIDs: Set<CGWindowID> = []
            var events: [WindowPhysicsEvent] = []

            for dict in rawList {
                guard let layer = dict[kCGWindowLayer as String] as? Int, layer == 0 else { continue }
                guard let pid = dict[kCGWindowOwnerPID as String] as? pid_t, pid != self.myPID else { continue }
                if let owner = dict[kCGWindowOwnerName as String] as? String, self.excludedOwners.contains(owner) {
                    continue
                }
                if let alpha = dict[kCGWindowAlpha as String] as? Double, alpha < 0.85 {
                    continue
                }
                guard let winNum = dict[kCGWindowNumber as String] as? UInt32 else { continue }
                guard let boundsDict = dict[kCGWindowBounds as String] as? NSDictionary,
                      let cgRect = CGRect(dictionaryRepresentation: boundsDict) else {
                    continue
                }

                guard cgRect.width >= 240, cgRect.height >= 140 else { continue }

                let appKitRect = CGRect(
                    x: cgRect.origin.x,
                    y: primaryH - (cgRect.origin.y + cgRect.height),
                    width: cgRect.width,
                    height: cgRect.height
                )

                defer { occludingRects.append(appKitRect) }

                let isLikelyGhostHelper = seenLargePIDs.contains(pid) && cgRect.width <= 640 && cgRect.height <= 540
                if cgRect.width >= 700 || cgRect.height >= 550 {
                    seenLargePIDs.insert(pid)
                }
                if isLikelyGhostHelper { continue }

                let topCenter = CGPoint(x: appKitRect.midX, y: appKitRect.maxY - 4)
                guard let hostFrame = screenFrames.first(where: { $0.contains(topCenter) }) else {
                    continue
                }

                let headroom = hostFrame.maxY - appKitRect.maxY
                guard headroom >= 44 else { continue }

                let insetMinX = appKitRect.minX + 8
                let insetMaxX = appKitRect.maxX - 8
                guard insetMaxX > insetMinX + 100 else { continue }

                if let span = self.largestUncoveredSpan(
                    minX: insetMinX,
                    maxX: insetMaxX,
                    topY: appKitRect.maxY,
                    occluders: occludingRects
                ), (span.upperBound - span.lowerBound) >= 110 {
                    let winID = CGWindowID(winNum)
                    currentIDs.insert(winID)

                    if var prev = self.samples[winID] {
                        let dx = appKitRect.origin.x - prev.frame.origin.x
                        let dy = appKitRect.origin.y - prev.frame.origin.y
                        let dw = abs(appKitRect.width - prev.frame.width)
                        let dh = abs(appKitRect.height - prev.frame.height)
                        let isResizing = (dw > 4.0 || dh > 4.0)
                        let dist = hypot(dx, dy)
                        let sampleDt = max(0.016, now - prev.lastSampleTime)
                        let speed = dist / CGFloat(sampleDt)

                        if dist > 1.0 || isResizing {
                            detectedActivity = true
                        }

                        if dist > 1.0 && !isResizing {
                            if now - prev.lastMoveTime > 0.42 {
                                prev.cumulativeMove = 0
                                prev.reversals = 0
                                prev.lastDxSign = 0
                            }
                            prev.cumulativeMove += dist
                            let sign: CGFloat = dx > 1.5 ? 1 : (dx < -1.5 ? -1 : 0)
                            if sign != 0 && prev.lastDxSign != 0 && sign != prev.lastDxSign {
                                prev.reversals += 1
                            }
                            if sign != 0 {
                                prev.lastDxSign = sign
                            }
                            prev.lastMoveTime = now

                            let cooldownPassed = (now - prev.lastShedTime) > 0.26
                            let isFastSwipe = speed >= 980.0 && dist >= 10.0
                            let isShaken = (prev.reversals >= 1 && prev.cumulativeMove >= 34.0) || prev.cumulativeMove >= 96.0
                            let isHard = speed >= 2100.0 || (prev.reversals >= 2 && prev.cumulativeMove >= 110.0)

                            if cooldownPassed && (isFastSwipe || isShaken) {
                                prev.lastShedTime = now
                                prev.cumulativeMove = 0
                                prev.reversals = 0
                                let vx = max(-600, min(600, dx / CGFloat(sampleDt) * 0.35))
                                let vy = max(-300, min(300, dy / CGFloat(sampleDt) * 0.25))
                                events.append(.shaken(
                                    id: winID,
                                    frame: appKitRect,
                                    velocityX: vx,
                                    velocityY: vy,
                                    isHard: isHard
                                ))
                            }
                        }

                        prev.frame = appKitRect
                        prev.lastSampleTime = now
                        self.samples[winID] = prev
                    } else {
                        self.samples[winID] = Sample(
                            frame: appKitRect,
                            lastSampleTime: now,
                            lastMoveTime: now,
                            cumulativeMove: 0,
                            lastDxSign: 0,
                            reversals: 0,
                            lastShedTime: 0
                        )
                    }

                    tracked.append(TrackedWindowInfo(
                        id: winID,
                        frame: appKitRect,
                        visibleTopSpan: span,
                        isFrontmost: tracked.isEmpty
                    ))

                    if tracked.count >= 6 { break }
                }
            }

            let allowCloseShed = (now - contextSwitchTime) > 0.65
            let vanishedIDs = Set(self.samples.keys).subtracting(currentIDs)
            for id in vanishedIDs {
                if let old = self.samples.removeValue(forKey: id), allowCloseShed {
                    events.append(.closed(id: id, lastFrame: old.frame))
                }
            }

            DispatchQueue.main.async {
                self.isPolling = false
                if detectedActivity {
                    self.lastActivityTime = now
                }
                guard self.timer != nil else { return }
                self.onUpdate?(tracked, events, dt)
            }
        }
    }

    private func largestUncoveredSpan(
        minX: CGFloat,
        maxX: CGFloat,
        topY: CGFloat,
        occluders: [CGRect]
    ) -> ClosedRange<CGFloat>? {
        var spans: [ClosedRange<CGFloat>] = [minX...maxX]
        let bandMinY = topY - 12
        let bandMaxY = topY + 20

        for occ in occluders {
            if occ.maxY < bandMinY || occ.minY > bandMaxY { continue }
            let cutMin = occ.minX - 4
            let cutMax = occ.maxX + 4
            if cutMax <= minX || cutMin >= maxX { continue }

            var next: [ClosedRange<CGFloat>] = []
            for s in spans {
                if cutMax <= s.lowerBound || cutMin >= s.upperBound {
                    next.append(s)
                } else {
                    if cutMin > s.lowerBound {
                        next.append(s.lowerBound...cutMin)
                    }
                    if cutMax < s.upperBound {
                        next.append(cutMax...s.upperBound)
                    }
                }
            }
            spans = next
            if spans.isEmpty { return nil }
        }

        return spans.max(by: { ($0.upperBound - $0.lowerBound) < ($1.upperBound - $1.lowerBound) })
    }
}
