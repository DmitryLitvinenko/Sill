import AppKit
import Combine
import SwiftUI

@MainActor
final class SillAppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem?
    private let popover = NSPopover()
    private let appState = SillAppState()
    private var cancellables: Set<AnyCancellable> = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        configureStatusItem()
        configurePopover()
        observeState()
    }

    private func configureStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = item.button {
            button.action = #selector(togglePopover(_:))
            button.target = self
            button.toolTip = "Sill Window Manager"
            updateStatusIcon(for: button, isEnabled: appState.config.isEnabled)
        }
        statusItem = item
    }

    private func configurePopover() {
        popover.behavior = .transient
        popover.contentSize = NSSize(width: 280, height: 460)
        popover.contentViewController = NSHostingController(
            rootView: MenuBarPopoverView(state: appState)
        )
    }

    private func observeState() {
        appState.$config
            .map(\.isEnabled)
            .removeDuplicates()
            .sink { [weak self] isEnabled in
                guard let button = self?.statusItem?.button else { return }
                self?.updateStatusIcon(for: button, isEnabled: isEnabled)
            }
            .store(in: &cancellables)
    }

    private func updateStatusIcon(for button: NSStatusBarButton, isEnabled: Bool) {
        let symbolName = isEnabled ? "rectangle.split.2x1" : "rectangle.split.2x1.slash"
        let image = NSImage(systemSymbolName: symbolName, accessibilityDescription: "Sill")
        image?.isTemplate = true
        button.image = image
        button.alphaValue = isEnabled ? 1.0 : 0.55
    }

    @objc private func togglePopover(_ sender: Any?) {
        guard let button = statusItem?.button else { return }
        if popover.isShown {
            popover.performClose(sender)
        } else {
            appState.refreshAccessibilityStatus()
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
        }
    }
}

@main
struct SillMain {
    @MainActor
    static func main() {
        let app = NSApplication.shared
        let delegate = SillAppDelegate()
        app.delegate = delegate
        app.run()
    }
}
