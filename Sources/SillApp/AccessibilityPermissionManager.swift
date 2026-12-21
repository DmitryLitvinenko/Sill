import AppKit
import ApplicationServices
import SillCore

@MainActor
public final class AccessibilityPermissionManager {
    public init() {}

    public var isTrusted: Bool {
        AXIsProcessTrusted()
    }

    /// Checks Accessibility trust and optionally triggers the native macOS prompt dialog.
    @discardableResult
    public func checkPermission(prompt: Bool) -> Bool {
        let key = "AXTrustedCheckOptionPrompt" as CFString
        let options = [key: prompt] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }

    /// Opens System Settings directly to Privacy & Security -> Accessibility.
    public func openAccessibilitySettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") else {
            return
        }
        NSWorkspace.shared.open(url)
    }
}
