import AppKit
import QuartzCore

/// Passive, click-through global cursor motion monitor for gentle wind-breeze particle interaction.
/// Uses NSEvent.addGlobalMonitorForEvents(matching: .mouseMoved) — requires zero Accessibility permissions.
final class CursorWindMonitor {
    private var globalMonitor: Any?
    private var localMonitor: Any?
    private var lastPoint: CGPoint?
    private var lastEmitTime: CFTimeInterval = 0

    /// Called with global AppKit cursor coordinate and delta vector (dx, dy) when moving smoothly.
    var onCursorWind: ((CGPoint, CGVector) -> Void)?

    deinit {
        stop()
    }

    func updateActiveState() {
        let state = AppState.shared
        if state.isEnabled && state.enableCursorWind {
            startIfNeeded()
        } else {
            stop()
        }
    }

    private func startIfNeeded() {
        guard globalMonitor == nil else { return }

        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged]) { [weak self] _ in
            self?.handlePointerSample()
        }
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged]) { [weak self] event in
            self?.handlePointerSample()
            return event
        }
    }

    func stop() {
        if let gm = globalMonitor {
            NSEvent.removeMonitor(gm)
            globalMonitor = nil
        }
        if let lm = localMonitor {
            NSEvent.removeMonitor(lm)
            localMonitor = nil
        }
        lastPoint = nil
    }

    private func handlePointerSample() {
        let now = CACurrentMediaTime()
        guard now - lastEmitTime >= 0.038 else { return }

        let pt = NSEvent.mouseLocation
        defer { lastPoint = pt }

        guard let prev = lastPoint else { return }
        let dx = pt.x - prev.x
        let dy = pt.y - prev.y
        let dist = hypot(dx, dy)

        // Ignore micro jitter and huge monitor jumps
        guard dist >= 10.0 && dist <= 320.0 else { return }
        lastEmitTime = now
        onCursorWind?(pt, CGVector(dx: dx, dy: dy))
    }
}
