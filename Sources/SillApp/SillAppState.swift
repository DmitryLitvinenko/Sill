import AppKit
import Combine
import Foundation
import SillCore

@MainActor
public final class SillAppState: ObservableObject {
    @Published public var config: SillConfig
    @Published public private(set) var isAccessibilityTrusted: Bool
    @Published public private(set) var windowsOnActiveDisplay: Int
    @Published public private(set) var hotkeyReport: HotkeyRegistrationReport
    @Published public private(set) var lastStatusMessage: String?

    private let permissionManager: AccessibilityPermissionManager
    private let windowController: AccessibilityWindowController
    private let hotkeyManager: GlobalHotkeyManager
    private let configURL: URL?

    public init(
        permissionManager: AccessibilityPermissionManager = AccessibilityPermissionManager(),
        hotkeyManager: GlobalHotkeyManager = GlobalHotkeyManager()
    ) {
        self.permissionManager = permissionManager
        self.windowController = AccessibilityWindowController(permissionManager: permissionManager)
        self.hotkeyManager = hotkeyManager
        self.configURL = Self.defaultConfigURL()
        self.config = Self.loadConfig(from: self.configURL) ?? .default
        self.isAccessibilityTrusted = permissionManager.isTrusted
        self.windowsOnActiveDisplay = self.windowController.countWindowsOnActiveDisplay()
        self.hotkeyReport = HotkeyRegistrationReport(registeredCount: 0, skippedPresets: [])

        syncHotkeys()
    }

    public func refreshAccessibilityStatus() {
        isAccessibilityTrusted = permissionManager.isTrusted
        windowsOnActiveDisplay = windowController.countWindowsOnActiveDisplay()
        if isAccessibilityTrusted, lastStatusMessage == "Accessibility permission required" {
            lastStatusMessage = nil
        }
    }

    public func requestAccessibilityPermission() {
        isAccessibilityTrusted = permissionManager.checkPermission(prompt: true)
        if !isAccessibilityTrusted {
            permissionManager.openAccessibilitySettings()
        }
    }

    public func openAccessibilitySettings() {
        permissionManager.openAccessibilitySettings()
    }

    public func setEnabled(_ enabled: Bool) {
        config.isEnabled = enabled
        persistConfig()
        syncHotkeys()
        lastStatusMessage = enabled ? "Sill resumed" : "Sill paused"
    }

    public func setHotkeysEnabled(_ enabled: Bool) {
        config.hotkeysEnabled = enabled
        persistConfig()
        syncHotkeys()
        lastStatusMessage = enabled ? "Global hotkeys enabled" : "Global hotkeys disabled"
    }

    public func apply(preset: LayoutPreset) {
        refreshAccessibilityStatus()
        guard config.isEnabled else {
            lastStatusMessage = "Sill is paused"
            return
        }

        let outcome = windowController.apply(preset: preset, config: config)
        switch outcome {
        case .applied(let appliedPreset):
            lastStatusMessage = "Applied \(appliedPreset.displayName)"
        case .accessibilityPermissionRequired:
            lastStatusMessage = "Accessibility permission required"
        case .noFocusedWindow:
            lastStatusMessage = "No active window to arrange"
        case .skipped(let reason):
            lastStatusMessage = Self.describe(skipReason: reason)
        case .applyFailed:
            lastStatusMessage = "Could not move or resize this window"
        }
    }

    public func arrangeAll(mode: MultiWindowArrangement) {
        refreshAccessibilityStatus()
        guard config.isEnabled else {
            lastStatusMessage = "Sill is paused"
            return
        }

        let outcome = windowController.arrangeAllWindows(mode: mode, config: config)
        windowsOnActiveDisplay = windowController.countWindowsOnActiveDisplay()

        switch outcome {
        case .arranged(let count, let appliedMode):
            let noun = count == 1 ? "window" : "windows"
            lastStatusMessage = "\(appliedMode.displayName): arranged \(count) \(noun)"
        case .accessibilityPermissionRequired:
            lastStatusMessage = "Accessibility permission required"
        case .noWindowsOnScreen:
            lastStatusMessage = "No movable windows on this screen"
        }
    }

    public func quit() {
        hotkeyManager.shutdown()
        NSApplication.shared.terminate(nil)
    }

    // MARK: - Private

    private func syncHotkeys() {
        hotkeyReport = hotkeyManager.register(config: config) { [weak self] preset in
            self?.apply(preset: preset)
        }
    }

    private func persistConfig() {
        guard let url = configURL else { return }
        do {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            let data = try SillConfigCodec.encode(config)
            try data.write(to: url, options: .atomic)
        } catch {
            lastStatusMessage = "Failed to save config"
        }
    }

    private static func defaultConfigURL() -> URL? {
        guard let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return nil
        }
        return appSupport
            .appendingPathComponent("Sill", isDirectory: true)
            .appendingPathComponent("config.json")
    }

    private static func loadConfig(from url: URL?) -> SillConfig? {
        guard let url, let data = try? Data(contentsOf: url) else { return nil }
        return try? SillConfigCodec.decode(data)
    }

    private static func describe(skipReason: SkipReason) -> String {
        switch skipReason {
        case .noDisplaysAvailable:
            return "No displays detected"
        case .invalidUsableBounds:
            return "Display usable area is unavailable"
        case .windowNotMovable:
            return "Focused window cannot be moved"
        case .singleDisplayOnly:
            return "Only one display connected"
        }
    }
}
