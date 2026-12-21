import Foundation
import Testing
@testable import SillCore

@Suite("SavedLayout Capture, Matching & Restore")
struct SavedLayoutTests {
    let display = Display(
        id: "main",
        name: "Built-in Display",
        frame: Rect(x: 0, y: 0, width: 1440, height: 900),
        visibleFrame: Rect(x: 0, y: 25, width: 1440, height: 825),
        safeAreaInsets: .zero
    )

    @Test("Captures current windows as relative fractions and restores them onto display")
    func captureAndRestoreSameDisplay() {
        let liveWindows = [
            LiveWindowDescriptor(
                id: "w1",
                bundleIdentifier: "com.apple.Safari",
                appName: "Safari",
                windowTitle: "Docs",
                snapshot: WindowSnapshot(frame: Rect(x: 0, y: 25, width: 720, height: 825))
            ),
            LiveWindowDescriptor(
                id: "w2",
                bundleIdentifier: "com.apple.Terminal",
                appName: "Terminal",
                windowTitle: "zsh",
                snapshot: WindowSnapshot(frame: Rect(x: 720, y: 25, width: 720, height: 825))
            )
        ]

        let layout = SavedLayoutEngine.capture(
            id: "layout-1",
            name: "Work Setup",
            windows: liveWindows,
            display: display
        )

        #expect(layout.name == "Work Setup")
        #expect(layout.entries.count == 2)
        #expect(layout.entries[0].bundleIdentifier == "com.apple.Safari")
        #expect(layout.entries[0].xFraction == 0.0)
        #expect(layout.entries[0].widthFraction == 0.5)
        #expect(layout.entries[1].bundleIdentifier == "com.apple.Terminal")
        #expect(layout.entries[1].xFraction == 0.5)

        // Move windows elsewhere, then compute restore plan
        let scrambled = [
            LiveWindowDescriptor(
                id: "w1",
                bundleIdentifier: "com.apple.Safari",
                appName: "Safari",
                windowTitle: "Docs",
                snapshot: WindowSnapshot(frame: Rect(x: 200, y: 200, width: 400, height: 400))
            ),
            LiveWindowDescriptor(
                id: "w2",
                bundleIdentifier: "com.apple.Terminal",
                appName: "Terminal",
                windowTitle: "zsh",
                snapshot: WindowSnapshot(frame: Rect(x: 300, y: 150, width: 500, height: 300))
            )
        ]

        let plan = SavedLayoutEngine.restorePlan(
            for: layout,
            liveWindows: scrambled,
            display: display
        )

        #expect(plan.placements == [
            WindowPlacement(windowID: "w1", frame: Rect(x: 0, y: 25, width: 720, height: 825)),
            WindowPlacement(windowID: "w2", frame: Rect(x: 720, y: 25, width: 720, height: 825))
        ])
        #expect(plan.missingBundleIdentifiers.isEmpty)
    }

    @Test("Matches multiple windows of the same app by title first, then index, and reports missing apps")
    func matchesMultipleWindowsAndMissingApps() {
        let layout = SavedLayout(
            id: "l2",
            name: "Multi Safari",
            entries: [
                SavedWindowEntry(
                    bundleIdentifier: "com.apple.Safari",
                    appName: "Safari",
                    windowTitle: "GitHub",
                    windowIndexInApp: 0,
                    xFraction: 0.0,
                    yFraction: 0.0,
                    widthFraction: 0.5,
                    heightFraction: 1.0
                ),
                SavedWindowEntry(
                    bundleIdentifier: "com.apple.Safari",
                    appName: "Safari",
                    windowTitle: "Mail",
                    windowIndexInApp: 1,
                    xFraction: 0.5,
                    yFraction: 0.0,
                    widthFraction: 0.5,
                    heightFraction: 1.0
                ),
                SavedWindowEntry(
                    bundleIdentifier: "com.microsoft.VSCode",
                    appName: "VS Code",
                    windowTitle: "Sill",
                    windowIndexInApp: 0,
                    xFraction: 0.0,
                    yFraction: 0.0,
                    widthFraction: 1.0,
                    heightFraction: 1.0
                )
            ]
        )

        let live = [
            LiveWindowDescriptor(
                id: "safari-b",
                bundleIdentifier: "com.apple.Safari",
                appName: "Safari",
                windowTitle: "Mail",
                snapshot: WindowSnapshot(frame: Rect(x: 0, y: 25, width: 400, height: 400))
            ),
            LiveWindowDescriptor(
                id: "safari-a",
                bundleIdentifier: "com.apple.Safari",
                appName: "Safari",
                windowTitle: "GitHub",
                snapshot: WindowSnapshot(frame: Rect(x: 100, y: 25, width: 400, height: 400))
            )
        ]

        let plan = SavedLayoutEngine.restorePlan(for: layout, liveWindows: live, display: display)
        #expect(plan.placements == [
            WindowPlacement(windowID: "safari-a", frame: Rect(x: 0, y: 25, width: 720, height: 825)),
            WindowPlacement(windowID: "safari-b", frame: Rect(x: 720, y: 25, width: 720, height: 825))
        ])
        #expect(plan.missingBundleIdentifiers == ["com.microsoft.VSCode"])
    }

    @Test("Matches minimized windows even when macOS reports isMovable as false while minimized")
    func matchesMinimizedNonMovableWindows() {
        let layout = SavedLayout(
            id: "l3",
            name: "With Minimized",
            entries: [
                SavedWindowEntry(
                    bundleIdentifier: "com.apple.Terminal",
                    appName: "Terminal",
                    windowTitle: "Build",
                    windowIndexInApp: 0,
                    xFraction: 0.0,
                    yFraction: 0.0,
                    widthFraction: 0.5,
                    heightFraction: 1.0
                )
            ]
        )

        let live = [
            LiveWindowDescriptor(
                id: "min-term",
                bundleIdentifier: "com.apple.Terminal",
                appName: "Terminal",
                windowTitle: "Build",
                isMinimized: true,
                snapshot: WindowSnapshot(
                    frame: Rect(x: 0, y: 0, width: 0, height: 0),
                    isMovable: false,
                    isResizable: false
                )
            )
        ]

        let plan = SavedLayoutEngine.restorePlan(for: layout, liveWindows: live, display: display)
        #expect(plan.placements == [
            WindowPlacement(windowID: "min-term", frame: Rect(x: 0, y: 25, width: 720, height: 825))
        ])
        #expect(plan.missingBundleIdentifiers.isEmpty)
    }
}

@Suite("WindowSwapEngine Grid Swapping & Rotation")
struct WindowSwapEngineTests {
    private func win(id: String, x: Double, y: Double, w: Double, h: Double, movable: Bool = true) -> ManagedWindow {
        ManagedWindow(
            id: id,
            snapshot: WindowSnapshot(
                frame: Rect(x: x, y: y, width: w, height: h),
                isMovable: movable,
                isResizable: true
            )
        )
    }

    @Test("Dropping a dragged window onto another window swaps their original grid slots")
    func swapOnDropSwapsTwoWindows() {
        let engine = WindowSwapEngine()
        let leftOrig = Rect(x: 0, y: 25, width: 720, height: 825)
        let rightWin = win(id: "right", x: 720, y: 25, w: 720, h: 825)
        // User dragged left window so its center (x=1000, y=400) lands inside rightWin
        let dropped = Rect(x: 640, y: 25, width: 720, height: 825)

        let placements = engine.swapOnDrop(
            draggedID: "left",
            originalFrame: leftOrig,
            droppedFrame: dropped,
            otherWindows: [rightWin]
        )

        #expect(placements == [
            WindowPlacement(windowID: "left", frame: Rect(x: 720, y: 25, width: 720, height: 825)),
            WindowPlacement(windowID: "right", frame: Rect(x: 0, y: 25, width: 720, height: 825))
        ])
    }

    @Test("Dropping a window outside any other window produces no swap")
    func swapOnDropOutsideDoesNothing() {
        let engine = WindowSwapEngine()
        let leftOrig = Rect(x: 0, y: 25, width: 400, height: 400)
        let farWin = win(id: "far", x: 900, y: 25, w: 400, h: 400)
        let dropped = Rect(x: 100, y: 25, width: 400, height: 400)

        let placements = engine.swapOnDrop(
            draggedID: "left",
            originalFrame: leftOrig,
            droppedFrame: dropped,
            otherWindows: [farWin]
        )
        #expect(placements.isEmpty)
    }

    @Test("Rotate cycles all movable windows to the next window's frame")
    func rotateFramesCyclesGridSlots() {
        let engine = WindowSwapEngine()
        let w1 = win(id: "w1", x: 0, y: 25, w: 480, h: 825)
        let w2 = win(id: "w2", x: 480, y: 25, w: 480, h: 825)
        let w3 = win(id: "w3", x: 960, y: 25, w: 480, h: 825)

        let placements = engine.rotateFrames(windows: [w1, w2, w3])
        #expect(placements == [
            WindowPlacement(windowID: "w1", frame: w2.snapshot.frame),
            WindowPlacement(windowID: "w2", frame: w3.snapshot.frame),
            WindowPlacement(windowID: "w3", frame: w1.snapshot.frame)
        ])
    }
}
