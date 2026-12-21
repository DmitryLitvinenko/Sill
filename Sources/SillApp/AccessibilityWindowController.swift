import AppKit
import ApplicationServices
import SillCore

public enum WindowActionOutcome: Equatable, Sendable {
    case applied(LayoutPreset)
    case appliedCustom(String)
    case skipped(SkipReason)
    case accessibilityPermissionRequired
    case noFocusedWindow
    case applyFailed
}

public enum MultiWindowActionOutcome: Equatable, Sendable {
    case arranged(count: Int, mode: MultiWindowArrangement)
    case accessibilityPermissionRequired
    case noWindowsOnScreen
}

public enum SavedLayoutRestoreOutcome: Equatable, Sendable {
    case restored(placedCount: Int, launchingCount: Int)
    case accessibilityPermissionRequired
    case noMatchingWindows
}

@MainActor
public final class AccessibilityWindowController {
    private let layoutEngine: LayoutEngine
    private let multiWindowEngine: MultiWindowLayoutEngine
    private let coupledResizeEngine: CoupledResizeEngine
    private let swapEngine: WindowSwapEngine
    private let permissionManager: AccessibilityPermissionManager

    public init(
        layoutEngine: LayoutEngine = LayoutEngine(),
        multiWindowEngine: MultiWindowLayoutEngine = MultiWindowLayoutEngine(),
        coupledResizeEngine: CoupledResizeEngine = CoupledResizeEngine(),
        swapEngine: WindowSwapEngine = WindowSwapEngine(),
        permissionManager: AccessibilityPermissionManager
    ) {
        self.layoutEngine = layoutEngine
        self.multiWindowEngine = multiWindowEngine
        self.coupledResizeEngine = coupledResizeEngine
        self.swapEngine = swapEngine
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

    public func apply(customPreset: CustomPreset, config: SillConfig) -> WindowActionOutcome {
        guard permissionManager.isTrusted else {
            return .accessibilityPermissionRequired
        }

        let displays = currentDisplays()
        guard let (windowElement, snapshot) = focusedWindowSnapshot() else {
            return .noFocusedWindow
        }

        let result = layoutEngine.targetFrame(
            for: snapshot,
            customPreset: customPreset,
            displays: displays,
            config: config.layoutConfiguration
        )

        switch result {
        case .unchanged(let reason):
            return .skipped(reason)
        case .applied(let targetRect):
            let ok = setFrame(targetRect, on: windowElement, resizable: snapshot.isResizable)
            return ok ? .appliedCustom(customPreset.name) : .applyFailed
        }
    }

    public func captureCurrentWindowAsPreset(name: String) -> CustomPreset? {
        guard permissionManager.isTrusted else { return nil }
        let displays = currentDisplays()
        guard !displays.isEmpty, let (_, snapshot) = focusedWindowSnapshot() else {
            return nil
        }
        let ownerDisplay = displayContaining(frame: snapshot.frame, in: displays)
        return CustomPreset.capture(
            name: name,
            windowFrame: snapshot.frame,
            display: ownerDisplay
        )
    }

    public func focusedWindowElementAndFrame() -> (AXUIElement, Rect)? {
        guard permissionManager.isTrusted,
              let (element, snapshot) = focusedWindowSnapshot()
        else {
            return nil
        }
        return (element, snapshot.frame)
    }

    public func applyCoupledResize(
        activeElement: AXUIElement,
        previousFrame: Rect,
        newFrame: Rect,
        windowGap: Double
    ) {
        guard permissionManager.isTrusted,
              let context = activeDisplayAndWindows()
        else {
            return
        }

        let neighbors = context.windows.filter { !CFEqual($0.element, activeElement) }
        guard !neighbors.isEmpty else { return }

        let managedNeighbors = neighbors.map { ManagedWindow(id: $0.id, snapshot: $0.snapshot) }
        let config = CoupledResizeConfig(windowGap: windowGap)
        let placements = coupledResizeEngine.adjustNeighbors(
            previousFrame: previousFrame,
            newFrame: newFrame,
            otherWindows: managedNeighbors,
            display: context.display,
            config: config
        )

        guard !placements.isEmpty else { return }
        let byID = Dictionary(uniqueKeysWithValues: neighbors.map { ($0.id, $0) })
        for placement in placements {
            guard let item = byID[placement.windowID] else { continue }
            _ = setFrame(placement.frame, on: item.element, resizable: item.snapshot.isResizable)
        }
    }

    public func applySwapOnDrop(
        activeElement: AXUIElement,
        originalFrame: Rect,
        droppedFrame: Rect
    ) -> Bool {
        guard permissionManager.isTrusted,
              let context = activeDisplayAndWindows()
        else {
            return false
        }

        let activeID = "active-dragged"
        let others = context.windows.filter { !CFEqual($0.element, activeElement) }
        guard !others.isEmpty else { return false }

        let managedOthers = others.map { ManagedWindow(id: $0.id, snapshot: $0.snapshot) }
        let placements = swapEngine.swapOnDrop(
            draggedID: activeID,
            originalFrame: originalFrame,
            droppedFrame: droppedFrame,
            otherWindows: managedOthers
        )
        guard !placements.isEmpty else { return false }

        let byID = Dictionary(uniqueKeysWithValues: others.map { ($0.id, $0) })
        for placement in placements {
            if placement.windowID == activeID {
                _ = setFrame(placement.frame, on: activeElement, resizable: true)
            } else if let target = byID[placement.windowID] {
                _ = setFrame(placement.frame, on: target.element, resizable: target.snapshot.isResizable)
            }
        }
        return true
    }

    public func rotateWindowsOnActiveDisplay() -> Int {
        guard permissionManager.isTrusted,
              let context = activeDisplayAndWindows(),
              context.windows.count >= 2
        else {
            return 0
        }

        let managed = context.windows.map { ManagedWindow(id: $0.id, snapshot: $0.snapshot) }
        let placements = swapEngine.rotateFrames(windows: managed)
        guard !placements.isEmpty else { return 0 }

        let byID = Dictionary(uniqueKeysWithValues: context.windows.map { ($0.id, $0) })
        var applied = 0
        for placement in placements {
            guard let item = byID[placement.windowID] else { continue }
            if setFrame(placement.frame, on: item.element, resizable: item.snapshot.isResizable) {
                applied += 1
            }
        }
        return applied
    }

    public func captureSavedLayout(name: String) -> SavedLayout? {
        guard permissionManager.isTrusted,
              let context = activeDisplayAndWindows(),
              !context.windows.isEmpty
        else {
            return nil
        }

        let descriptors = context.windows.map {
            LiveWindowDescriptor(
                id: $0.id,
                bundleIdentifier: $0.bundleIdentifier,
                appName: $0.appName,
                windowTitle: $0.windowTitle,
                snapshot: $0.snapshot
            )
        }
        let layout = SavedLayoutEngine.capture(
            name: name,
            windows: descriptors,
            display: context.display
        )
        return layout.entries.isEmpty ? nil : layout
    }

    public func restoreSavedLayout(
        _ layout: SavedLayout,
        launchMissingApps: Bool = true
    ) -> SavedLayoutRestoreOutcome {
        guard permissionManager.isTrusted else {
            return .accessibilityPermissionRequired
        }

        let displays = currentDisplays()
        guard !displays.isEmpty else { return .noMatchingWindows }

        let targetDisplay = activeDisplayAndWindows()?.display ?? displays[0]
        let live = allRestorableWindows()
        let descriptors = live.map {
            LiveWindowDescriptor(
                id: $0.id,
                bundleIdentifier: $0.bundleIdentifier,
                appName: $0.appName,
                windowTitle: $0.windowTitle,
                isMinimized: $0.isMinimized,
                snapshot: $0.snapshot
            )
        }

        let plan = SavedLayoutEngine.restorePlan(
            for: layout,
            liveWindows: descriptors,
            display: targetDisplay
        )

        let byID = Dictionary(uniqueKeysWithValues: live.map { ($0.id, $0) })
        var placedCount = 0
        var unminimizedItems: [(DiscoveredWindow, Rect)] = []

        for placement in plan.placements {
            guard let item = byID[placement.windowID] else { continue }

            let runningApp = NSRunningApplication(processIdentifier: item.pid)
            if let runningApp, runningApp.isHidden {
                runningApp.unhide()
            }

            let wasMinimized = item.isMinimized
                || (readBoolAttribute(kAXMinimizedAttribute as CFString, from: item.element) == true)
            if wasMinimized {
                runningApp?.activate()
                let status = AXUIElementSetAttributeValue(
                    item.element,
                    kAXMinimizedAttribute as CFString,
                    kCFBooleanFalse
                )
                if status != .success,
                   let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: item.bundleIdentifier) {
                    let openConfig = NSWorkspace.OpenConfiguration()
                    openConfig.activates = true
                    NSWorkspace.shared.openApplication(at: appURL, configuration: openConfig, completionHandler: nil)
                }
                unminimizedItems.append((item, placement.frame))
            }

            if setFrame(placement.frame, on: item.element, resizable: item.snapshot.isResizable) || wasMinimized {
                AXUIElementPerformAction(item.element, kAXRaiseAction as CFString)
                placedCount += 1
            }
        }

        // Re-apply frame after Dock unminimize animation completes so coordinates & size stick cleanly.
        if !unminimizedItems.isEmpty {
            let pending = unminimizedItems
            Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: 450_000_000)
                guard let self else { return }
                for (item, frame) in pending {
                    let resizableNow = self.isAttributeSettable(kAXSizeAttribute as CFString, on: item.element)
                    _ = self.setFrame(frame, on: item.element, resizable: resizableNow)
                    AXUIElementPerformAction(item.element, kAXRaiseAction as CFString)
                }
            }
        }

        var launchingCount = 0
        if launchMissingApps && !plan.missingBundleIdentifiers.isEmpty {
            let workspace = NSWorkspace.shared
            for bundleID in plan.missingBundleIdentifiers {
                guard let appURL = workspace.urlForApplication(withBundleIdentifier: bundleID) else {
                    continue
                }
                let openConfig = NSWorkspace.OpenConfiguration()
                openConfig.activates = true
                workspace.openApplication(at: appURL, configuration: openConfig, completionHandler: nil)
                launchingCount += 1
            }

            if launchingCount > 0 {
                // Re-apply once newly launched apps have created their windows
                Task { @MainActor [weak self] in
                    try? await Task.sleep(nanoseconds: 1_400_000_000)
                    _ = self?.restoreSavedLayout(layout, launchMissingApps: false)
                }
            }
        }

        if placedCount == 0 && launchingCount == 0 {
            return .noMatchingWindows
        }
        return .restored(placedCount: placedCount, launchingCount: launchingCount)
    }

    // MARK: - Hover Preview Calculations (Read-Only)

    public func previewSlots(for preset: LayoutPreset, config: SillConfig) -> [PreviewSlot] {
        guard permissionManager.isTrusted else { return [] }
        let displays = currentDisplays()
        guard let (_, snapshot) = focusedWindowSnapshot() else { return [] }

        let result = layoutEngine.targetFrame(
            for: snapshot,
            preset: preset,
            displays: displays,
            config: config.layoutConfiguration
        )
        guard case let .applied(rect) = result else { return [] }

        let appName = NSWorkspace.shared.frontmostApplication?.localizedName
        let label = appName.map { "\(preset.displayName) • \($0)" } ?? preset.displayName
        return [PreviewSlot(frame: rect, label: label, isPrimary: true)]
    }

    public func previewSlots(for mode: MultiWindowArrangement, config: SillConfig) -> [PreviewSlot] {
        guard permissionManager.isTrusted,
              let context = activeDisplayAndWindows(),
              !context.windows.isEmpty
        else {
            return []
        }

        let managed = context.windows.map { ManagedWindow(id: $0.id, snapshot: $0.snapshot) }
        let placements = multiWindowEngine.arrange(
            windows: managed,
            mode: mode,
            display: context.display,
            config: config.layoutConfiguration
        )

        let byID = Dictionary(uniqueKeysWithValues: context.windows.map { ($0.id, $0) })
        return placements.enumerated().map { index, placement in
            let appName = byID[placement.windowID]?.appName ?? "Window \(index + 1)"
            let isMain = (index == 0)
            let label: String
            if mode == .mainAndStack {
                label = isMain ? "Main • \(appName)" : "\(index + 1) • \(appName)"
            } else {
                label = "\(index + 1) • \(appName)"
            }
            return PreviewSlot(frame: placement.frame, label: label, isPrimary: isMain)
        }
    }

    public func previewSlots(for savedLayout: SavedLayout) -> [PreviewSlot] {
        let displays = currentDisplays()
        guard !displays.isEmpty else { return [] }
        let targetDisplay = activeDisplayAndWindows()?.display ?? displays[0]
        let usable = targetDisplay.usableFrame
        guard !usable.isEmpty else { return [] }

        return savedLayout.entries.enumerated().map { index, entry in
            let rect = Rect(
                x: (usable.minX + usable.width * entry.xFraction).rounded(),
                y: (usable.minY + usable.height * entry.yFraction).rounded(),
                width: (usable.width * entry.widthFraction).rounded(),
                height: (usable.height * entry.heightFraction).rounded()
            ).clampedOrigin(within: usable)
            return PreviewSlot(
                frame: rect,
                label: "\(index + 1) • \(entry.appName)",
                isPrimary: index == 0
            )
        }
    }

    public func countWindowsOnActiveDisplay() -> Int {
        guard permissionManager.isTrusted else { return 0 }
        return activeDisplayAndWindows()?.windows.count ?? 0
    }

    public func arrangeAllWindows(
        mode: MultiWindowArrangement,
        config: SillConfig
    ) -> MultiWindowActionOutcome {
        guard permissionManager.isTrusted else {
            return .accessibilityPermissionRequired
        }

        guard let context = activeDisplayAndWindows(), !context.windows.isEmpty else {
            return .noWindowsOnScreen
        }

        let managed = context.windows.map { ManagedWindow(id: $0.id, snapshot: $0.snapshot) }
        let placements = multiWindowEngine.arrange(
            windows: managed,
            mode: mode,
            display: context.display,
            config: config.layoutConfiguration
        )

        guard !placements.isEmpty else {
            return .noWindowsOnScreen
        }

        let byID = Dictionary(uniqueKeysWithValues: context.windows.map { ($0.id, $0) })
        var appliedCount = 0
        for placement in placements {
            guard let item = byID[placement.windowID] else { continue }
            if setFrame(placement.frame, on: item.element, resizable: item.snapshot.isResizable) {
                appliedCount += 1
            }
        }

        return appliedCount > 0
            ? .arranged(count: appliedCount, mode: mode)
            : .noWindowsOnScreen
    }

    // MARK: - Display & On-Screen Window Discovery

    private struct DiscoveredWindow {
        let id: String
        let pid: pid_t
        let bundleIdentifier: String
        let appName: String
        let windowTitle: String?
        let isMinimized: Bool
        let element: AXUIElement
        let snapshot: WindowSnapshot
    }

    /// Collects all standard windows across regular running apps, INCLUDING minimized and hidden windows,
    /// so Saved Layouts can unminimize and restore every saved window reliably.
    private func allRestorableWindows() -> [DiscoveredWindow] {
        let selfPID = ProcessInfo.processInfo.processIdentifier
        let zOrderedPIDs = visibleApplicationPIDsInZOrder()
        var orderedPIDs: [pid_t] = zOrderedPIDs
        var seen = Set(zOrderedPIDs)

        for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular {
            let pid = app.processIdentifier
            if pid != selfPID && seen.insert(pid).inserted {
                orderedPIDs.append(pid)
            }
        }

        var discovered: [DiscoveredWindow] = []
        var counter = 0

        for pid in orderedPIDs where pid != selfPID {
            let runningApp = NSRunningApplication(processIdentifier: pid)
            let bundleID = runningApp?.bundleIdentifier ?? "pid.\(pid)"
            let appName = runningApp?.localizedName ?? "App"

            let appElement = AXUIElementCreateApplication(pid)
            var windowsValue: CFTypeRef?
            let status = AXUIElementCopyAttributeValue(appElement, kAXWindowsAttribute as CFString, &windowsValue)
            guard status == .success, let windowArray = windowsValue as? [AXUIElement] else {
                continue
            }

            for windowElement in windowArray {
                guard isStandardWindow(windowElement, includeMinimized: true) else {
                    continue
                }

                let isMinimized = readBoolAttribute(kAXMinimizedAttribute as CFString, from: windowElement) == true
                let snapshot = snapshotForWindow(windowElement)
                    ?? (isMinimized
                        ? WindowSnapshot(frame: Rect(x: 0, y: 0, width: 0, height: 0), isMovable: true, isResizable: true)
                        : nil)
                guard let snapshot else { continue }

                let title = readStringAttribute(kAXTitleAttribute as CFString, from: windowElement)
                counter += 1
                discovered.append(
                    DiscoveredWindow(
                        id: "pid-\(pid)-win-\(counter)",
                        pid: pid,
                        bundleIdentifier: bundleID,
                        appName: appName,
                        windowTitle: title,
                        isMinimized: isMinimized,
                        element: windowElement,
                        snapshot: snapshot
                    )
                )
            }
        }

        return discovered
    }

    private func allVisibleWindows(across displays: [Display]) -> [DiscoveredWindow] {
        let orderedPIDs = visibleApplicationPIDsInZOrder()
        let selfPID = ProcessInfo.processInfo.processIdentifier

        var discovered: [DiscoveredWindow] = []
        var counter = 0

        for pid in orderedPIDs where pid != selfPID {
            let runningApp = NSRunningApplication(processIdentifier: pid)
            let bundleID = runningApp?.bundleIdentifier ?? "pid.\(pid)"
            let appName = runningApp?.localizedName ?? "App"

            let appElement = AXUIElementCreateApplication(pid)
            var windowsValue: CFTypeRef?
            let status = AXUIElementCopyAttributeValue(appElement, kAXWindowsAttribute as CFString, &windowsValue)
            guard status == .success, let windowArray = windowsValue as? [AXUIElement] else {
                continue
            }

            for windowElement in windowArray {
                guard isStandardWindow(windowElement, includeMinimized: false),
                      let snapshot = snapshotForWindow(windowElement),
                      snapshot.isMovable,
                      snapshot.frame.width >= 100,
                      snapshot.frame.height >= 80
                else {
                    continue
                }

                let title = readStringAttribute(kAXTitleAttribute as CFString, from: windowElement)
                counter += 1
                discovered.append(
                    DiscoveredWindow(
                        id: "pid-\(pid)-win-\(counter)",
                        pid: pid,
                        bundleIdentifier: bundleID,
                        appName: appName,
                        windowTitle: title,
                        isMinimized: false,
                        element: windowElement,
                        snapshot: snapshot
                    )
                )
            }
        }

        return discovered
    }

    private func activeDisplayAndWindows() -> (display: Display, windows: [DiscoveredWindow])? {
        let displays = currentDisplays()
        guard !displays.isEmpty else { return nil }

        let focused = focusedWindowSnapshot()
        let activeDisplay: Display
        if let focused {
            activeDisplay = displayContaining(frame: focused.1.frame, in: displays)
        } else if let primaryHeight = NSScreen.screens.first?.frame.height {
            let mouse = NSEvent.mouseLocation
            let mouseRect = Rect(x: Double(mouse.x), y: Double(mouse.y), width: 1, height: 1)
            let axMouse = CoordinateConverter.appKitToAccessibility(mouseRect, primaryDisplayHeight: Double(primaryHeight))
            activeDisplay = displayContaining(frame: axMouse, in: displays)
        } else {
            activeDisplay = displays[0]
        }

        var discovered = allVisibleWindows(across: displays).filter {
            displayContaining(frame: $0.snapshot.frame, in: displays).id == activeDisplay.id
        }

        // Ensure the currently focused window is first so it takes the primary/left slot.
        if let focusedElement = focused?.0,
           let focusedIndex = discovered.firstIndex(where: { CFEqual($0.element, focusedElement) }),
           focusedIndex > 0 {
            let item = discovered.remove(at: focusedIndex)
            discovered.insert(item, at: 0)
        }

        return (activeDisplay, discovered)
    }

    private func visibleApplicationPIDsInZOrder() -> [pid_t] {
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let infoList = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else {
            return []
        }

        var seen: Set<pid_t> = []
        var ordered: [pid_t] = []

        for info in infoList {
            guard let layer = info[kCGWindowLayer as String] as? Int, layer == 0,
                  let pidNumber = info[kCGWindowOwnerPID as String] as? NSNumber
            else {
                continue
            }
            let pid = pid_t(pidNumber.int32Value)
            if seen.insert(pid).inserted {
                ordered.append(pid)
            }
        }
        return ordered
    }

    private func isStandardWindow(_ element: AXUIElement, includeMinimized: Bool) -> Bool {
        let minimized = readBoolAttribute(kAXMinimizedAttribute as CFString, from: element) == true
        if !includeMinimized && minimized {
            return false
        }
        guard let role = readStringAttribute(kAXRoleAttribute as CFString, from: element),
              role == (kAXWindowRole as String)
        else {
            return false
        }
        if !minimized,
           let subrole = readStringAttribute(kAXSubroleAttribute as CFString, from: element),
           subrole != (kAXStandardWindowSubrole as String) {
            return false
        }
        return true
    }

    private func displayContaining(frame: Rect, in displays: [Display]) -> Display {
        var bestDisplay = displays[0]
        var bestArea = -1.0
        for display in displays {
            let area = frame.intersectionArea(with: display.frame)
            if area > bestArea {
                bestArea = area
                bestDisplay = display
            }
        }
        return bestDisplay
    }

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
        guard let frontmostApp = NSWorkspace.shared.frontmostApplication,
              frontmostApp.processIdentifier != ProcessInfo.processInfo.processIdentifier
        else {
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

        guard let snapshot = snapshotForWindow(windowElement) else {
            return nil
        }
        return (windowElement, snapshot)
    }

    private func snapshotForWindow(_ windowElement: AXUIElement) -> WindowSnapshot? {
        guard
            let position = readPointAttribute(kAXPositionAttribute as CFString, from: windowElement),
            let size = readSizeAttribute(kAXSizeAttribute as CFString, from: windowElement)
        else {
            return nil
        }

        let minSize = readSizeAttribute("AXMinimumSize" as CFString, from: windowElement)
        let isMovable = isAttributeSettable(kAXPositionAttribute as CFString, on: windowElement)
        let isResizable = isAttributeSettable(kAXSizeAttribute as CFString, on: windowElement)

        return WindowSnapshot(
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
    }

    private func setFrame(_ rect: Rect, on window: AXUIElement, resizable: Bool) -> Bool {
        let origin = CGPoint(x: rect.x, y: rect.y)
        let size = CGSize(width: rect.width, height: rect.height)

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

    private func readStringAttribute(_ attribute: CFString, from element: AXUIElement) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute, &value) == .success else { return nil }
        return value as? String
    }

    private func readBoolAttribute(_ attribute: CFString, from element: AXUIElement) -> Bool? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute, &value) == .success else { return nil }
        return value as? Bool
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
