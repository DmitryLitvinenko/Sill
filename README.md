# Sill

Native macOS menu bar window manager (`com.sill.windowmanager`) built with Swift 6, AppKit (`NSStatusItem`), SwiftUI, Accessibility API (`AXUIElement`), and Carbon global hotkeys (`RegisterEventHotKey`).

## Features (MVP)
- **Menu Bar Popover (`NSStatusItem`)**: Quick access to Halves, Thirds, Quarters, Center, Maximize, and Next/Previous Display presets.
- **Accessibility Permission Handling**: Live trust status, one-click prompt & System Settings deep-link, graceful degradation when permission is not granted.
- **Global Hotkeys**: Conflict-validated Carbon hotkeys with instant pause/disable toggles.
- **Display & Edge-Case Aware**: Respects `visibleFrame` (menu bar, Dock, Stage Manager), MacBook notch (`safeAreaInsets.top`), multi-monitor coordinate conversion, `AXMinimumSize`, non-movable and non-resizable windows.

## Default Shortcuts
| Preset | Shortcut |
| --- | --- |
| Left / Right / Top / Bottom Half | `⌃⌥←` / `⌃⌥→` / `⌃⌥↑` / `⌃⌥↓` |
| First / Center / Last Third | `⌃⌥D` / `⌃⌥F` / `⌃⌥G` |
| First / Last Two Thirds | `⌃⌥E` / `⌃⌥T` |
| Quarters (TL / TR / BL / BR) | `⌃⌥U` / `⌃⌥I` / `⌃⌥J` / `⌃⌥K` |
| Center / Maximize | `⌃⌥C` / `⌃⌥↩` |
| Previous / Next Display | `⌃⌥⌘←` / `⌃⌥⌘→` |

## Build & Test
```bash
# Run unit tests (Swift Testing, Swift 6, -warnings-as-errors)
./scripts/test.sh

# Build native macOS app bundle (dist/Sill.app)
./scripts/build_app.sh

# Launch Sill
open dist/Sill.app
```

> See [docs/DESIGN.md](docs/DESIGN.md) for architecture decisions and macOS WM review notes.
