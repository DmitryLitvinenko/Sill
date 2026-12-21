import Foundation

public enum LayoutPreset: String, CaseIterable, Codable, Hashable, Sendable {
    case leftHalf
    case rightHalf
    case topHalf
    case bottomHalf
    case firstThird
    case centerThird
    case lastThird
    case firstTwoThirds
    case lastTwoThirds
    case topLeftQuarter
    case topRightQuarter
    case bottomLeftQuarter
    case bottomRightQuarter
    case center
    case maximize
    case nextDisplay
    case previousDisplay

    public var displayName: String {
        switch self {
        case .leftHalf: return "Left Half"
        case .rightHalf: return "Right Half"
        case .topHalf: return "Top Half"
        case .bottomHalf: return "Bottom Half"
        case .firstThird: return "First Third"
        case .centerThird: return "Center Third"
        case .lastThird: return "Last Third"
        case .firstTwoThirds: return "First Two Thirds"
        case .lastTwoThirds: return "Last Two Thirds"
        case .topLeftQuarter: return "Top Left Quarter"
        case .topRightQuarter: return "Top Right Quarter"
        case .bottomLeftQuarter: return "Bottom Left Quarter"
        case .bottomRightQuarter: return "Bottom Right Quarter"
        case .center: return "Center"
        case .maximize: return "Maximize"
        case .nextDisplay: return "Next Display"
        case .previousDisplay: return "Previous Display"
        }
    }
}

public struct LayoutConfiguration: Codable, Equatable, Hashable, Sendable {
    public var windowGap: Double
    public var centerRatio: Double

    public static let `default` = LayoutConfiguration(windowGap: 0, centerRatio: 0.7)

    public init(windowGap: Double = 0, centerRatio: Double = 0.7) {
        self.windowGap = max(0, windowGap)
        self.centerRatio = min(max(centerRatio, 0.2), 1.0)
    }
}

public struct LayoutEngine: Sendable {
    public init() {}

    public func targetFrame(
        for window: WindowSnapshot,
        preset: LayoutPreset,
        displays: [Display],
        config: LayoutConfiguration = .default
    ) -> LayoutResult {
        guard !displays.isEmpty else {
            return .unchanged(.noDisplaysAvailable)
        }
        guard window.isMovable else {
            return .unchanged(.windowNotMovable)
        }

        let orderedDisplays = Self.ordered(displays)
        let currentIndex = Self.displayIndex(for: window.frame, in: orderedDisplays)
        let currentDisplay = orderedDisplays[currentIndex]

        switch preset {
        case .nextDisplay, .previousDisplay:
            guard orderedDisplays.count > 1 else {
                return .unchanged(.singleDisplayOnly)
            }
            let offset = (preset == .nextDisplay) ? 1 : -1
            let targetIndex = (currentIndex + offset + orderedDisplays.count) % orderedDisplays.count
            let targetDisplay = orderedDisplays[targetIndex]
            return transfer(
                window: window,
                from: currentDisplay,
                to: targetDisplay,
                config: config
            )
        default:
            let usable = currentDisplay.usableFrame
            guard !usable.isEmpty else {
                return .unchanged(.invalidUsableBounds)
            }
            let slot = Self.slotRect(for: preset, in: usable, config: config)
            let resolved = Self.resolve(window: window, into: slot, bounds: usable)
            return .applied(resolved)
        }
    }

    public func targetFrame(
        for window: WindowSnapshot,
        customPreset: CustomPreset,
        displays: [Display],
        config: LayoutConfiguration = .default
    ) -> LayoutResult {
        guard !displays.isEmpty else {
            return .unchanged(.noDisplaysAvailable)
        }
        guard window.isMovable else {
            return .unchanged(.windowNotMovable)
        }

        let orderedDisplays = Self.ordered(displays)
        let currentIndex = Self.displayIndex(for: window.frame, in: orderedDisplays)
        let usable = orderedDisplays[currentIndex].usableFrame
        guard !usable.isEmpty else {
            return .unchanged(.invalidUsableBounds)
        }

        let outer = Self.insetBounds(usable, gap: config.windowGap)
        let slot = Rect(
            x: (outer.minX + outer.width * customPreset.xFraction).rounded(),
            y: (outer.minY + outer.height * customPreset.yFraction).rounded(),
            width: (outer.width * customPreset.widthFraction).rounded(),
            height: (outer.height * customPreset.heightFraction).rounded()
        )
        let resolved = Self.resolve(window: window, into: slot, bounds: usable)
        return .applied(resolved)
    }

    // MARK: - Helpers

    private static func ordered(_ displays: [Display]) -> [Display] {
        displays.sorted { lhs, rhs in
            if lhs.frame.minX != rhs.frame.minX {
                return lhs.frame.minX < rhs.frame.minX
            }
            if lhs.frame.minY != rhs.frame.minY {
                return lhs.frame.minY < rhs.frame.minY
            }
            return lhs.id < rhs.id
        }
    }

    private static func displayIndex(for windowFrame: Rect, in displays: [Display]) -> Int {
        var bestIndex = 0
        var bestArea = -1.0

        for (index, display) in displays.enumerated() {
            let area = windowFrame.intersectionArea(with: display.frame)
            if area > bestArea {
                bestArea = area
                bestIndex = index
            }
        }

        if bestArea > 0 {
            return bestIndex
        }

        // Fallback: closest display center to window center
        let windowCenter = Point(x: windowFrame.midX, y: windowFrame.midY)
        var closestIndex = 0
        var closestDistance = Double.greatestFiniteMagnitude
        for (index, display) in displays.enumerated() {
            let dx = display.frame.midX - windowCenter.x
            let dy = display.frame.midY - windowCenter.y
            let dist = dx * dx + dy * dy
            if dist < closestDistance {
                closestDistance = dist
                closestIndex = index
            }
        }
        return closestIndex
    }

    private func transfer(
        window: WindowSnapshot,
        from source: Display,
        to target: Display,
        config: LayoutConfiguration
    ) -> LayoutResult {
        let sourceUsable = source.usableFrame
        let targetUsable = target.usableFrame
        guard !targetUsable.isEmpty else {
            return .unchanged(.invalidUsableBounds)
        }

        let insetTarget = Self.insetBounds(targetUsable, gap: config.windowGap)
        let targetWidth: Double
        let targetHeight: Double

        if window.isResizable && !sourceUsable.isEmpty {
            let widthRatio = min(1.0, window.frame.width / sourceUsable.width)
            let heightRatio = min(1.0, window.frame.height / sourceUsable.height)
            targetWidth = insetTarget.width * widthRatio
            targetHeight = insetTarget.height * heightRatio
        } else {
            targetWidth = window.frame.width
            targetHeight = window.frame.height
        }

        let relX: Double = sourceUsable.isEmpty
            ? 0.5
            : min(max((window.frame.midX - sourceUsable.minX) / sourceUsable.width, 0), 1)
        let relY: Double = sourceUsable.isEmpty
            ? 0.5
            : min(max((window.frame.midY - sourceUsable.minY) / sourceUsable.height, 0), 1)

        let rawX = insetTarget.minX + relX * insetTarget.width - targetWidth / 2
        let rawY = insetTarget.minY + relY * insetTarget.height - targetHeight / 2
        let proposed = Rect(x: rawX, y: rawY, width: targetWidth, height: targetHeight)
        let resolved = Self.resolve(window: window, into: proposed, bounds: insetTarget)
        return .applied(resolved)
    }

    private static func insetBounds(_ bounds: Rect, gap: Double) -> Rect {
        let g = max(0, min(gap, min(bounds.width, bounds.height) / 4))
        return Rect(
            x: bounds.minX + g,
            y: bounds.minY + g,
            width: bounds.width - 2 * g,
            height: bounds.height - 2 * g
        )
    }

    private static func slotRect(
        for preset: LayoutPreset,
        in usable: Rect,
        config: LayoutConfiguration
    ) -> Rect {
        let g = max(0, min(config.windowGap, min(usable.width, usable.height) / 6))
        let outer = insetBounds(usable, gap: g)

        func gridCell(
            col: Int,
            colSpan: Int,
            cols: Int,
            row: Int,
            rowSpan: Int,
            rows: Int
        ) -> Rect {
            let totalColGaps = Double(cols - 1) * g
            let totalRowGaps = Double(rows - 1) * g
            let cellWidth = (outer.width - totalColGaps) / Double(cols)
            let cellHeight = (outer.height - totalRowGaps) / Double(rows)

            let x = outer.minX + Double(col) * (cellWidth + g)
            let y = outer.minY + Double(row) * (cellHeight + g)
            let w = Double(colSpan) * cellWidth + Double(colSpan - 1) * g
            let h = Double(rowSpan) * cellHeight + Double(rowSpan - 1) * g
            return Rect(x: x, y: y, width: w, height: h)
        }

        switch preset {
        case .leftHalf:
            return gridCell(col: 0, colSpan: 1, cols: 2, row: 0, rowSpan: 1, rows: 1)
        case .rightHalf:
            return gridCell(col: 1, colSpan: 1, cols: 2, row: 0, rowSpan: 1, rows: 1)
        case .topHalf:
            return gridCell(col: 0, colSpan: 1, cols: 1, row: 0, rowSpan: 1, rows: 2)
        case .bottomHalf:
            return gridCell(col: 0, colSpan: 1, cols: 1, row: 1, rowSpan: 1, rows: 2)
        case .firstThird:
            return gridCell(col: 0, colSpan: 1, cols: 3, row: 0, rowSpan: 1, rows: 1)
        case .centerThird:
            return gridCell(col: 1, colSpan: 1, cols: 3, row: 0, rowSpan: 1, rows: 1)
        case .lastThird:
            return gridCell(col: 2, colSpan: 1, cols: 3, row: 0, rowSpan: 1, rows: 1)
        case .firstTwoThirds:
            return gridCell(col: 0, colSpan: 2, cols: 3, row: 0, rowSpan: 1, rows: 1)
        case .lastTwoThirds:
            return gridCell(col: 1, colSpan: 2, cols: 3, row: 0, rowSpan: 1, rows: 1)
        case .topLeftQuarter:
            return gridCell(col: 0, colSpan: 1, cols: 2, row: 0, rowSpan: 1, rows: 2)
        case .topRightQuarter:
            return gridCell(col: 1, colSpan: 1, cols: 2, row: 0, rowSpan: 1, rows: 2)
        case .bottomLeftQuarter:
            return gridCell(col: 0, colSpan: 1, cols: 2, row: 1, rowSpan: 1, rows: 2)
        case .bottomRightQuarter:
            return gridCell(col: 1, colSpan: 1, cols: 2, row: 1, rowSpan: 1, rows: 2)
        case .center:
            let w = outer.width * config.centerRatio
            let h = outer.height * config.centerRatio
            let x = outer.minX + (outer.width - w) / 2
            let y = outer.minY + (outer.height - h) / 2
            return Rect(x: x, y: y, width: w, height: h)
        case .maximize:
            return outer
        case .nextDisplay, .previousDisplay:
            return outer
        }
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
        let finalWidth = max(slot.width, minWidth)
        let finalHeight = max(slot.height, minHeight)

        let candidate = Rect(
            x: slot.x,
            y: slot.y,
            width: finalWidth,
            height: finalHeight
        )
        return candidate.clampedOrigin(within: bounds)
    }
}
