# Sill — Native macOS Menu Bar Window Manager

## 1. Review of macOS Window Management Approaches & Stack Selection

### Existing Approaches
- **Snapping / Preset Managers (Rectangle, Magnet, Raycast, Loop)**: Use the public Accessibility API (`AXUIElement`) to move and resize the focused window into predefined screen zones (halves, thirds, quarters, center, maximize, display transfer). Works with SIP enabled, no private APIs, low risk across macOS releases, and coexists cleanly with macOS Spaces and Stage Manager.
- **Dynamic Tiling (Amethyst, yabai, AeroSpace)**:
  - *Amethyst* layers tiling layouts over `AXUIElement`, which can fight native Spaces/Stage Manager animations.
  - *yabai* relies on private SkyLight/CGS APIs and a Scripting Addition (requiring SIP to be partially disabled for full functionality).
  - *AeroSpace* simulates i3-style virtual workspaces via `AXUIElement` without disabling SIP, at the cost of a heavier workflow model.

### macOS Platform Constraints
- **`AXUIElement` (ApplicationServices)**: Standard public API for reading/writing third-party window frames (`kAXPositionAttribute`, `kAXSizeAttribute`, `kAXMinimumSizeAttribute`). Uses a **top-left origin** global coordinate space (primary display top-left `(0, 0)`, Y increasing downward), whereas `NSScreen.frame` / `NSScreen.visibleFrame` use a **bottom-left origin** (Y increasing upward).
- **`CGWindowListCopyWindowInfo`**: Read-only window enumeration; cannot move or resize windows.
- **App Sandbox**: Sandboxed apps cannot control arbitrary third-party windows via Accessibility. Sill runs **non-sandboxed** (standard for macOS window managers) and explicitly checks/requests Accessibility permission via `AXIsProcessTrustedWithOptions`.
- **Global Hotkeys**: Carbon `RegisterEventHotKey` does not require Input Monitoring permission (unlike `CGEventTap`), is lightweight, and reports registration conflicts via `OSStatus`.
- **Notch, Dock, Menu Bar, Stage Manager**: `NSScreen.visibleFrame` excludes the menu bar (including the notch), Dock, and Stage Manager strip; `safeAreaInsets.top` provides explicit notch inset verification.

### Selected Stack
- **Language**: Swift 6 (strict concurrency, `Sendable` value types).
- **Build & Project Format**: Swift Package Manager (`Package.swift`) with:
  - `SillCore`: Pure domain library (geometry, coordinate conversion, layout engine, hotkey/config validation) with zero AppKit/Carbon/AX dependencies.
  - `SillApp`: Native macOS menu bar executable (`NSStatusItem` + SwiftUI popover + `AXUIElement` window controller + Carbon hotkey manager).
  - `SillCoreTests`: Unit test suite using Swift Testing (`Testing`).
  - `scripts/build_app.sh`: Packages a native `.app` bundle with `Info.plist` (`LSUIElement = true`).
- **Rationale**: Fastest feedback loop (`swift test` runs in <1s), works out of the box with Apple Command Line Tools and opens natively in Xcode, clean isolation of pure domain logic from macOS system APIs.

## 2. Naming Decision

Candidates evaluated (checked against Rectangle, Magnet, Amethyst, Raycast, AeroSpace, yabai, Moom, Loop, Swish, Tiles):
1. **Sill** *(Selected)* — 4 letters, architectural ("window sill"), crisp, memorable, no WM conflict.
2. **Miter** — precise corner framing joint.
3. **Lintel** — architectural beam above a window.
4. **Kadr** — short, punchy ("frame").
5. **Trellis** — evokes structured grid/lattice.
6. **Panesmith** — descriptive and playful.

**Identity**:
- Name: **Sill**
- Bundle ID: `com.sill.windowmanager`
- Branch: `feat/sill-menu-bar-wm`
