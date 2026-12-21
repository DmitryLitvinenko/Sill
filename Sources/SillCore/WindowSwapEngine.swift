import Foundation

public struct WindowSwapEngine: Sendable {
    public init() {}

    /// When a window originally at `originalFrame` is dragged and dropped at `droppedFrame`,
    /// if its center lands inside another movable window, swaps their exact frames.
    public func swapOnDrop(
        draggedID: String,
        originalFrame: Rect,
        droppedFrame: Rect,
        otherWindows: [ManagedWindow]
    ) -> [WindowPlacement] {
        let dropCenter = Point(x: droppedFrame.midX, y: droppedFrame.midY)

        // Prefer the topmost (first in z-order) window whose frame contains the drop center.
        guard let target = otherWindows.first(where: {
            $0.snapshot.isMovable && $0.snapshot.frame.contains(dropCenter)
        }) else {
            return []
        }

        return [
            WindowPlacement(windowID: draggedID, frame: target.snapshot.frame),
            WindowPlacement(windowID: target.id, frame: originalFrame)
        ]
    }

    /// Cyclically rotates all movable windows into the next window's frame in the grid.
    public func rotateFrames(windows: [ManagedWindow]) -> [WindowPlacement] {
        let movable = windows.filter { $0.snapshot.isMovable }
        guard movable.count >= 2 else { return [] }

        var placements: [WindowPlacement] = []
        placements.reserveCapacity(movable.count)

        for index in 0..<movable.count {
            let nextIndex = (index + 1) % movable.count
            placements.append(
                WindowPlacement(
                    windowID: movable[index].id,
                    frame: movable[nextIndex].snapshot.frame
                )
            )
        }
        return placements
    }
}
