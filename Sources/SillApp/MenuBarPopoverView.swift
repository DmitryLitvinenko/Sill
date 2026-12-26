import SillCore
import SwiftUI

private enum PopoverTab: String, CaseIterable {
    case main = "Main"
    case more = "Thirds & Quarters"
}

public struct MenuBarPopoverView: View {
    @ObservedObject var state: SillAppState

    @State private var selectedTab: PopoverTab = .main
    @State private var newLayoutName = ""
    @State private var renamingLayoutID: String?
    @State private var renameDraft = ""

    public init(state: SillAppState) {
        self.state = state
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            headerSection

            if let update = state.availableUpdate {
                updateBanner(for: update)
            }

            if !state.isAccessibilityTrusted {
                accessibilityBanner
            }

            Picker("", selection: $selectedTab) {
                ForEach(PopoverTab.allCases, id: \.self) { tab in
                    Text(tab.rawValue).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    switch selectedTab {
                    case .main:
                        allWindowsSection
                        Divider()
                        savedLayoutsSection
                        Divider()
                        presetGroup(
                            title: "Halves",
                            presets: [.leftHalf, .rightHalf, .topHalf, .bottomHalf]
                        )
                        presetGroup(
                            title: "Position & Displays",
                            presets: [.center, .maximize, .previousDisplay, .nextDisplay]
                        )
                    case .more:
                        presetGroup(
                            title: "Thirds",
                            presets: [.firstThird, .centerThird, .lastThird, .firstTwoThirds, .lastTwoThirds]
                        )
                        Divider()
                        presetGroup(
                            title: "Quarters",
                            presets: [.topLeftQuarter, .topRightQuarter, .bottomLeftQuarter, .bottomRightQuarter]
                        )
                    }
                }
            }
            .frame(maxHeight: 330)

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
        .frame(width: 296)
        .onAppear {
            state.refreshAccessibilityStatus()
        }
        .onDisappear {
            state.hidePreview()
        }
    }

    // MARK: - Header & Accessibility

    private var headerSection: some View {
        HStack {
            Label("Sill", systemImage: "rectangle.split.2x1")
                .font(.headline)
            Text("v\(state.appVersion)")
                .font(.caption2.monospacedDigit())
                .foregroundStyle(.secondary)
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

    private func updateBanner(for release: UpdateReleaseInfo) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("Update Available: v\(release.version)", systemImage: "arrow.down.circle.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.accentColor)
            HStack(spacing: 8) {
                Button(state.isInstallingUpdate ? "Installing…" : "Install & Relaunch") {
                    state.installAvailableUpdate()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .disabled(state.isInstallingUpdate)

                if release.releasePageURL != nil {
                    Button("Notes") {
                        state.openAvailableUpdateReleasePage()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }
        }
        .padding(8)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(Color.accentColor.opacity(0.1))
        )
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

    // MARK: - All Windows & Grid Swap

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
                arrangeButton(title: "Tile All", symbol: "square.grid.2x2", mode: .tileAllAuto)
                arrangeButton(title: "Split by 2", symbol: "rectangle.split.2x1", mode: .columns(2))
                arrangeButton(title: "Split by 3", symbol: "rectangle.split.3x1", mode: .columns(3))
                arrangeButton(title: "Main + Stack", symbol: "sidebar.left", mode: .mainAndStack)
            }

            Button {
                state.rotateWindows()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(.caption)
                    Text("Swap / Rotate Windows in Grid")
                        .font(.caption.weight(.medium))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 5)
                .background(
                    RoundedRectangle(cornerRadius: 6)
                        .fill(Color.primary.opacity(0.06))
                )
            }
            .buttonStyle(.plain)
            .disabled(!state.config.isEnabled)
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
        .onHover { hovering in
            if hovering {
                state.showPreview(for: mode)
            } else {
                state.hidePreview()
            }
        }
    }

    // MARK: - Saved Layouts (Capture & Restore All Windows)

    private var savedLayoutsSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Saved Window Layouts")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 4)

            HStack(spacing: 6) {
                TextField("Name (e.g. Coding)", text: $newLayoutName)
                    .textFieldStyle(.roundedBorder)
                    .font(.caption)
                    .onSubmit {
                        saveLayout()
                    }

                Button("Save") {
                    saveLayout()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .disabled(!state.config.isEnabled)
            }

            if state.config.savedLayouts.isEmpty {
                Text("Arrange windows as you like and click Save to restore them anytime.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
            } else {
                ForEach(state.config.savedLayouts) { layout in
                    savedLayoutRow(layout)
                }
            }
        }
    }

    private func saveLayout() {
        if state.saveCurrentLayout(name: newLayoutName) {
            newLayoutName = ""
        }
    }

    @ViewBuilder
    private func savedLayoutRow(_ layout: SavedLayout) -> some View {
        if renamingLayoutID == layout.id {
            HStack(spacing: 4) {
                TextField("Layout name", text: $renameDraft)
                    .textFieldStyle(.roundedBorder)
                    .font(.caption)
                    .onSubmit {
                        commitRename(id: layout.id)
                    }
                Button {
                    commitRename(id: layout.id)
                } label: {
                    Image(systemName: "checkmark")
                        .font(.caption)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.mini)

                Button {
                    renamingLayoutID = nil
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption)
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)
            }
        } else {
            HStack(spacing: 6) {
                Button {
                    state.restoreSavedLayout(layout)
                } label: {
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 4) {
                            Image(systemName: "macwindow.on.rectangle")
                                .font(.caption)
                            Text(layout.name)
                                .font(.caption.weight(.medium))
                                .lineLimit(1)
                            Spacer()
                            Text("\(layout.entries.count)")
                                .font(.caption2.monospacedDigit())
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(Capsule().fill(Color.primary.opacity(0.08)))
                        }
                        if !layout.appSummary.isEmpty {
                            Text(layout.appSummary)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                    .contentShape(Rectangle())
                    .padding(.horizontal, 6)
                    .padding(.vertical, 4)
                    .background(
                        RoundedRectangle(cornerRadius: 6)
                            .fill(Color.primary.opacity(0.04))
                    )
                }
                .buttonStyle(.plain)
                .disabled(!state.config.isEnabled)
                .onHover { hovering in
                    if hovering {
                        state.showPreview(for: layout)
                    } else {
                        state.hidePreview()
                    }
                }

                Button {
                    renameDraft = layout.name
                    renamingLayoutID = layout.id
                } label: {
                    Image(systemName: "pencil")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("Rename layout")

                Button {
                    state.deleteSavedLayout(id: layout.id)
                } label: {
                    Image(systemName: "trash")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("Delete layout")
            }
        }
    }

    private func commitRename(id: String) {
        state.renameSavedLayout(id: id, newName: renameDraft)
        renamingLayoutID = nil
    }

    // MARK: - Presets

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
                .onHover { hovering in
                    if hovering {
                        state.showPreview(for: preset)
                    } else {
                        state.hidePreview()
                    }
                }
            }
        }
    }

    // MARK: - Footer Controls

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
                "Swap Mode (Drag to Swap)",
                isOn: Binding(
                    get: { state.config.swapModeEnabled },
                    set: { state.setSwapModeEnabled($0) }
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
                Button(state.isCheckingForUpdates ? "Checking…" : "Check for Updates…") {
                    state.checkForUpdates(silent: false)
                }
                .buttonStyle(.link)
                .font(.caption)
                .disabled(state.isCheckingForUpdates || state.isInstallingUpdate)

                Spacer()

                Button("Accessibility…") {
                    state.openAccessibilitySettings()
                }
                .buttonStyle(.link)
                .font(.caption)

                Button("Quit") {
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
