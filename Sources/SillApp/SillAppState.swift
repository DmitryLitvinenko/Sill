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
    @Published public private(set) var availableUpdate: UpdateReleaseInfo?
    @Published public private(set) var isCheckingForUpdates = false
    @Published public private(set) var isInstallingUpdate = false

    private let permissionManager: AccessibilityPermissionManager
    private let windowController: AccessibilityWindowController
    private let hotkeyManager: GlobalHotkeyManager
    private let elasticResizeMonitor: ElasticResizeMonitor
    private let previewOverlay: LayoutPreviewOverlayController
    private let updateManager: UpdateManager
    private let configURL: URL?

    public var appVersion: String {
        updateManager.currentAppVersion
    }

    public init(
        permissionManager: AccessibilityPermissionManager = AccessibilityPermissionManager(),
        hotkeyManager: GlobalHotkeyManager = GlobalHotkeyManager(),
        updateManager: UpdateManager = UpdateManager()
    ) {
        self.permissionManager = permissionManager
        let controller = AccessibilityWindowController(permissionManager: permissionManager)
        self.windowController = controller
        self.hotkeyManager = hotkeyManager
        self.elasticResizeMonitor = ElasticResizeMonitor(windowController: controller)
        self.previewOverlay = LayoutPreviewOverlayController()
        self.updateManager = updateManager
        self.configURL = Self.defaultConfigURL()
        self.config = Self.loadConfig(from: self.configURL) ?? .default
        self.isAccessibilityTrusted = permissionManager.isTrusted
        self.windowsOnActiveDisplay = controller.countWindowsOnActiveDisplay()
        self.hotkeyReport = HotkeyRegistrationReport(registeredCount: 0, skippedPresets: [])

        syncHotkeys()
        syncElasticResize()

        // Silent background update check shortly after launch
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            self?.checkForUpdates(silent: true)
        }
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
        syncElasticResize()
        lastStatusMessage = enabled ? "Sill resumed" : "Sill paused"
    }

    public func setHotkeysEnabled(_ enabled: Bool) {
        config.hotkeysEnabled = enabled
        persistConfig()
        syncHotkeys()
        lastStatusMessage = enabled ? "Global hotkeys enabled" : "Global hotkeys disabled"
    }

    public func setElasticResizeEnabled(_ enabled: Bool) {
        config.elasticResizeEnabled = enabled
        persistConfig()
        syncElasticResize()
        lastStatusMessage = enabled ? "Elastic Resize enabled" : "Elastic Resize disabled"
    }

    public func setSwapModeEnabled(_ enabled: Bool) {
        config.swapModeEnabled = enabled
        persistConfig()
        syncElasticResize()
        lastStatusMessage = enabled ? "Swap Mode enabled (drag window onto another)" : "Swap Mode disabled"
    }

    public func rotateWindows() {
        refreshAccessibilityStatus()
        guard config.isEnabled else {
            lastStatusMessage = "Sill is paused"
            return
        }
        guard isAccessibilityTrusted else {
            lastStatusMessage = "Accessibility permission required"
            return
        }
        let count = windowController.rotateWindowsOnActiveDisplay()
        lastStatusMessage = count >= 2 ? "Rotated \(count) windows" : "Need at least 2 windows to swap"
    }

    public func saveCurrentLayout(name: String) -> Bool {
        refreshAccessibilityStatus()
        guard isAccessibilityTrusted else {
            lastStatusMessage = "Accessibility permission required"
            return false
        }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalName = trimmed.isEmpty ? "Layout \(config.savedLayouts.count + 1)" : trimmed
        guard let captured = windowController.captureSavedLayout(name: finalName) else {
            lastStatusMessage = "No movable windows on this screen"
            return false
        }
        config.savedLayouts.append(captured)
        persistConfig()
        lastStatusMessage = "Saved \"\(captured.name)\" (\(captured.entries.count) windows)"
        return true
    }

    public func renameSavedLayout(id: String, newName: String) {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let idx = config.savedLayouts.firstIndex(where: { $0.id == id })
        else {
            return
        }
        config.savedLayouts[idx].name = trimmed
        persistConfig()
        lastStatusMessage = "Renamed to \"\(trimmed)\""
    }

    public func deleteSavedLayout(id: String) {
        config.savedLayouts.removeAll { $0.id == id }
        persistConfig()
        lastStatusMessage = "Layout removed"
    }

    public func restoreSavedLayout(_ layout: SavedLayout) {
        hidePreview()
        refreshAccessibilityStatus()
        guard config.isEnabled else {
            lastStatusMessage = "Sill is paused"
            return
        }
        let outcome = windowController.restoreSavedLayout(layout)
        switch outcome {
        case .restored(let placed, let launching):
            if launching > 0 {
                lastStatusMessage = "Restored \(placed), launching \(launching) app(s)…"
            } else {
                lastStatusMessage = "Restored \"\(layout.name)\" (\(placed) windows)"
            }
        case .accessibilityPermissionRequired:
            lastStatusMessage = "Accessibility permission required"
        case .noMatchingWindows:
            lastStatusMessage = "No matching apps found for \"\(layout.name)\""
        }
    }

    public func showPreview(for preset: LayoutPreset) {
        guard config.isEnabled, isAccessibilityTrusted else { return }
        let slots = windowController.previewSlots(for: preset, config: config)
        previewOverlay.show(slots: slots)
    }

    public func showPreview(for mode: MultiWindowArrangement) {
        guard config.isEnabled, isAccessibilityTrusted else { return }
        let slots = windowController.previewSlots(for: mode, config: config)
        previewOverlay.show(slots: slots)
    }

    public func showPreview(for savedLayout: SavedLayout) {
        guard config.isEnabled, isAccessibilityTrusted else { return }
        let slots = windowController.previewSlots(for: savedLayout)
        previewOverlay.show(slots: slots)
    }

    public func hidePreview() {
        previewOverlay.hide()
    }

    public func apply(preset: LayoutPreset) {
        hidePreview()
        refreshAccessibilityStatus()
        guard config.isEnabled else {
            lastStatusMessage = "Sill is paused"
            return
        }

        let outcome = windowController.apply(preset: preset, config: config)
        handleWindowOutcome(outcome)
    }

    public func apply(customPreset: CustomPreset) {
        refreshAccessibilityStatus()
        guard config.isEnabled else {
            lastStatusMessage = "Sill is paused"
            return
        }

        let outcome = windowController.apply(customPreset: customPreset, config: config)
        handleWindowOutcome(outcome)
    }

    public func saveCustomPreset(_ preset: CustomPreset) -> Bool {
        let errors = CustomPresetValidator.validate(preset)
        guard errors.isEmpty else {
            lastStatusMessage = "Preset name or bounds invalid"
            return false
        }
        if let idx = config.customPresets.firstIndex(where: { $0.id == preset.id }) {
            config.customPresets[idx] = preset
        } else {
            config.customPresets.append(preset)
        }
        persistConfig()
        lastStatusMessage = "Saved preset \"\(preset.name)\""
        return true
    }

    public func captureCurrentWindowPreset(name: String) -> CustomPreset? {
        refreshAccessibilityStatus()
        guard isAccessibilityTrusted else {
            lastStatusMessage = "Accessibility permission required"
            return nil
        }
        let fallbackName = name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "Preset \(config.customPresets.count + 1)"
            : name
        guard let captured = windowController.captureCurrentWindowAsPreset(name: fallbackName) else {
            lastStatusMessage = "No active window to capture"
            return nil
        }
        return captured
    }

    public func deleteCustomPreset(id: String) {
        config.customPresets.removeAll { $0.id == id }
        persistConfig()
        lastStatusMessage = "Preset removed"
    }

    private func handleWindowOutcome(_ outcome: WindowActionOutcome) {
        switch outcome {
        case .applied(let appliedPreset):
            lastStatusMessage = "Applied \(appliedPreset.displayName)"
        case .appliedCustom(let name):
            lastStatusMessage = "Applied \(name)"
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
        hidePreview()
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

    public func checkForUpdates(silent: Bool = false) {
        guard !isCheckingForUpdates, !isInstallingUpdate else { return }
        isCheckingForUpdates = true
        if !silent {
            lastStatusMessage = "Checking for updates…"
        }

        Task { @MainActor [weak self] in
            guard let self else { return }
            let result = await self.updateManager.checkForUpdates()
            self.isCheckingForUpdates = false

            switch result {
            case .available(let release):
                self.availableUpdate = release
                if !silent {
                    self.lastStatusMessage = "Update v\(release.version) available"
                }
            case .upToDate(let current):
                self.availableUpdate = nil
                if !silent {
                    self.lastStatusMessage = "Sill v\(current) is up to date"
                }
            case .failed(let message):
                if !silent {
                    self.lastStatusMessage = "Update check failed: \(message)"
                }
            }
        }
    }

    public func installAvailableUpdate() {
        guard let release = availableUpdate, !isInstallingUpdate else { return }
        hidePreview()
        isInstallingUpdate = true
        lastStatusMessage = "Downloading Sill v\(release.version)…"

        Task { @MainActor [weak self] in
            guard let self else { return }
            let result = await self.updateManager.downloadAndInstall(release)
            self.isInstallingUpdate = false

            switch result {
            case .relaunching:
                self.lastStatusMessage = "Installing v\(release.version) and relaunching…"
                self.quit()
            case .revealedInFinder:
                self.lastStatusMessage = "Update downloaded and opened in Finder"
            case .failed(let message):
                self.lastStatusMessage = "Update failed: \(message)"
            }
        }
    }

    public func openAvailableUpdateReleasePage() {
        guard let url = availableUpdate?.releasePageURL else { return }
        NSWorkspace.shared.open(url)
    }

    public func quit() {
        hidePreview()
        elasticResizeMonitor.stop()
        hotkeyManager.shutdown()
        NSApplication.shared.terminate(nil)
    }

    // MARK: - Private

    private func syncHotkeys() {
        hotkeyReport = hotkeyManager.register(config: config) { [weak self] preset in
            self?.apply(preset: preset)
        }
    }

    private func syncElasticResize() {
        elasticResizeMonitor.update(
            elasticResize: config.isEnabled && config.elasticResizeEnabled,
            swapMode: config.isEnabled && config.swapModeEnabled,
            windowGap: config.windowGap
        )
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
