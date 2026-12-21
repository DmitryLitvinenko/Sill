import Testing
@testable import SillCore

@Suite("MultiWindowLayoutEngine Tiling")
struct MultiWindowLayoutEngineTests {
    let display = Display(
        id: "main",
        name: "Built-in Display",
        frame: Rect(x: 0, y: 0, width: 1440, height: 900),
        visibleFrame: Rect(x: 0, y: 25, width: 1440, height: 825),
        safeAreaInsets: .zero
    )

    private func makeWindow(
        id: String,
        x: Double = 100,
        y: Double = 100,
        width: Double = 500,
        height: Double = 400,
        minSize: Size? = nil,
        movable: Bool = true,
        resizable: Bool = true
    ) -> ManagedWindow {
        ManagedWindow(
            id: id,
            snapshot: WindowSnapshot(
                frame: Rect(x: x, y: y, width: width, height: height),
                minimumSize: minSize,
                isMovable: movable,
                isResizable: resizable
            )
        )
    }

    // MARK: - Tile All (Auto Grid)

    @Test("Auto grid with 1 window maximizes it")
    func autoGridSingleWindow() {
        let engine = MultiWindowLayoutEngine()
        let placements = engine.arrange(
            windows: [makeWindow(id: "w1")],
            mode: .tileAllAuto,
            display: display
        )
        #expect(placements == [
            WindowPlacement(windowID: "w1", frame: Rect(x: 0, y: 25, width: 1440, height: 825))
        ])
    }

    @Test("Auto grid with 2 windows splits screen into 2 equal columns")
    func autoGridTwoWindows() {
        let engine = MultiWindowLayoutEngine()
        let placements = engine.arrange(
            windows: [makeWindow(id: "w1"), makeWindow(id: "w2")],
            mode: .tileAllAuto,
            display: display
        )
        #expect(placements == [
            WindowPlacement(windowID: "w1", frame: Rect(x: 0, y: 25, width: 720, height: 825)),
            WindowPlacement(windowID: "w2", frame: Rect(x: 720, y: 25, width: 720, height: 825))
        ])
    }

    @Test("Auto grid with 3 windows splits screen into 3 equal columns")
    func autoGridThreeWindows() {
        let engine = MultiWindowLayoutEngine()
        let placements = engine.arrange(
            windows: [makeWindow(id: "w1"), makeWindow(id: "w2"), makeWindow(id: "w3")],
            mode: .tileAllAuto,
            display: display
        )
        #expect(placements == [
            WindowPlacement(windowID: "w1", frame: Rect(x: 0, y: 25, width: 480, height: 825)),
            WindowPlacement(windowID: "w2", frame: Rect(x: 480, y: 25, width: 480, height: 825)),
            WindowPlacement(windowID: "w3", frame: Rect(x: 960, y: 25, width: 480, height: 825))
        ])
    }

    @Test("Auto grid with 4 windows creates 2x2 grid")
    func autoGridFourWindows() {
        let engine = MultiWindowLayoutEngine()
        let windows = (1...4).map { makeWindow(id: "w\($0)") }
        let placements = engine.arrange(windows: windows, mode: .tileAllAuto, display: display)

        #expect(placements == [
            WindowPlacement(windowID: "w1", frame: Rect(x: 0, y: 25, width: 720, height: 412.5)),
            WindowPlacement(windowID: "w2", frame: Rect(x: 720, y: 25, width: 720, height: 412.5)),
            WindowPlacement(windowID: "w3", frame: Rect(x: 0, y: 437.5, width: 720, height: 412.5)),
            WindowPlacement(windowID: "w4", frame: Rect(x: 720, y: 437.5, width: 720, height: 412.5))
        ])
    }

    @Test("Auto grid with 5 windows uses 3 on top row and 2 full-width on bottom row")
    func autoGridFiveWindowsBalancedBottomRow() {
        let engine = MultiWindowLayoutEngine()
        let windows = (1...5).map { makeWindow(id: "w\($0)") }
        let placements = engine.arrange(windows: windows, mode: .tileAllAuto, display: display)

        #expect(placements.count == 5)
        // Top row: 3 windows of width 480
        #expect(placements[0].frame == Rect(x: 0, y: 25, width: 480, height: 412.5))
        #expect(placements[1].frame == Rect(x: 480, y: 25, width: 480, height: 412.5))
        #expect(placements[2].frame == Rect(x: 960, y: 25, width: 480, height: 412.5))
        // Bottom row: 2 windows sharing full width (720 each)
        #expect(placements[3].frame == Rect(x: 0, y: 437.5, width: 720, height: 412.5))
        #expect(placements[4].frame == Rect(x: 720, y: 437.5, width: 720, height: 412.5))
    }

    // MARK: - Split by 2 & Split by 3

    @Test("Split by 2 distributes 3 windows across 2 columns cleanly")
    func splitByTwoThreeWindows() {
        let engine = MultiWindowLayoutEngine()
        let windows = (1...3).map { makeWindow(id: "w\($0)") }
        let placements = engine.arrange(windows: windows, mode: .columns(2), display: display)

        // Column 0 gets 2 windows stacked? Or row-major: top row 2, bottom row 1?
        // Column-based: col 0 has w1 (full height) or w1+w2? Let's verify column-major balanced:
        // col 0: w1 (left, full height), col 1: w2 (top-right), w3 (bottom-right)
        // Wait: 3 windows in 2 columns -> col 0: 1 window (full height), col 1: 2 windows stacked (or col 0: 2, col 1: 1).
        // Putting the focused window (w1) full height in column 0 and stacking w2, w3 in column 1 is super ergonomic!
        #expect(placements == [
            WindowPlacement(windowID: "w1", frame: Rect(x: 0, y: 25, width: 720, height: 825)),
            WindowPlacement(windowID: "w2", frame: Rect(x: 720, y: 25, width: 720, height: 412.5)),
            WindowPlacement(windowID: "w3", frame: Rect(x: 720, y: 437.5, width: 720, height: 412.5))
        ])
    }

    @Test("Split by 3 places 2 windows into the first two third-columns and 4 windows into 3 columns")
    func splitByThree() {
        let engine = MultiWindowLayoutEngine()
        let twoWindows = [makeWindow(id: "w1"), makeWindow(id: "w2")]
        let twoPlacements = engine.arrange(windows: twoWindows, mode: .columns(3), display: display)
        #expect(twoPlacements == [
            WindowPlacement(windowID: "w1", frame: Rect(x: 0, y: 25, width: 480, height: 825)),
            WindowPlacement(windowID: "w2", frame: Rect(x: 480, y: 25, width: 480, height: 825))
        ])

        let fourWindows = (1...4).map { makeWindow(id: "w\($0)") }
        let fourPlacements = engine.arrange(windows: fourWindows, mode: .columns(3), display: display)
        // Col 0: w1 (full height), Col 1: w2 (full height), Col 2: w3 + w4 stacked
        #expect(fourPlacements == [
            WindowPlacement(windowID: "w1", frame: Rect(x: 0, y: 25, width: 480, height: 825)),
            WindowPlacement(windowID: "w2", frame: Rect(x: 480, y: 25, width: 480, height: 825)),
            WindowPlacement(windowID: "w3", frame: Rect(x: 960, y: 25, width: 480, height: 412.5)),
            WindowPlacement(windowID: "w4", frame: Rect(x: 960, y: 437.5, width: 480, height: 412.5))
        ])
    }

    // MARK: - Main + Stack

    @Test("Main + Stack gives 60% left to first window and stacks remaining windows on the right")
    func mainAndStack() {
        let engine = MultiWindowLayoutEngine()
        let windows = (1...3).map { makeWindow(id: "w\($0)") }
        let placements = engine.arrange(windows: windows, mode: .mainAndStack, display: display)

        #expect(placements == [
            WindowPlacement(windowID: "w1", frame: Rect(x: 0, y: 25, width: 864, height: 825)),
            WindowPlacement(windowID: "w2", frame: Rect(x: 864, y: 25, width: 576, height: 412.5)),
            WindowPlacement(windowID: "w3", frame: Rect(x: 864, y: 437.5, width: 576, height: 412.5))
        ])
    }

    // MARK: - Edge Cases & Gaps

    @Test("Skips non-movable windows and applies windowGap cleanly")
    func skipsNonMovableAndAppliesGap() {
        let engine = MultiWindowLayoutEngine()
        let windows = [
            makeWindow(id: "w1"),
            makeWindow(id: "fixed", movable: false),
            makeWindow(id: "w2")
        ]
        let config = LayoutConfiguration(windowGap: 12, centerRatio: 0.7)
        let placements = engine.arrange(windows: windows, mode: .columns(2), display: display, config: config)

        #expect(placements == [
            WindowPlacement(windowID: "w1", frame: Rect(x: 12, y: 37, width: 702, height: 801)),
            WindowPlacement(windowID: "w2", frame: Rect(x: 726, y: 37, width: 702, height: 801))
        ])
    }

    @Test("Returns empty placements for empty window list or invalid display bounds")
    func emptyOrInvalidDisplay() {
        let engine = MultiWindowLayoutEngine()
        #expect(engine.arrange(windows: [], mode: .tileAllAuto, display: display).isEmpty)

        let broken = Display(
            id: "broken",
            name: "Broken",
            frame: Rect(x: 0, y: 0, width: 100, height: 100),
            visibleFrame: Rect(x: 0, y: 0, width: 0, height: 0),
            safeAreaInsets: .zero
        )
        #expect(engine.arrange(windows: [makeWindow(id: "w1")], mode: .tileAllAuto, display: broken).isEmpty)
    }
}
