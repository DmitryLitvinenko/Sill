import Foundation

public struct CoupledResizeConfig: Equatable, Hashable, Sendable {
    public var edgeTolerance: Double
    public var windowGap: Double
    public var minimumOverlap: Double
    public var fallbackMinimumWidth: Double
    public var fallbackMinimumHeight: Double

    public static let `default` = CoupledResizeConfig()

    public init(
        edgeTolerance: Double = 14,
        windowGap: Double = 0,
        minimumOverlap: Double = 24,
        fallbackMinimumWidth: Double = 180,
        fallbackMinimumHeight: Double = 140
    ) {
        self.edgeTolerance = max(0, edgeTolerance)
        self.windowGap = max(0, windowGap)
        self.minimumOverlap = max(1, minimumOverlap)
        self.fallbackMinimumWidth = max(50, fallbackMinimumWidth)
        self.fallbackMinimumHeight = max(50, fallbackMinimumHeight)
    }
}

public struct CoupledResizeEngine: Sendable {
    public init() {}

    /// Computes neighbor window adjustments when an active window changes from `previousFrame` to `newFrame`.
    /// Handles both:
    /// 1. Coupled/touching edges (expanding or shrinking pulls/pushes the shared border with adjacent windows).
    /// 2. Collision on move/resize (crossing into a previously non-touching neighbor compresses its nearest edge).
    public func adjustNeighbors(
        previousFrame: Rect,
        newFrame: Rect,
        otherWindows: [ManagedWindow],
        display: Display,
        config: CoupledResizeConfig = .default
    ) -> [WindowPlacement] {
        let usable = display.usableFrame
        guard !usable.isEmpty, previousFrame != newFrame else { return [] }

        let dMinX = newFrame.minX - previousFrame.minX
        let dMaxX = newFrame.maxX - previousFrame.maxX
        let dMinY = newFrame.minY - previousFrame.minY
        let dMaxY = newFrame.maxY - previousFrame.maxY

        let eps = 0.5
        let gap = config.windowGap
        let tol = config.edgeTolerance

        var results: [WindowPlacement] = []

        for neighbor in otherWindows {
            guard neighbor.snapshot.isMovable && neighbor.snapshot.isResizable else {
                continue
            }

            let orig = neighbor.snapshot.frame
            var updated = orig
            let minW = max(neighbor.snapshot.minimumSize?.width ?? 0, config.fallbackMinimumWidth)
            let minH = max(neighbor.snapshot.minimumSize?.height ?? 0, config.fallbackMinimumHeight)

            let verticalOverlap = min(max(previousFrame.maxY, newFrame.maxY), orig.maxY)
                - max(min(previousFrame.minY, newFrame.minY), orig.minY)
            let horizontalOverlap = min(max(previousFrame.maxX, newFrame.maxX), orig.maxX)
                - max(min(previousFrame.minX, newFrame.minX), orig.minX)

            // 1. Active window's RIGHT edge moved -> affects neighbor to its RIGHT
            if abs(dMaxX) > eps && verticalOverlap >= config.minimumOverlap {
                let wasTouchingRight = abs(orig.minX - (previousFrame.maxX + gap)) <= tol
                    || abs(orig.minX - previousFrame.maxX) <= tol
                let collidedRight = dMaxX > 0
                    && previousFrame.maxX <= orig.minX + tol
                    && (newFrame.maxX + gap) > orig.minX
                    && newFrame.minX < orig.minX

                if wasTouchingRight || collidedRight {
                    let desiredMinX = max(usable.minX, newFrame.maxX + gap)
                    let maxAllowedMinX = orig.maxX - minW
                    let clampedMinX = min(desiredMinX, maxAllowedMinX)
                    let newWidth = orig.maxX - clampedMinX
                    if newWidth >= minW {
                        updated.x = clampedMinX
                        updated.width = newWidth
                    }
                }
            }

            // 2. Active window's LEFT edge moved -> affects neighbor to its LEFT
            if abs(dMinX) > eps && verticalOverlap >= config.minimumOverlap {
                let wasTouchingLeft = abs((orig.maxX + gap) - previousFrame.minX) <= tol
                    || abs(orig.maxX - previousFrame.minX) <= tol
                let collidedLeft = dMinX < 0
                    && previousFrame.minX >= orig.maxX - tol
                    && (newFrame.minX - gap) < orig.maxX
                    && newFrame.maxX > orig.maxX

                if wasTouchingLeft || collidedLeft {
                    let desiredMaxX = min(usable.maxX, newFrame.minX - gap)
                    let minAllowedMaxX = orig.minX + minW
                    let clampedMaxX = max(desiredMaxX, minAllowedMaxX)
                    let newWidth = clampedMaxX - orig.minX
                    if newWidth >= minW {
                        updated.width = newWidth
                    }
                }
            }

            // 3. Active window's BOTTOM edge moved -> affects neighbor BELOW
            if abs(dMaxY) > eps && horizontalOverlap >= config.minimumOverlap {
                let wasTouchingBottom = abs(orig.minY - (previousFrame.maxY + gap)) <= tol
                    || abs(orig.minY - previousFrame.maxY) <= tol
                let collidedBottom = dMaxY > 0
                    && previousFrame.maxY <= orig.minY + tol
                    && (newFrame.maxY + gap) > orig.minY
                    && newFrame.minY < orig.minY

                if wasTouchingBottom || collidedBottom {
                    let desiredMinY = max(usable.minY, newFrame.maxY + gap)
                    let maxAllowedMinY = orig.maxY - minH
                    let clampedMinY = min(desiredMinY, maxAllowedMinY)
                    let newHeight = orig.maxY - clampedMinY
                    if newHeight >= minH {
                        updated.y = clampedMinY
                        updated.height = newHeight
                    }
                }
            }

            // 4. Active window's TOP edge moved -> affects neighbor ABOVE
            if abs(dMinY) > eps && horizontalOverlap >= config.minimumOverlap {
                let wasTouchingTop = abs((orig.maxY + gap) - previousFrame.minY) <= tol
                    || abs(orig.maxY - previousFrame.minY) <= tol
                let collidedTop = dMinY < 0
                    && previousFrame.minY >= orig.maxY - tol
                    && (newFrame.minY - gap) < orig.maxY
                    && newFrame.maxY > orig.maxY

                if wasTouchingTop || collidedTop {
                    let desiredMaxY = min(usable.maxY, newFrame.minY - gap)
                    let minAllowedMaxY = orig.minY + minH
                    let clampedMaxY = max(desiredMaxY, minAllowedMaxY)
                    let newHeight = clampedMaxY - orig.minY
                    if newHeight >= minH {
                        updated.height = newHeight
                    }
                }
            }

            if updated != orig {
                results.append(WindowPlacement(windowID: neighbor.id, frame: updated))
            }
        }

        return results
    }
}
