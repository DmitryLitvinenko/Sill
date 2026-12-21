import Foundation
import Testing
@testable import SillCore

@Suite("CoupledResizeEngine Elastic Window Resizing")
struct CoupledResizeEngineTests {
    let display = Display(
        id: "main",
        name: "Built-in Display",
        frame: Rect(x: 0, y: 0, width: 1440, height: 900),
        visibleFrame: Rect(x: 0, y: 25, width: 1440, height: 825),
        safeAreaInsets: .zero
    )

    private func win(
        id: String,
        x: Double,
        y: Double,
        w: Double,
        h: Double,
        minSize: Size? = nil,
        movable: Bool = true,
        resizable: Bool = true
    ) -> ManagedWindow {
        ManagedWindow(
            id: id,
            snapshot: WindowSnapshot(
                frame: Rect(x: x, y: y, width: w, height: h),
                minimumSize: minSize,
                isMovable: movable,
                isResizable: resizable
            )
        )
    }

    @Test("Expanding left window rightwards shrinks touching right neighbor")
    func expandRightShrinksNeighbor() {
        let engine = CoupledResizeEngine()
        let prev = Rect(x: 0, y: 25, width: 720, height: 825)
        let next = Rect(x: 0, y: 25, width: 820, height: 825) // +100px right
        let rightNeighbor = win(id: "right", x: 720, y: 25, w: 720, h: 825)

        let adjustments = engine.adjustNeighbors(
            previousFrame: prev,
            newFrame: next,
            otherWindows: [rightNeighbor],
            display: display
        )

        #expect(adjustments == [
            WindowPlacement(windowID: "right", frame: Rect(x: 820, y: 25, width: 620, height: 825))
        ])
    }

    @Test("Shrinking left window pulls touching right neighbor wider")
    func shrinkLeftPullsNeighborWider() {
        let engine = CoupledResizeEngine()
        let prev = Rect(x: 0, y: 25, width: 720, height: 825)
        let next = Rect(x: 0, y: 25, width: 600, height: 825) // -120px right edge
        let rightNeighbor = win(id: "right", x: 720, y: 25, w: 720, h: 825)

        let adjustments = engine.adjustNeighbors(
            previousFrame: prev,
            newFrame: next,
            otherWindows: [rightNeighbor],
            display: display
        )

        #expect(adjustments == [
            WindowPlacement(windowID: "right", frame: Rect(x: 600, y: 25, width: 840, height: 825))
        ])
    }

    @Test("Resizing top window bottom edge adjusts touching bottom neighbor")
    func verticalCoupledResize() {
        let engine = CoupledResizeEngine()
        let prev = Rect(x: 0, y: 25, width: 1440, height: 412.5)
        let next = Rect(x: 0, y: 25, width: 1440, height: 500)
        let bottomNeighbor = win(id: "bottom", x: 0, y: 437.5, w: 1440, h: 412.5)

        let adjustments = engine.adjustNeighbors(
            previousFrame: prev,
            newFrame: next,
            otherWindows: [bottomNeighbor],
            display: display
        )

        #expect(adjustments == [
            WindowPlacement(windowID: "bottom", frame: Rect(x: 0, y: 525, width: 1440, height: 325))
        ])
    }

    @Test("Moving a window into a non-touching neighbor compresses the neighbor on contact")
    func movingWindowCollidingWithNeighborCompressesIt() {
        let engine = CoupledResizeEngine()
        // Window starts with a 40px gap from neighbor (x=760), then moves right by 100px to x=100..820
        let prev = Rect(x: 0, y: 25, width: 720, height: 825)
        let next = Rect(x: 100, y: 25, width: 720, height: 825) // maxX is now 820, colliding into 760..1440
        let neighbor = win(id: "right", x: 760, y: 25, w: 680, h: 825)

        let adjustments = engine.adjustNeighbors(
            previousFrame: prev,
            newFrame: next,
            otherWindows: [neighbor],
            display: display
        )

        #expect(adjustments == [
            WindowPlacement(windowID: "right", frame: Rect(x: 820, y: 25, width: 620, height: 825))
        ])
    }

    @Test("Respects neighbor minimumSize and never shrinks below it")
    func respectsNeighborMinimumSize() {
        let engine = CoupledResizeEngine()
        let prev = Rect(x: 0, y: 25, width: 720, height: 825)
        let next = Rect(x: 0, y: 25, width: 1200, height: 825)
        let neighbor = win(id: "right", x: 720, y: 25, w: 720, h: 825, minSize: Size(width: 400, height: 300))

        let adjustments = engine.adjustNeighbors(
            previousFrame: prev,
            newFrame: next,
            otherWindows: [neighbor],
            display: display
        )

        // Neighbor cannot shrink below width 400 -> pinned at x=1040, width=400
        #expect(adjustments == [
            WindowPlacement(windowID: "right", frame: Rect(x: 1040, y: 25, width: 400, height: 825))
        ])
    }

    @Test("Skips non-resizable neighbors and unrelated windows without overlap")
    func skipsNonResizableAndUnrelated() {
        let engine = CoupledResizeEngine()
        let prev = Rect(x: 0, y: 25, width: 720, height: 400)
        let next = Rect(x: 0, y: 25, width: 800, height: 400)
        let fixedNeighbor = win(id: "fixed", x: 720, y: 25, w: 720, h: 400, resizable: false)
        let farBelow = win(id: "far", x: 720, y: 500, w: 720, h: 350)

        let adjustments = engine.adjustNeighbors(
            previousFrame: prev,
            newFrame: next,
            otherWindows: [fixedNeighbor, farBelow],
            display: display
        )
        #expect(adjustments.isEmpty)
    }
}

@Suite("Custom Presets Creation, Capture & Layout")
struct CustomPresetTests {
    let display = Display(
        id: "main",
        name: "Built-in Display",
        frame: Rect(x: 0, y: 0, width: 1440, height: 900),
        visibleFrame: Rect(x: 0, y: 25, width: 1440, height: 825),
        safeAreaInsets: .zero
    )

    let standardWindow = WindowSnapshot(
        frame: Rect(x: 100, y: 100, width: 600, height: 400),
        minimumSize: Size(width: 200, height: 150),
        isMovable: true,
        isResizable: true
    )

    @Test("Applies custom preset fractions accurately inside usableFrame")
    func appliesCustomPreset() {
        let preset = CustomPreset(
            id: "coding-70",
            name: "Coding 70%",
            xFraction: 0.0,
            yFraction: 0.0,
            widthFraction: 0.7,
            heightFraction: 1.0
        )
        let engine = LayoutEngine()
        let result = engine.targetFrame(
            for: standardWindow,
            customPreset: preset,
            displays: [display]
        )
        #expect(result == .applied(Rect(x: 0, y: 25, width: 1008, height: 825)))
    }

    @Test("Captures a CustomPreset from an existing window frame on a display")
    func capturesCustomPresetFromWindow() {
        let currentFrame = Rect(x: 360, y: 25, width: 720, height: 825) // centered 50% width, full height
        let captured = CustomPreset.capture(
            id: "cap-1",
            name: "Center 50%",
            windowFrame: currentFrame,
            display: display
        )
        #expect(captured != nil)
        #expect(captured?.xFraction == 0.25)
        #expect(captured?.yFraction == 0.0)
        #expect(captured?.widthFraction == 0.5)
        #expect(captured?.heightFraction == 1.0)
    }

    @Test("Validates custom preset name and fraction bounds")
    func validatesCustomPreset() {
        let valid = CustomPreset(
            id: "ok",
            name: "Wide Center",
            xFraction: 0.1,
            yFraction: 0.1,
            widthFraction: 0.8,
            heightFraction: 0.8
        )
        #expect(CustomPresetValidator.validate(valid).isEmpty)

        let invalid = CustomPreset(
            id: "bad",
            name: "   ",
            xFraction: 0.6,
            yFraction: 0.0,
            widthFraction: 0.6,
            heightFraction: 0.05
        )
        let errors = CustomPresetValidator.validate(invalid)
        #expect(errors.contains(.emptyName))
        #expect(errors.contains(.outOfBounds))
        #expect(errors.contains(.sizeTooSmall))
    }

    @Test("Decodes legacy SillConfig JSON without elasticResizeEnabled or customPresets gracefully")
    func backwardCompatibleConfigDecoding() throws {
        let legacyJSON = """
        {
          "centerRatio": 0.7,
          "hotkeysEnabled": true,
          "isEnabled": true,
          "shortcuts": [],
          "windowGap": 4
        }
        """
        let decoded = try SillConfigCodec.decode(Data(legacyJSON.utf8))
        #expect(decoded.windowGap == 4)
        #expect(decoded.elasticResizeEnabled == false)
        #expect(decoded.customPresets.isEmpty)
    }
}
