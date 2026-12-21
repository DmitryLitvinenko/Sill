import Testing
@testable import SillCore

@Suite("LayoutEngine Geometry & Presets")
struct LayoutEngineTests {
    // Standard 1440x900 display with 25pt menu bar and 50pt bottom Dock
    let standardDisplay = Display(
        id: "main",
        name: "Built-in Display",
        frame: Rect(x: 0, y: 0, width: 1440, height: 900),
        visibleFrame: Rect(x: 0, y: 25, width: 1440, height: 825),
        safeAreaInsets: EdgeInsets(top: 0, left: 0, bottom: 0, right: 0)
    )

    // MacBook Pro with 38pt notch, 60pt bottom Dock, and 180pt Stage Manager strip on the left
    let notchedStageManagerDisplay = Display(
        id: "mbp-notch",
        name: "MacBook Pro",
        frame: Rect(x: 0, y: 0, width: 1512, height: 982),
        visibleFrame: Rect(x: 180, y: 38, width: 1332, height: 884),
        safeAreaInsets: EdgeInsets(top: 38, left: 0, bottom: 0, right: 0)
    )

    let standardWindow = WindowSnapshot(
        frame: Rect(x: 200, y: 150, width: 600, height: 400),
        minimumSize: Size(width: 200, height: 150),
        isMovable: true,
        isResizable: true
    )

    // MARK: - Halves

    @Test("Left and right halves split usable frame evenly")
    func halvesHorizontal() {
        let engine = LayoutEngine()
        let left = engine.targetFrame(for: standardWindow, preset: .leftHalf, displays: [standardDisplay])
        let right = engine.targetFrame(for: standardWindow, preset: .rightHalf, displays: [standardDisplay])

        #expect(left == .applied(Rect(x: 0, y: 25, width: 720, height: 825)))
        #expect(right == .applied(Rect(x: 720, y: 25, width: 720, height: 825)))
    }

    @Test("Top and bottom halves split usable frame vertically")
    func halvesVertical() {
        let engine = LayoutEngine()
        let top = engine.targetFrame(for: standardWindow, preset: .topHalf, displays: [standardDisplay])
        let bottom = engine.targetFrame(for: standardWindow, preset: .bottomHalf, displays: [standardDisplay])

        #expect(top == .applied(Rect(x: 0, y: 25, width: 1440, height: 412.5)))
        #expect(bottom == .applied(Rect(x: 0, y: 437.5, width: 1440, height: 412.5)))
    }

    // MARK: - Thirds

    @Test("Thirds and two-thirds cover usable frame accurately")
    func thirds() {
        let engine = LayoutEngine()
        let first = engine.targetFrame(for: standardWindow, preset: .firstThird, displays: [standardDisplay])
        let center = engine.targetFrame(for: standardWindow, preset: .centerThird, displays: [standardDisplay])
        let last = engine.targetFrame(for: standardWindow, preset: .lastThird, displays: [standardDisplay])
        let firstTwo = engine.targetFrame(for: standardWindow, preset: .firstTwoThirds, displays: [standardDisplay])
        let lastTwo = engine.targetFrame(for: standardWindow, preset: .lastTwoThirds, displays: [standardDisplay])

        #expect(first == .applied(Rect(x: 0, y: 25, width: 480, height: 825)))
        #expect(center == .applied(Rect(x: 480, y: 25, width: 480, height: 825)))
        #expect(last == .applied(Rect(x: 960, y: 25, width: 480, height: 825)))
        #expect(firstTwo == .applied(Rect(x: 0, y: 25, width: 960, height: 825)))
        #expect(lastTwo == .applied(Rect(x: 480, y: 25, width: 960, height: 825)))
    }

    // MARK: - Quarters

    @Test("Quarters tile all four corners of usable frame")
    func quarters() {
        let engine = LayoutEngine()
        #expect(
            engine.targetFrame(for: standardWindow, preset: .topLeftQuarter, displays: [standardDisplay])
            == .applied(Rect(x: 0, y: 25, width: 720, height: 412.5))
        )
        #expect(
            engine.targetFrame(for: standardWindow, preset: .topRightQuarter, displays: [standardDisplay])
            == .applied(Rect(x: 720, y: 25, width: 720, height: 412.5))
        )
        #expect(
            engine.targetFrame(for: standardWindow, preset: .bottomLeftQuarter, displays: [standardDisplay])
            == .applied(Rect(x: 0, y: 437.5, width: 720, height: 412.5))
        )
        #expect(
            engine.targetFrame(for: standardWindow, preset: .bottomRightQuarter, displays: [standardDisplay])
            == .applied(Rect(x: 720, y: 437.5, width: 720, height: 412.5))
        )
    }

    // MARK: - Center & Maximize

    @Test("Maximize fills usable frame and center places window proportionally in the middle")
    func centerAndMaximize() {
        let engine = LayoutEngine()
        let maxResult = engine.targetFrame(for: standardWindow, preset: .maximize, displays: [standardDisplay])
        #expect(maxResult == .applied(Rect(x: 0, y: 25, width: 1440, height: 825)))

        let centerConfig = LayoutConfiguration(windowGap: 0, centerRatio: 0.7)
        let centerResult = engine.targetFrame(
            for: standardWindow,
            preset: .center,
            displays: [standardDisplay],
            config: centerConfig
        )
        let expectedWidth = 1440 * 0.7
        let expectedHeight = 825 * 0.7
        let expectedX = (1440 - expectedWidth) / 2
        let expectedY = 25 + (825 - expectedHeight) / 2
        #expect(centerResult == .applied(Rect(x: expectedX, y: expectedY, width: expectedWidth, height: expectedHeight)))
    }

    // MARK: - VisibleFrame, Notch, Dock, Stage Manager

    @Test("Respects visibleFrame with notch, Dock, and Stage Manager strip")
    func respectsNotchAndStageManager() {
        let engine = LayoutEngine()
        let result = engine.targetFrame(
            for: standardWindow,
            preset: .leftHalf,
            displays: [notchedStageManagerDisplay]
        )
        #expect(result == .applied(Rect(x: 180, y: 38, width: 666, height: 884)))
    }

    @Test("Defensively enforces notch safeAreaInsets.top even if visibleFrame starts at y=0")
    func enforcesNotchSafeAreaEvenWhenMenuBarHidden() {
        let autoHideNotchDisplay = Display(
            id: "mbp-autohide",
            name: "MacBook Pro AutoHide",
            frame: Rect(x: 0, y: 0, width: 1512, height: 982),
            visibleFrame: Rect(x: 0, y: 0, width: 1512, height: 982),
            safeAreaInsets: EdgeInsets(top: 38, left: 0, bottom: 0, right: 0)
        )
        let engine = LayoutEngine()
        let result = engine.targetFrame(for: standardWindow, preset: .maximize, displays: [autoHideNotchDisplay])
        #expect(result == .applied(Rect(x: 0, y: 38, width: 1512, height: 944)))
    }

    // MARK: - Coordinate Conversion

    @Test("Converts AppKit bottom-left coordinates to Accessibility top-left across multi-monitor setups")
    func coordinateConversion() {
        let primaryHeight = 900.0
        // Primary display in AppKit: (0, 0, 1440, 900), visibleFrame (0, 50, 1440, 825) (50pt dock bottom, 25pt menu bar top)
        let appKitVisible = Rect(x: 0, y: 50, width: 1440, height: 825)
        let axVisible = CoordinateConverter.appKitToAccessibility(appKitVisible, primaryDisplayHeight: primaryHeight)
        #expect(axVisible == Rect(x: 0, y: 25, width: 1440, height: 825))

        // Secondary display positioned directly above primary: AppKit (0, 900, 1920, 1080)
        let appKitAbove = Rect(x: 0, y: 900, width: 1920, height: 1080)
        let axAbove = CoordinateConverter.appKitToAccessibility(appKitAbove, primaryDisplayHeight: primaryHeight)
        #expect(axAbove == Rect(x: 0, y: -1080, width: 1920, height: 1080))
    }

    // MARK: - Multi-Monitor Next / Previous Display

    @Test("Next and previous display cycle deterministically and clamp window into target display")
    func multiMonitorCycle() {
        let leftDisplay = Display(
            id: "left",
            name: "Left Monitor",
            frame: Rect(x: -1920, y: 0, width: 1920, height: 1080),
            visibleFrame: Rect(x: -1920, y: 25, width: 1920, height: 1055),
            safeAreaInsets: .zero
        )
        let rightDisplay = Display(
            id: "right",
            name: "Right Monitor",
            frame: Rect(x: 1440, y: 0, width: 1280, height: 720),
            visibleFrame: Rect(x: 1440, y: 25, width: 1280, height: 695),
            safeAreaInsets: .zero
        )
        let displays = [rightDisplay, standardDisplay, leftDisplay] // unsorted intentionally
        let engine = LayoutEngine()

        // Window on standardDisplay (index 1 in sorted order: left, main, right) -> next goes to rightDisplay
        let toNext = engine.targetFrame(for: standardWindow, preset: .nextDisplay, displays: displays)
        guard case let .applied(nextRect) = toNext else {
            Issue.record("Expected .applied for nextDisplay")
            return
        }
        #expect(nextRect.minX >= rightDisplay.usableFrame.minX)
        #expect(nextRect.maxX <= rightDisplay.usableFrame.maxX)
        #expect(nextRect.minY >= rightDisplay.usableFrame.minY)
        #expect(nextRect.maxY <= rightDisplay.usableFrame.maxY)

        // Window on standardDisplay -> previous goes to leftDisplay
        let toPrev = engine.targetFrame(for: standardWindow, preset: .previousDisplay, displays: displays)
        guard case let .applied(prevRect) = toPrev else {
            Issue.record("Expected .applied for previousDisplay")
            return
        }
        #expect(prevRect.minX >= leftDisplay.usableFrame.minX)
        #expect(prevRect.maxX <= leftDisplay.usableFrame.maxX)
    }

    @Test("Next display returns singleDisplayOnly when only one display exists")
    func singleDisplayTransferSkips() {
        let engine = LayoutEngine()
        let result = engine.targetFrame(for: standardWindow, preset: .nextDisplay, displays: [standardDisplay])
        #expect(result == .unchanged(.singleDisplayOnly))
    }

    // MARK: - Edge Cases

    @Test("Respects window minimumSize and clamps origin inside usableFrame")
    func minimumSizeLargerThanSlot() {
        let bigMinWindow = WindowSnapshot(
            frame: Rect(x: 100, y: 100, width: 900, height: 600),
            minimumSize: Size(width: 800, height: 500),
            isMovable: true,
            isResizable: true
        )
        let engine = LayoutEngine()
        // rightHalf is 720x825, but min width is 800 -> expands to 800 and shifts x left to 640 so maxX == 1440
        let result = engine.targetFrame(for: bigMinWindow, preset: .rightHalf, displays: [standardDisplay])
        #expect(result == .applied(Rect(x: 640, y: 25, width: 800, height: 825)))
    }

    @Test("Non-movable window returns windowNotMovable")
    func nonMovableWindow() {
        let fixedWindow = WindowSnapshot(
            frame: Rect(x: 100, y: 100, width: 400, height: 300),
            minimumSize: nil,
            isMovable: false,
            isResizable: true
        )
        let engine = LayoutEngine()
        let result = engine.targetFrame(for: fixedWindow, preset: .leftHalf, displays: [standardDisplay])
        #expect(result == .unchanged(.windowNotMovable))
    }

    @Test("Non-resizable window keeps its size and stays clamped within usableFrame")
    func nonResizableWindow() {
        let fixedSizeWindow = WindowSnapshot(
            frame: Rect(x: 100, y: 100, width: 400, height: 300),
            minimumSize: nil,
            isMovable: true,
            isResizable: false
        )
        let engine = LayoutEngine()
        let result = engine.targetFrame(for: fixedSizeWindow, preset: .rightHalf, displays: [standardDisplay])
        // Keeps 400x300, centered within rightHalf (x: 720..1440 -> x=880, y: 25..850 -> y=287.5)
        #expect(result == .applied(Rect(x: 880, y: 287.5, width: 400, height: 300)))
    }

    @Test("Out-of-bounds window snaps cleanly back onto display")
    func outOfBoundsWindowSnapsBack() {
        let offscreenWindow = WindowSnapshot(
            frame: Rect(x: 5000, y: 5000, width: 500, height: 400),
            minimumSize: nil,
            isMovable: true,
            isResizable: true
        )
        let engine = LayoutEngine()
        let result = engine.targetFrame(for: offscreenWindow, preset: .leftHalf, displays: [standardDisplay])
        #expect(result == .applied(Rect(x: 0, y: 25, width: 720, height: 825)))
    }

    @Test("Applies windowGap cleanly without overflowing usableFrame")
    func windowGap() {
        let engine = LayoutEngine()
        let config = LayoutConfiguration(windowGap: 12, centerRatio: 0.7)
        let left = engine.targetFrame(for: standardWindow, preset: .leftHalf, displays: [standardDisplay], config: config)
        let right = engine.targetFrame(for: standardWindow, preset: .rightHalf, displays: [standardDisplay], config: config)

        // Outer gap 12 on edges, inner gap 12 between left and right => width = (1440 - 36) / 2 = 702
        #expect(left == .applied(Rect(x: 12, y: 37, width: 702, height: 801)))
        #expect(right == .applied(Rect(x: 726, y: 37, width: 702, height: 801)))
    }

    @Test("Empty display list returns noDisplaysAvailable")
    func emptyDisplays() {
        let engine = LayoutEngine()
        let result = engine.targetFrame(for: standardWindow, preset: .maximize, displays: [])
        #expect(result == .unchanged(.noDisplaysAvailable))
    }

    @Test("Window minimumSize larger than usableFrame pins origin to usableFrame top-left")
    func minimumSizeLargerThanDisplay() {
        let hugeMinWindow = WindowSnapshot(
            frame: Rect(x: 300, y: 300, width: 1600, height: 1000),
            minimumSize: Size(width: 1600, height: 1000),
            isMovable: true,
            isResizable: true
        )
        let engine = LayoutEngine()
        let result = engine.targetFrame(for: hugeMinWindow, preset: .rightHalf, displays: [standardDisplay])
        #expect(result == .applied(Rect(x: 0, y: 25, width: 1600, height: 1000)))
    }

    @Test("Zero-sized usableFrame returns invalidUsableBounds")
    func invalidUsableBounds() {
        let brokenDisplay = Display(
            id: "broken",
            name: "Broken",
            frame: Rect(x: 0, y: 0, width: 100, height: 100),
            visibleFrame: Rect(x: 0, y: 0, width: 0, height: 0),
            safeAreaInsets: .zero
        )
        let engine = LayoutEngine()
        let result = engine.targetFrame(for: standardWindow, preset: .maximize, displays: [brokenDisplay])
        #expect(result == .unchanged(.invalidUsableBounds))
    }
}
