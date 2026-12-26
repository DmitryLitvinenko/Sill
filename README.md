# Sill

Native macOS menu bar window manager (`com.sill.windowmanager`) written in Swift 6 using AppKit (`NSStatusItem`), SwiftUI, Accessibility API (`AXUIElement`), and Carbon global hotkeys (`RegisterEventHotKey`).

- **Platform**: macOS 13.0+ (Apple Silicon)
- **Version**: `1.3.0`
- **License**: [MIT](LICENSE)
- **Author**: Dmitrijs Litvinenko

---

## Features

### Multi-Window Tiling & Grid Modes
- **Live On-Screen Window Counter**: Displays how many movable windows are currently open on the active display.
- **Tile All (Auto Grid)**: Arranges every window on the active screen into a balanced grid (`1×1`, `2×1`, `3×1`, `2×2`, `3+2`, etc.).
- **Split by 2 / Split by 3**: Distributes all on-screen windows cleanly across 2 or 3 columns.
- **Main + Stack**: Gives 60% of the screen on the left to the focused window and stacks remaining windows on the right.
- **Swap / Rotate Grid**: Cyclically rotates all windows through their current grid slots in one click.

### Interactive Window Modes
- **In-App Updates (GitHub Releases)**: Built-in **Check for Updates…** button and automatic update banner in the menu bar popover — downloads the latest verified `.zip` release from GitHub, replaces `Sill.app`, and relaunches automatically.
- **Live Hover Preview Overlay**: Hovering over **Main + Stack**, **Tile All**, **Split by 2/3**, **Saved Layouts**, or any classic preset highlights each target zone directly on screen with app names before you click.
- **Elastic Resize (Linked Edges)**: When enabled, resizing or pushing one window automatically shrinks or expands touching neighboring windows along the shared border — respecting each window's `minimumSize` and screen bounds (zero CPU overhead when idle).
- **Swap Mode (Drag to Swap)**: When enabled, dragging a window and dropping it over another window instantly swaps their exact grid slots.

### Saved Window Layouts
- **Save Current Layout**: Captures all open windows on the active display (app bundle IDs, window titles, and relative screen positions).
- **One-Click Restore**: Restores every saved window back to its exact slot — automatically unminimizing Dock windows, unhiding hidden apps, and launching closed apps.
- **Inline Rename & Delete**: Rename or delete saved layouts directly inside the menu bar popover.

### Classic Snapping & Multi-Monitor Support
- **Tabbed Menu Bar Popover**:
  - **Main**: Multi-window tiling, Saved Layouts, Halves, Center, Maximize, Previous/Next Display.
  - **Thirds & Quarters**: First/Center/Last Third, First/Last Two Thirds, and all four Quarters.
- **Display-Aware Geometry**: Respects `visibleFrame` (menu bar, Dock, Stage Manager), MacBook notch (`safeAreaInsets.top`), `AXMinimumSize`, non-movable and non-resizable windows, and multi-monitor coordinate conversion.
- **Conflict-Validated Global Hotkeys**: Uses Carbon `RegisterEventHotKey` (no Input Monitoring permission required), skips reserved macOS shortcuts and duplicates, and can be toggled on/off anytime.

---

## Default Keyboard Shortcuts

| Action | Shortcut |
| --- | --- |
| Left / Right / Top / Bottom Half | `⌃⌥←` / `⌃⌥→` / `⌃⌥↑` / `⌃⌥↓` |
| First / Center / Last Third | `⌃⌥D` / `⌃⌥F` / `⌃⌥G` |
| First / Last Two Thirds | `⌃⌥E` / `⌃⌥T` |
| Quarters (TL / TR / BL / BR) | `⌃⌥U` / `⌃⌥I` / `⌃⌥J` / `⌃⌥K` |
| Center / Maximize | `⌃⌥C` / `⌃⌥↩` |
| Previous / Next Display | `⌃⌥⌘←` / `⌃⌥⌘→` |

---

## Build, Test & Run

```bash
# Run the full unit test suite (Swift Testing, Swift 6, -warnings-as-errors)
./scripts/test.sh

# Build & ad-hoc sign dist/Sill.app
./scripts/build_app.sh

# Launch Sill
open dist/Sill.app
```

### Accessibility Permission
Sill requires **Accessibility** access (`System Settings → Privacy & Security → Accessibility`) to move and resize windows of other applications.
- On first launch, click **Open Settings** in the Sill popover, enable **Sill**, then click **Check Again**.
- Because local builds use ad-hoc signing (`codesign --sign -`), macOS TCC may require re-enabling after rebuilding a new binary. You can reset the cached entry anytime with:
  ```bash
  tccutil reset Accessibility com.sill.windowmanager
  ```

---

## Project Architecture

```text
Sill/
├── Package.swift                  # SwiftPM manifest (Swift 6, macOS 13+)
├── Sources/
│   ├── SillCore/                  # Pure, zero-AppKit domain logic (100% unit-tested)
│   │   ├── Geometry.swift         # Rect, Display, usableFrame, AppKit <-> AX conversion
│   │   ├── WindowModel.swift      # WindowSnapshot, LayoutResult, SkipReason
│   │   ├── LayoutEngine.swift     # Halves, Thirds, Quarters, Center, Maximize, Multi-monitor
│   │   ├── MultiWindowLayoutEngine.swift # Tile All, Split by 2/3, Main + Stack
│   │   ├── CoupledResizeEngine.swift     # Elastic Resize neighbor calculation
│   │   ├── WindowSwapEngine.swift        # Drag-to-swap & grid rotation
│   │   ├── SavedLayout.swift             # Window layout capture & restore matching
│   │   └── HotkeyConfig.swift            # Hotkey parser, validator, JSON config codec
│   └── SillApp/                   # Native macOS menu bar application
│       ├── Main.swift
│       ├── MenuBarPopoverView.swift
│       ├── SillAppState.swift
│       ├── AccessibilityPermissionManager.swift
│       ├── AccessibilityWindowController.swift
│       ├── ElasticResizeMonitor.swift
│       └── GlobalHotkeyManager.swift
├── Tests/SillCoreTests/           # 52 Swift Testing unit tests
├── Resources/Info.plist           # LSUIElement = true, com.sill.windowmanager
├── scripts/
│   ├── test.sh
│   └── build_app.sh
└── docs/DESIGN.md                 # macOS WM review & architecture notes
```

Configuration is persisted at `~/Library/Application Support/Sill/config.json`.

---

## Author & License

Created by **Dmitrijs Litvinenko**.  
Released under the [MIT License](LICENSE).
