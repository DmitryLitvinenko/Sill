import Foundation

public struct ManagedWindow: Codable, Equatable, Hashable, Sendable {
    public let id: String
    public let snapshot: WindowSnapshot

    public init(id: String, snapshot: WindowSnapshot) {
        self.id = id
        self.snapshot = snapshot
    }
}

public struct WindowPlacement: Codable, Equatable, Hashable, Sendable {
    public let windowID: String
    public let frame: Rect

    public init(windowID: String, frame: Rect) {
        self.windowID = windowID
        self.frame = frame
    }
}

public enum MultiWindowArrangement: Equatable, Hashable, Sendable {
    case tileAllAuto
    case columns(Int)
    case mainAndStack

    public var displayName: String {
        switch self {
        case .tileAllAuto: return "Tile All (Auto)"
        case .columns(let count): return "Split by \(count)"
        case .mainAndStack: return "Main + Stack"
        }
    }
}

public struct MultiWindowLayoutEngine: Sendable {
    public init() {}

    public func arrange(
        windows: [ManagedWindow],
        mode: MultiWindowArrangement,
        display: Display,
        config: LayoutConfiguration = .default
    ) -> [WindowPlacement] {
        let usable = display.usableFrame
        guard !usable.isEmpty else { return [] }

        let movable = windows.filter { $0.snapshot.isMovable }
        guard !movable.isEmpty else { return [] }

        let gap = max(0, min(config.windowGap, min(usable.width, usable.height) / 6))
        let outer = Rect(
            x: usable.minX + gap,
            y: usable.minY + gap,
            width: usable.width - 2 * gap,
            height: usable.height - 2 * gap
        )

        let slots: [Rect]
        switch mode {
        case .tileAllAuto:
            slots = Self.autoGridSlots(count: movable.count, in: outer, gap: gap)
        case .columns(let requestedColumns):
            slots = Self.columnSlots(count: movable.count, columns: max(1, requestedColumns), in: outer, gap: gap)
        case .mainAndStack:
            slots = Self.mainAndStackSlots(count: movable.count, in: outer, gap: gap)
        }

        return zip(movable, slots).map { window, slot in
            let resolved = Self.resolve(window: window.snapshot, into: slot, bounds: outer)
            return WindowPlacement(windowID: window.id, frame: resolved)
        }
    }

    // MARK: - Slot Generators

    private static func autoGridSlots(count: Int, in outer: Rect, gap: Double) -> [Rect] {
        guard count > 0 else { return [] }
        if count == 1 { return [outer] }
        if count == 2 { return columnSlots(count: 2, columns: 2, in: outer, gap: gap) }
        if count == 3 { return columnSlots(count: 3, columns: 3, in: outer, gap: gap) }

        let cols = Int(ceil(sqrt(Double(count))))
        let rows = Int(ceil(Double(count) / Double(cols)))
        let rowHeight = (outer.height - Double(rows - 1) * gap) / Double(rows)

        var result: [Rect] = []
        result.reserveCapacity(count)

        var remaining = count
        for row in 0..<rows {
            let itemsInRow = (row == rows - 1) ? remaining : min(cols, remaining)
            let cellWidth = (outer.width - Double(itemsInRow - 1) * gap) / Double(itemsInRow)
            let y = outer.minY + Double(row) * (rowHeight + gap)

            for col in 0..<itemsInRow {
                let x = outer.minX + Double(col) * (cellWidth + gap)
                result.append(Rect(x: x, y: y, width: cellWidth, height: rowHeight))
            }
            remaining -= itemsInRow
        }
        return result
    }

    private static func columnSlots(count: Int, columns: Int, in outer: Rect, gap: Double) -> [Rect] {
        guard count > 0, columns > 0 else { return [] }

        let colWidth = (outer.width - Double(columns - 1) * gap) / Double(columns)
        var countsPerColumn: [Int]
        if count <= columns {
            countsPerColumn = Array(repeating: 1, count: count)
        } else {
            let base = count / columns
            let remainder = count % columns
            // Leftmost columns keep fewer (taller) windows so the focused window gets full height first.
            countsPerColumn = (0..<columns).map { colIndex in
                colIndex >= (columns - remainder) ? base + 1 : base
            }
        }

        var result: [Rect] = []
        result.reserveCapacity(count)

        for (colIndex, rowsInCol) in countsPerColumn.enumerated() where rowsInCol > 0 {
            let x = outer.minX + Double(colIndex) * (colWidth + gap)
            let cellHeight = (outer.height - Double(rowsInCol - 1) * gap) / Double(rowsInCol)
            for rowIndex in 0..<rowsInCol {
                let y = outer.minY + Double(rowIndex) * (cellHeight + gap)
                result.append(Rect(x: x, y: y, width: colWidth, height: cellHeight))
            }
        }
        return result
    }

    private static func mainAndStackSlots(count: Int, in outer: Rect, gap: Double) -> [Rect] {
        guard count > 0 else { return [] }
        if count == 1 { return [outer] }

        let mainRatio = 0.6
        let availableWidth = outer.width - gap
        let mainWidth = availableWidth * mainRatio
        let stackWidth = availableWidth - mainWidth

        let mainRect = Rect(x: outer.minX, y: outer.minY, width: mainWidth, height: outer.height)
        var result: [Rect] = [mainRect]

        let stackCount = count - 1
        let stackHeight = (outer.height - Double(stackCount - 1) * gap) / Double(stackCount)
        let stackX = outer.minX + mainWidth + gap

        for idx in 0..<stackCount {
            let y = outer.minY + Double(idx) * (stackHeight + gap)
            result.append(Rect(x: stackX, y: y, width: stackWidth, height: stackHeight))
        }
        return result
    }

    private static func resolve(
        window: WindowSnapshot,
        into slot: Rect,
        bounds: Rect
    ) -> Rect {
        if !window.isResizable {
            let x = slot.midX - window.frame.width / 2
            let y = slot.midY - window.frame.height / 2
            return Rect(x: x, y: y, width: window.frame.width, height: window.frame.height)
                .clampedOrigin(within: bounds)
        }

        let minWidth = window.minimumSize?.width ?? 0
        let minHeight = window.minimumSize?.height ?? 0
        let candidate = Rect(
            x: slot.x,
            y: slot.y,
            width: max(slot.width, minWidth),
            height: max(slot.height, minHeight)
        )
        return candidate.clampedOrigin(within: bounds)
    }
}
