import SillCore
import SwiftUI

public struct MenuBarPopoverView: View {
    @ObservedObject var state: SillAppState

    public init(state: SillAppState) {
        self.state = state
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            headerSection

            if !state.isAccessibilityTrusted {
                accessibilityBanner
            }

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    allWindowsSection

                    Divider()

                    presetGroup(
                        title: "Halves",
                        presets: [.leftHalf, .rightHalf, .topHalf, .bottomHalf]
                    )
                    presetGroup(
                        title: "Thirds",
                        presets: [.firstThird, .centerThird, .lastThird, .firstTwoThirds, .lastTwoThirds]
                    )
                    presetGroup(
                        title: "Quarters",
                        presets: [.topLeftQuarter, .topRightQuarter, .bottomLeftQuarter, .bottomRightQuarter]
                    )
                    presetGroup(
                        title: "Position & Displays",
                        presets: [.center, .maximize, .previousDisplay, .nextDisplay]
                    )
                }
            }
            .frame(maxHeight: 300)

            Divider()

            controlsSection

            if let status = state.lastStatusMessage {
                Text(status)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
        .padding(12)
        .frame(width: 280)
        .onAppear {
            state.refreshAccessibilityStatus()
        }
    }

    private var headerSection: some View {
        HStack {
            Label("Sill", systemImage: "rectangle.split.2x1")
                .font(.headline)
            Spacer()
            Text(state.config.isEnabled ? "Active" : "Paused")
                .font(.caption.weight(.medium))
                .padding(.horizontal, 8)
                .padding(.vertical, 2)
                .background(
                    Capsule().fill(state.config.isEnabled ? Color.green.opacity(0.18) : Color.orange.opacity(0.2))
                )
                .foregroundStyle(state.config.isEnabled ? .green : .orange)
        }
    }

    private var accessibilityBanner: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("Accessibility Permission Needed", systemImage: "exclamationmark.triangle.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.orange)
            Text("Grant Accessibility access so Sill can move and resize windows.")
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack(spacing: 8) {
                Button("Open Settings") {
                    state.requestAccessibilityPermission()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)

                Button("Check Again") {
                    state.refreshAccessibilityStatus()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
        }
        .padding(8)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(Color.orange.opacity(0.1))
        )
    }

    private var allWindowsSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("All Windows on Screen")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(state.windowsOnActiveDisplay) \(state.windowsOnActiveDisplay == 1 ? "window" : "windows")")
                    .font(.caption2.monospacedDigit())
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Color.accentColor.opacity(0.14)))
                    .foregroundStyle(Color.accentColor)
            }
            .padding(.horizontal, 4)

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 6) {
                arrangeButton(
                    title: "Tile All",
                    symbol: "square.grid.2x2",
                    mode: .tileAllAuto
                )
                arrangeButton(
                    title: "Split by 2",
                    symbol: "rectangle.split.2x1",
                    mode: .columns(2)
                )
                arrangeButton(
                    title: "Split by 3",
                    symbol: "rectangle.split.3x1",
                    mode: .columns(3)
                )
                arrangeButton(
                    title: "Main + Stack",
                    symbol: "sidebar.left",
                    mode: .mainAndStack
                )
            }
        }
    }

    private func arrangeButton(
        title: String,
        symbol: String,
        mode: MultiWindowArrangement
    ) -> some View {
        Button {
            state.arrangeAll(mode: mode)
        } label: {
            HStack(spacing: 5) {
                Image(systemName: symbol)
                    .font(.caption)
                Text(title)
                    .font(.caption.weight(.medium))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
            .padding(.horizontal, 6)
            .background(
                RoundedRectangle(cornerRadius: 6)
                    .fill(Color.primary.opacity(0.06))
            )
        }
        .buttonStyle(.plain)
        .disabled(!state.config.isEnabled)
    }

    private func presetGroup(title: String, presets: [LayoutPreset]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.leading, 4)

            ForEach(presets, id: \.self) { preset in
                Button {
                    state.apply(preset: preset)
                } label: {
                    HStack {
                        Image(systemName: Self.symbolName(for: preset))
                            .frame(width: 16)
                        Text(preset.displayName)
                        Spacer()
                        if let shortcut = state.config.shortcuts[preset] {
                            Text(shortcut.displayString)
                                .font(.caption.monospaced())
                                .foregroundStyle(.secondary)
                        }
                    }
                    .contentShape(Rectangle())
                    .padding(.horizontal, 6)
                    .padding(.vertical, 4)
                }
                .buttonStyle(.plain)
                .disabled(!state.config.isEnabled)
            }
        }
    }

    private var controlsSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle(
                "Enable Window Manager",
                isOn: Binding(
                    get: { state.config.isEnabled },
                    set: { state.setEnabled($0) }
                )
            )
            .toggleStyle(.switch)
            .controlSize(.small)

            Toggle(
                "Global Hotkeys",
                isOn: Binding(
                    get: { state.config.hotkeysEnabled },
                    set: { state.setHotkeysEnabled($0) }
                )
            )
            .toggleStyle(.switch)
            .controlSize(.small)
            .disabled(!state.config.isEnabled)

            if state.config.isEnabled && state.config.hotkeysEnabled {
                let skipped = state.hotkeyReport.skippedPresets.count
                let summary = skipped == 0
                    ? "\(state.hotkeyReport.registeredCount) hotkeys active"
                    : "\(state.hotkeyReport.registeredCount) active, \(skipped) skipped (conflict)"
                Text(summary)
                    .font(.caption2)
                    .foregroundStyle(skipped == 0 ? Color.secondary : Color.orange)
            }

            HStack {
                Button("Accessibility Settings…") {
                    state.openAccessibilitySettings()
                }
                .buttonStyle(.link)
                .font(.caption)

                Spacer()

                Button("Quit Sill") {
                    state.quit()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
            .padding(.top, 2)
        }
    }

    private static func symbolName(for preset: LayoutPreset) -> String {
        switch preset {
        case .leftHalf: return "rectangle.lefthalf.filled"
        case .rightHalf: return "rectangle.righthalf.filled"
        case .topHalf: return "rectangle.tophalf.filled"
        case .bottomHalf: return "rectangle.bottomhalf.filled"
        case .firstThird, .centerThird, .lastThird: return "rectangle.split.3x1"
        case .firstTwoThirds, .lastTwoThirds: return "rectangle.split.3x1.fill"
        case .topLeftQuarter, .topRightQuarter, .bottomLeftQuarter, .bottomRightQuarter:
            return "rectangle.split.2x2"
        case .center: return "rectangle.center.inset.filled"
        case .maximize: return "arrow.up.left.and.arrow.down.right"
        case .nextDisplay: return "display.and.arrow.down"
        case .previousDisplay: return "display"
        }
    }
}
