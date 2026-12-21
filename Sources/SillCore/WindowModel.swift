import Foundation

public struct WindowSnapshot: Codable, Equatable, Hashable, Sendable {
    public let frame: Rect
    public let minimumSize: Size?
    public let isMovable: Bool
    public let isResizable: Bool

    public init(
        frame: Rect,
        minimumSize: Size? = nil,
        isMovable: Bool = true,
        isResizable: Bool = true
    ) {
        self.frame = frame
        self.minimumSize = minimumSize
        self.isMovable = isMovable
        self.isResizable = isResizable
    }
}

public enum SkipReason: String, Codable, Equatable, Hashable, Sendable {
    case noDisplaysAvailable
    case invalidUsableBounds
    case windowNotMovable
    case singleDisplayOnly
}

public enum LayoutResult: Equatable, Hashable, Sendable {
    case applied(Rect)
    case unchanged(SkipReason)
}
