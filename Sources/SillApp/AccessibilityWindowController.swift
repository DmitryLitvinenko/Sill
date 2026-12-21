import AppKit
import ApplicationServices
import SillCore

public enum WindowActionOutcome: Equatable, Sendable {
    case applied(LayoutPreset)
    case skipped(SkipReason)
    case accessibilityPermissionRequired
    case noFocusedWindow
    case applyFailed
}

@MainActor
public final class AccessibilityWindowController {
    private let layoutEngine: LayoutEngine
    private let permissionManager: AccessibilityPermissionManager

    public init(
        layoutEngine: LayoutEngine = LayoutEngine(),
        permissionManager: AccessibilityPermissionManager
    ) {
        self.layoutEngine = layoutEngine
        self.permissionManager = permissionManager
    }

    public func apply(preset: LayoutPreset, config: SillConfig) -> WindowActionOutcome {
        guard permissionManager.isTrusted else {
            return .accessibilityPermissionRequired
        }

        let displays = currentDisplays()
        guard let (windowElement, snapshot) = focusedWindowSnapshot() else {
            return .noFocusedWindow
        }

        let result = layoutEngine.targetFrame(
            for: snapshot,
            preset: preset,
            displays: displays,
            config: config.layoutConfiguration
        )

        switch result {
        case .unchanged(let reason):
            return .skipped(reason)
        case .applied(let targetRect):
            let ok = setFrame(targetRect, on: windowElement, resizable: snapshot.isResizable)
            return ok ? .applied(preset) : .applyFailed
        }
    }

    // MARK: - Display Discovery

    private func currentDisplays() -> [Display] {
        let screens = NSScreen.screens
        guard let primaryHeight = screens.first?.frame.height else {
            return []
        }

        return screens.enumerated().map { index, screen in
            let id = displayIdentifier(for: screen, fallbackIndex: index)
            let frameRect = Rect(
                x: Double(screen.frame.origin.x),
                y: Double(screen.frame.origin.y),
                width: Double(screen.frame.size.width),
                height: Double(screen.frame.size.height)
            )
            let visibleRect = Rect(
                x: Double(screen.visibleFrame.origin.x),
                y: Double(screen.visibleFrame.origin.y),
                width: Double(screen.visibleFrame.size.width),
                height: Double(screen.visibleFrame.size.height)
            )

            let axFrame = CoordinateConverter.appKitToAccessibility(frameRect, primaryDisplayHeight: Double(primaryHeight))
            let axVisible = CoordinateConverter.appKitToAccessibility(visibleRect, primaryDisplayHeight: Double(primaryHeight))

            let insets = screen.safeAreaInsets
            let safeInsets = EdgeInsets(
                top: Double(insets.top),
                left: Double(insets.left),
                bottom: Double(insets.bottom),
                right: Double(insets.right)
            )

            return Display(
                id: id,
                name: screen.localizedName,
                frame: axFrame,
                visibleFrame: axVisible,
                safeAreaInsets: safeInsets
            )
        }
    }

    private func displayIdentifier(for screen: NSScreen, fallbackIndex: Int) -> String {
        if let screenNumber = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber {
            return screenNumber.stringValue
        }
        return "display-\(fallbackIndex)"
    }

    // MARK: - Focused Window Inspection & Mutation

    private func focusedWindowSnapshot() -> (AXUIElement, WindowSnapshot)? {
        guard let frontmostApp = NSWorkspace.shared.frontmostApplication else {
            return nil
        }

        let appElement = AXUIElementCreateApplication(frontmostApp.processIdentifier)
        var focusedValue: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(appElement, kAXFocusedWindowAttribute as CFString, &focusedValue)
        guard status == .success, let value = focusedValue else {
            return nil
        }
        guard CFGetTypeID(value) == AXUIElementGetTypeID() else {
            return nil
        }
        let windowElement = unsafeDowncast(value, to: AXUIElement.self)

        guard
            let position = readPointAttribute(kAXPositionAttribute as CFString, from: windowElement),
            let size = readSizeAttribute(kAXSizeAttribute as CFString, from: windowElement)
        else {
            return nil
        }

        let minSize = readSizeAttribute("AXMinimumSize" as CFString, from: windowElement)
        let isMovable = isAttributeSettable(kAXPositionAttribute as CFString, on: windowElement)
        let isResizable = isAttributeSettable(kAXSizeAttribute as CFString, on: windowElement)

        let snapshot = WindowSnapshot(
            frame: Rect(
                x: Double(position.x),
                y: Double(position.y),
                width: Double(size.width),
                height: Double(size.height)
            ),
            minimumSize: minSize.map { Size(width: Double($0.width), height: Double($0.height)) },
            isMovable: isMovable,
            isResizable: isResizable
        )
        return (windowElement, snapshot)
    }

    private func setFrame(_ rect: Rect, on window: AXUIElement, resizable: Bool) -> Bool {
        let origin = CGPoint(x: rect.x, y: rect.y)
        let size = CGSize(width: rect.width, height: rect.height)

        // Multi-monitor AX best practice: set size -> position -> size so macOS
        // does not clamp dimensions against the previous monitor's bounds.
        if resizable {
            _ = writeSizeAttribute(size, to: window)
        }
        let moved = writePointAttribute(origin, to: window)
        if resizable {
            let resized = writeSizeAttribute(size, to: window)
            return moved || resized
        }
        return moved
    }

    private func readPointAttribute(_ attribute: CFString, from element: AXUIElement) -> CGPoint? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute, &value) == .success,
              let axValue = value,
              CFGetTypeID(axValue) == AXValueGetTypeID()
        else { return nil }

        var point = CGPoint.zero
        let typed = unsafeDowncast(axValue, to: AXValue.self)
        guard AXValueGetValue(typed, .cgPoint, &point) else { return nil }
        return point
    }

    private func readSizeAttribute(_ attribute: CFString, from element: AXUIElement) -> CGSize? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute, &value) == .success,
              let axValue = value,
              CFGetTypeID(axValue) == AXValueGetTypeID()
        else { return nil }

        var size = CGSize.zero
        let typed = unsafeDowncast(axValue, to: AXValue.self)
        guard AXValueGetValue(typed, .cgSize, &size) else { return nil }
        return size
    }

    private func writePointAttribute(_ point: CGPoint, to element: AXUIElement) -> Bool {
        var mutablePoint = point
        guard let axValue = AXValueCreate(.cgPoint, &mutablePoint) else { return false }
        return AXUIElementSetAttributeValue(element, kAXPositionAttribute as CFString, axValue) == .success
    }

    private func writeSizeAttribute(_ size: CGSize, to element: AXUIElement) -> Bool {
        var mutableSize = size
        guard let axValue = AXValueCreate(.cgSize, &mutableSize) else { return false }
        return AXUIElementSetAttributeValue(element, kAXSizeAttribute as CFString, axValue) == .success
    }

    private func isAttributeSettable(_ attribute: CFString, on element: AXUIElement) -> Bool {
        var settable: DarwinBoolean = false
        let status = AXUIElementIsAttributeSettable(element, attribute, &settable)
        return status == .success && settable.boolValue
    }
}
