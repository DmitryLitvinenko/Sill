import AppKit
import SillCore
import SwiftUI

public struct PreviewSlot: Equatable, Sendable {
    public let frame: Rect // Accessibility top-left coordinates
    public let label: String
    public let isPrimary: Bool

    public init(frame: Rect, label: String, isPrimary: Bool = false) {
        self.frame = frame
        self.label = label
        self.isPrimary = isPrimary
    }
}

private struct PreviewSlotOverlayView: View {
    let label: String
    let isPrimary: Bool

    var body: some View {
        let tint: Color = isPrimary ? .accentColor : .teal
        ZStack {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(tint.opacity(isPrimary ? 0.22 : 0.16))
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(tint.opacity(0.9), lineWidth: isPrimary ? 3 : 2)

            Text(label)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(
                    Capsule()
                        .fill(tint.opacity(0.92))
                )
                .shadow(color: .black.opacity(0.25), radius: 4, y: 1)
                .padding(8)
        }
        .padding(3)
    }
}

/// Renders non-interactive floating highlight windows on screen while hovering layout buttons.
@MainActor
public final class LayoutPreviewOverlayController {
    private var windows: [NSWindow] = []

    public init() {}

    public func show(slots: [PreviewSlot]) {
        guard !slots.isEmpty,
              let primaryHeight = NSScreen.screens.first?.frame.height
        else {
            hide()
            return
        }

        ensureWindowPool(count: slots.count)

        for (index, slot) in slots.enumerated() {
            let appKitRect = CoordinateConverter.accessibilityToAppKit(
                slot.frame,
                primaryDisplayHeight: Double(primaryHeight)
            )
            let nsRect = NSRect(
                x: appKitRect.x,
                y: appKitRect.y,
                width: max(40, appKitRect.width),
                height: max(40, appKitRect.height)
            )

            let window = windows[index]
            window.contentViewController = NSHostingController(
                rootView: PreviewSlotOverlayView(label: slot.label, isPrimary: slot.isPrimary)
            )
            window.setFrame(nsRect, display: true)
            window.orderFrontRegardless()
        }

        if windows.count > slots.count {
            for index in slots.count..<windows.count {
                windows[index].orderOut(nil)
            }
        }
    }

    public func hide() {
        for window in windows {
            window.orderOut(nil)
        }
    }

    private func ensureWindowPool(count: Int) {
        while windows.count < count {
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 100, height: 100),
                styleMask: .borderless,
                backing: .buffered,
                defer: false
            )
            window.isOpaque = false
            window.backgroundColor = .clear
            window.hasShadow = false
            window.ignoresMouseEvents = true
            window.level = .floating
            window.collectionBehavior = [.canJoinAllSpaces, .transient, .ignoresCycle]
            windows.append(window)
        }
    }
}
