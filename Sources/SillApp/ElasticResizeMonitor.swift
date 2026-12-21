import AppKit
import ApplicationServices
import SillCore

/// Monitors mouse-driven window move/resize gestures and applies coupled neighbor resizing
/// via `CoupledResizeEngine` when Elastic Resize mode is enabled.
/// Performs zero AX work when the mouse button is not pressed.
@MainActor
public final class ElasticResizeMonitor {
    private let windowController: AccessibilityWindowController
    private var timer: Timer?
    private var isActive = false
    private var windowGap: Double = 0

    private var wasMouseDown = false
    private var trackedElement: AXUIElement?
    private var lastFrame: Rect?
    private var isApplyingAdjustments = false

    public init(windowController: AccessibilityWindowController) {
        self.windowController = windowController
    }

    public func update(enabled: Bool, windowGap: Double) {
        self.windowGap = windowGap
        if enabled {
            startIfNeeded()
        } else {
            stop()
        }
    }

    public func stop() {
        timer?.invalidate()
        timer = nil
        isActive = false
        resetTracking()
    }

    private func startIfNeeded() {
        guard !isActive else { return }
        isActive = true
        timer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.tick()
            }
        }
    }

    private func tick() {
        guard !isApplyingAdjustments else { return }
        let isMouseDown = (NSEvent.pressedMouseButtons & 1) != 0

        if !isMouseDown {
            if wasMouseDown {
                // One final pass on mouse-up to settle final frame cleanly
                processActiveWindowDelta()
                resetTracking()
            }
            wasMouseDown = false
            return
        }

        wasMouseDown = true
        processActiveWindowDelta()
    }

    private func processActiveWindowDelta() {
        guard let (element, currentFrame) = windowController.focusedWindowElementAndFrame() else {
            return
        }

        if let tracked = trackedElement, CFEqual(tracked, element), let prev = lastFrame {
            if prev != currentFrame {
                isApplyingAdjustments = true
                windowController.applyCoupledResize(
                    activeElement: element,
                    previousFrame: prev,
                    newFrame: currentFrame,
                    windowGap: windowGap
                )
                isApplyingAdjustments = false
                lastFrame = currentFrame
            }
        } else {
            trackedElement = element
            lastFrame = currentFrame
        }
    }

    private func resetTracking() {
        trackedElement = nil
        lastFrame = nil
    }
}
