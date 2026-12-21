import AppKit
import ApplicationServices
import SillCore

/// Monitors mouse-driven window move/resize gestures for:
/// 1. Elastic Resize (coupled neighbor resizing while dragging edges).
/// 2. Swap Mode (dropping a dragged window onto another window swaps their grid slots).
/// Performs zero AX work when the mouse button is not pressed.
@MainActor
public final class ElasticResizeMonitor {
    private let windowController: AccessibilityWindowController
    private var timer: Timer?
    private var isRunning = false
    private var elasticResizeEnabled = false
    private var swapModeEnabled = false
    private var windowGap: Double = 0

    private var wasMouseDown = false
    private var trackedElement: AXUIElement?
    private var dragStartFrame: Rect?
    private var lastFrame: Rect?
    private var isApplyingAdjustments = false

    public init(windowController: AccessibilityWindowController) {
        self.windowController = windowController
    }

    public func update(elasticResize: Bool, swapMode: Bool, windowGap: Double) {
        self.elasticResizeEnabled = elasticResize
        self.swapModeEnabled = swapMode
        self.windowGap = windowGap
        if elasticResize || swapMode {
            startIfNeeded()
        } else {
            stop()
        }
    }

    public func stop() {
        timer?.invalidate()
        timer = nil
        isRunning = false
        resetTracking()
    }

    private func startIfNeeded() {
        guard !isRunning else { return }
        isRunning = true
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
                handleMouseUp()
                resetTracking()
            }
            wasMouseDown = false
            return
        }

        wasMouseDown = true
        handleMouseDrag()
    }

    private func handleMouseDrag() {
        guard let (element, currentFrame) = windowController.focusedWindowElementAndFrame() else {
            return
        }

        if let tracked = trackedElement, CFEqual(tracked, element), let prev = lastFrame {
            if prev != currentFrame {
                if elasticResizeEnabled && !swapModeEnabled {
                    isApplyingAdjustments = true
                    windowController.applyCoupledResize(
                        activeElement: element,
                        previousFrame: prev,
                        newFrame: currentFrame,
                        windowGap: windowGap
                    )
                    isApplyingAdjustments = false
                }
                lastFrame = currentFrame
            }
        } else {
            trackedElement = element
            dragStartFrame = currentFrame
            lastFrame = currentFrame
        }
    }

    private func handleMouseUp() {
        guard let element = trackedElement,
              let startFrame = dragStartFrame,
              let (currentElement, droppedFrame) = windowController.focusedWindowElementAndFrame(),
              CFEqual(element, currentElement)
        else {
            return
        }

        if swapModeEnabled {
            let movedDistance = hypot(droppedFrame.x - startFrame.x, droppedFrame.y - startFrame.y)
            let sizeChanged = abs(droppedFrame.width - startFrame.width) > 4
                || abs(droppedFrame.height - startFrame.height) > 4

            if movedDistance > 12 && !sizeChanged {
                isApplyingAdjustments = true
                _ = windowController.applySwapOnDrop(
                    activeElement: element,
                    originalFrame: startFrame,
                    droppedFrame: droppedFrame
                )
                isApplyingAdjustments = false
                return
            }
        }

        if elasticResizeEnabled, let prev = lastFrame, prev != droppedFrame {
            isApplyingAdjustments = true
            windowController.applyCoupledResize(
                activeElement: element,
                previousFrame: prev,
                newFrame: droppedFrame,
                windowGap: windowGap
            )
            isApplyingAdjustments = false
        }
    }

    private func resetTracking() {
        trackedElement = nil
        dragStartFrame = nil
        lastFrame = nil
    }
}
