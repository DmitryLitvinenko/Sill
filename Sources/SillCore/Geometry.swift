import Foundation

public struct Point: Codable, Equatable, Hashable, Sendable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }
}

public struct Size: Codable, Equatable, Hashable, Sendable {
    public var width: Double
    public var height: Double

    public init(width: Double, height: Double) {
        self.width = width
        self.height = height
    }
}

public struct EdgeInsets: Codable, Equatable, Hashable, Sendable {
    public var top: Double
    public var left: Double
    public var bottom: Double
    public var right: Double

    public static let zero = EdgeInsets(top: 0, left: 0, bottom: 0, right: 0)

    public init(top: Double, left: Double, bottom: Double, right: Double) {
        self.top = top
        self.left = left
        self.bottom = bottom
        self.right = right
    }
}

/// Rectangle in Accessibility / Quartz top-left coordinate space unless explicitly noted.
public struct Rect: Codable, Equatable, Hashable, Sendable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    public var origin: Point {
        Point(x: x, y: y)
    }

    public var size: Size {
        Size(width: width, height: height)
    }

    public var minX: Double { x }
    public var maxX: Double { x + width }
    public var minY: Double { y }
    public var maxY: Double { y + height }
    public var midX: Double { x + width / 2 }
    public var midY: Double { y + height / 2 }
    public var isEmpty: Bool { width <= 0 || height <= 0 }

    public func intersectionArea(with other: Rect) -> Double {
        let ix = max(0, min(maxX, other.maxX) - max(minX, other.minX))
        let iy = max(0, min(maxY, other.maxY) - max(minY, other.minY))
        return ix * iy
    }

    public func contains(_ point: Point) -> Bool {
        point.x >= minX && point.x <= maxX && point.y >= minY && point.y <= maxY
    }

    /// Clamps this rect's origin so that it stays within `bounds` as much as possible.
    /// If the rect is larger than `bounds` on an axis, aligns that axis to `bounds` origin
    /// so the window title bar / top-left remains reachable.
    public func clampedOrigin(within bounds: Rect) -> Rect {
        let clampedX: Double
        if width >= bounds.width {
            clampedX = bounds.minX
        } else {
            clampedX = min(max(x, bounds.minX), bounds.maxX - width)
        }

        let clampedY: Double
        if height >= bounds.height {
            clampedY = bounds.minY
        } else {
            clampedY = min(max(y, bounds.minY), bounds.maxY - height)
        }

        return Rect(x: clampedX, y: clampedY, width: width, height: height)
    }
}

public struct Display: Codable, Equatable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let frame: Rect
    public let visibleFrame: Rect
    public let safeAreaInsets: EdgeInsets

    public init(
        id: String,
        name: String,
        frame: Rect,
        visibleFrame: Rect,
        safeAreaInsets: EdgeInsets = .zero
    ) {
        self.id = id
        self.name = name
        self.frame = frame
        self.visibleFrame = visibleFrame
        self.safeAreaInsets = safeAreaInsets
    }

    /// Usable area in Accessibility top-left coordinates, respecting visibleFrame (menu bar, Dock, Stage Manager)
    /// and defensively enforcing safeAreaInsets (e.g. MacBook notch) within full display bounds.
    public var usableFrame: Rect {
        let safeTop = frame.minY + max(0, safeAreaInsets.top)
        let safeLeft = frame.minX + max(0, safeAreaInsets.left)
        let safeBottom = frame.maxY - max(0, safeAreaInsets.bottom)
        let safeRight = frame.maxX - max(0, safeAreaInsets.right)

        let left = max(visibleFrame.minX, safeLeft)
        let top = max(visibleFrame.minY, safeTop)
        let right = min(visibleFrame.maxX, safeRight)
        let bottom = min(visibleFrame.maxY, safeBottom)

        return Rect(
            x: left,
            y: top,
            width: max(0, right - left),
            height: max(0, bottom - top)
        )
    }
}

public enum CoordinateConverter {
    /// Converts a rectangle from AppKit bottom-left coordinates (NSScreen)
    /// to Accessibility / Quartz top-left coordinates (AXUIElement).
    public static func appKitToAccessibility(_ rect: Rect, primaryDisplayHeight: Double) -> Rect {
        let axY = primaryDisplayHeight - rect.y - rect.height
        return Rect(x: rect.x, y: axY, width: rect.width, height: rect.height)
    }

    /// Converts a rectangle from Accessibility / Quartz top-left coordinates
    /// back to AppKit bottom-left coordinates.
    public static func accessibilityToAppKit(_ rect: Rect, primaryDisplayHeight: Double) -> Rect {
        let appKitY = primaryDisplayHeight - rect.y - rect.height
        return Rect(x: rect.x, y: appKitY, width: rect.width, height: rect.height)
    }
}
