import SillCore
import SwiftUI

public struct MenuBarPopoverView: View {
    @ObservedObject var state: SillAppState

    @State private var isCreatingPreset = false
    @State private var draftName = ""
    @State private var draftX = 0.0
    @State private var draftY = 0.0
    @State private var draftWidth = 0.7
    @State private var draftHeight = 1.0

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

                    customPresetsSection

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

    private var customPresetsSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Custom Presets")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    withAnimation(.easeInOut(duration: 0.15)) {
                        isCreatingPreset.toggle()
                    }
                } label: {
                    Label(isCreatingPreset ? "Close" : "New", systemImage: isCreatingPreset ? "xmark" : "plus")
                        .font(.caption2.weight(.medium))
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)
            }
            .padding(.horizontal, 4)

            if isCreatingPreset {
                customPresetEditor
            }

            if state.config.customPresets.isEmpty && !isCreatingPreset {
                Text("Create your own zone or capture an active window.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
            } else {
                ForEach(state.config.customPresets) { preset in
                    HStack(spacing: 6) {
                        Button {
                            state.apply(customPreset: preset)
                        } label: {
                            HStack(spacing: 6) {
                                presetMiniPreview(
                                    x: preset.xFraction,
                                    y: preset.yFraction,
                                    w: preset.widthFraction,
                                    h: preset.heightFraction,
                                    width: 22,
                                    height: 14
                                )
                                Text(preset.name)
                                    .lineLimit(1)
                                Spacer()
                                Text(preset.summaryLabel)
                                    .font(.caption2.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                            .contentShape(Rectangle())
                            .padding(.horizontal, 6)
                            .padding(.vertical, 4)
                        }
                        .buttonStyle(.plain)
                        .disabled(!state.config.isEnabled)

                        Button {
                            state.deleteCustomPreset(id: preset.id)
                        } label: {
                            Image(systemName: "trash")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .help("Delete preset")
                    }
                }
            }
        }
    }

    private var customPresetEditor: some View {
        VStack(alignment: .leading, spacing: 6) {
            TextField("Preset name (e.g. Coding 70%)", text: $draftName)
                .textFieldStyle(.roundedBorder)
                .font(.caption)

            HStack(spacing: 8) {
                presetMiniPreview(
                    x: draftX,
                    y: draftY,
                    w: draftWidth,
                    h: draftHeight,
                    width: 64,
                    height: 40
                )

                VStack(alignment: .leading, spacing: 4) {
                    Button {
                        if let captured = state.captureCurrentWindowPreset(name: draftName) {
                            draftName = captured.name
                            draftX = captured.xFraction
                            draftY = captured.yFraction
                            draftWidth = captured.widthFraction
                            draftHeight = captured.heightFraction
                        }
                    } label: {
                        Label("Capture Window", systemImage: "viewfinder")
                            .font(.caption2)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)

                    Text("X:\(Int((draftX * 100).rounded()))% Y:\(Int((draftY * 100).rounded()))%  \(Int((draftWidth * 100).rounded()))%×\(Int((draftHeight * 100).rounded()))%")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }

            fractionSlider(
                label: "X",
                value: Binding(
                    get: { draftX },
                    set: { newX in
                        draftX = min(max(newX, 0), 0.9)
                        if draftX + draftWidth > 1.0 {
                            draftWidth = max(0.1, ((1.0 - draftX) * 20).rounded() / 20)
                        }
                    }
                ),
                range: 0...0.9
            )
            fractionSlider(
                label: "Y",
                value: Binding(
                    get: { draftY },
                    set: { newY in
                        draftY = min(max(newY, 0), 0.9)
                        if draftY + draftHeight > 1.0 {
                            draftHeight = max(0.1, ((1.0 - draftY) * 20).rounded() / 20)
                        }
                    }
                ),
                range: 0...0.9
            )
            fractionSlider(
                label: "W",
                value: Binding(
                    get: { draftWidth },
                    set: { newW in
                        draftWidth = min(max(newW, 0.1), 1.0)
                        if draftX + draftWidth > 1.0 {
                            draftX = max(0, ((1.0 - draftWidth) * 20).rounded() / 20)
                        }
                    }
                ),
                range: 0.1...1.0
            )
            fractionSlider(
                label: "H",
                value: Binding(
                    get: { draftHeight },
                    set: { newH in
                        draftHeight = min(max(newH, 0.1), 1.0)
                        if draftY + draftHeight > 1.0 {
                            draftY = max(0, ((1.0 - draftHeight) * 20).rounded() / 20)
                        }
                    }
                ),
                range: 0.1...1.0
            )

            HStack {
                Spacer()
                Button("Cancel") {
                    isCreatingPreset = false
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)

                Button("Save Preset") {
                    let finalName = draftName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        ? "Preset \(state.config.customPresets.count + 1)"
                        : draftName.trimmingCharacters(in: .whitespacesAndNewlines)
                    let preset = CustomPreset(
                        name: finalName,
                        xFraction: draftX,
                        yFraction: draftY,
                        widthFraction: draftWidth,
                        heightFraction: draftHeight
                    )
                    if state.saveCustomPreset(preset) {
                        draftName = ""
                        isCreatingPreset = false
                    }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.mini)
            }
        }
        .padding(8)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(Color.primary.opacity(0.05))
        )
    }

    private func fractionSlider(label: String, value: Binding<Double>, range: ClosedRange<Double>) -> some View {
        HStack(spacing: 6) {
            Text(label)
                .font(.caption2.monospaced())
                .frame(width: 14, alignment: .leading)
            Slider(value: value, in: range, step: 0.05)
                .controlSize(.mini)
            Text("\(Int((value.wrappedValue * 100).rounded()))%")
                .font(.caption2.monospacedDigit())
                .frame(width: 30, alignment: .trailing)
        }
    }

    private func presetMiniPreview(
        x: Double,
        y: Double,
        w: Double,
        h: Double,
        width: CGFloat,
        height: CGFloat
    ) -> some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 3)
                .strokeBorder(Color.secondary.opacity(0.45), lineWidth: 1)
                .background(RoundedRectangle(cornerRadius: 3).fill(Color.secondary.opacity(0.08)))
            RoundedRectangle(cornerRadius: 2)
                .fill(Color.accentColor.opacity(0.75))
                .frame(width: max(4, width * w), height: max(4, height * h))
                .offset(x: width * x, y: height * y)
        }
        .frame(width: width, height: height)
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
                "Elastic Resize (Linked Edges)",
                isOn: Binding(
                    get: { state.config.elasticResizeEnabled },
                    set: { state.setElasticResizeEnabled($0) }
                )
            )
            .toggleStyle(.switch)
            .controlSize(.small)
            .disabled(!state.config.isEnabled)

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
