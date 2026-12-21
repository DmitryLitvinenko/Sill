import Foundation

public struct LiveWindowDescriptor: Equatable, Hashable, Sendable {
    public let id: String
    public let bundleIdentifier: String
    public let appName: String
    public let windowTitle: String?
    public let isMinimized: Bool
    public let snapshot: WindowSnapshot

    public init(
        id: String,
        bundleIdentifier: String,
        appName: String,
        windowTitle: String? = nil,
        isMinimized: Bool = false,
        snapshot: WindowSnapshot
    ) {
        self.id = id
        self.bundleIdentifier = bundleIdentifier
        self.appName = appName
        self.windowTitle = windowTitle
        self.isMinimized = isMinimized
        self.snapshot = snapshot
    }
}

public struct SavedWindowEntry: Codable, Equatable, Hashable, Sendable {
    public let bundleIdentifier: String
    public let appName: String
    public let windowTitle: String?
    public let windowIndexInApp: Int
    public let xFraction: Double
    public let yFraction: Double
    public let widthFraction: Double
    public let heightFraction: Double

    public init(
        bundleIdentifier: String,
        appName: String,
        windowTitle: String? = nil,
        windowIndexInApp: Int = 0,
        xFraction: Double,
        yFraction: Double,
        widthFraction: Double,
        heightFraction: Double
    ) {
        self.bundleIdentifier = bundleIdentifier
        self.appName = appName
        self.windowTitle = windowTitle
        self.windowIndexInApp = windowIndexInApp
        self.xFraction = xFraction
        self.yFraction = yFraction
        self.widthFraction = widthFraction
        self.heightFraction = heightFraction
    }
}

public struct SavedLayout: Codable, Equatable, Hashable, Identifiable, Sendable {
    public let id: String
    public var name: String
    public let entries: [SavedWindowEntry]

    public init(
        id: String = UUID().uuidString,
        name: String,
        entries: [SavedWindowEntry]
    ) {
        self.id = id
        self.name = name
        self.entries = entries
    }

    public var appSummary: String {
        var uniqueApps: [String] = []
        for entry in entries where !uniqueApps.contains(entry.appName) {
            uniqueApps.append(entry.appName)
        }
        if uniqueApps.count <= 3 {
            return uniqueApps.joined(separator: ", ")
        }
        return uniqueApps.prefix(2).joined(separator: ", ") + " +\(uniqueApps.count - 2)"
    }
}

public struct SavedLayoutRestorePlan: Equatable, Hashable, Sendable {
    public let placements: [WindowPlacement]
    public let missingBundleIdentifiers: [String]

    public init(placements: [WindowPlacement], missingBundleIdentifiers: [String]) {
        self.placements = placements
        self.missingBundleIdentifiers = missingBundleIdentifiers
    }
}

public enum SavedLayoutEngine {
    public static func capture(
        id: String = UUID().uuidString,
        name: String,
        windows: [LiveWindowDescriptor],
        display: Display
    ) -> SavedLayout {
        let usable = display.usableFrame
        guard !usable.isEmpty else {
            return SavedLayout(id: id, name: name, entries: [])
        }

        var countByBundle: [String: Int] = [:]
        var entries: [SavedWindowEntry] = []

        for win in windows where win.snapshot.isMovable {
            let idx = countByBundle[win.bundleIdentifier, default: 0]
            countByBundle[win.bundleIdentifier] = idx + 1

            let xFrac = min(max((win.snapshot.frame.minX - usable.minX) / usable.width, 0), 0.95)
            let yFrac = min(max((win.snapshot.frame.minY - usable.minY) / usable.height, 0), 0.95)
            let wFrac = min(max(win.snapshot.frame.width / usable.width, 0.05), 1.0 - xFrac)
            let hFrac = min(max(win.snapshot.frame.height / usable.height, 0.05), 1.0 - yFrac)

            entries.append(
                SavedWindowEntry(
                    bundleIdentifier: win.bundleIdentifier,
                    appName: win.appName,
                    windowTitle: win.windowTitle,
                    windowIndexInApp: idx,
                    xFraction: round4(xFrac),
                    yFraction: round4(yFrac),
                    widthFraction: round4(wFrac),
                    heightFraction: round4(hFrac)
                )
            )
        }

        return SavedLayout(
            id: id,
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            entries: entries
        )
    }

    public static func restorePlan(
        for layout: SavedLayout,
        liveWindows: [LiveWindowDescriptor],
        display: Display
    ) -> SavedLayoutRestorePlan {
        let usable = display.usableFrame
        guard !usable.isEmpty else {
            return SavedLayoutRestorePlan(placements: [], missingBundleIdentifiers: [])
        }

        var usedWindowIDs: Set<String> = []
        var placements: [WindowPlacement] = []
        var missingBundles: [String] = []

        for entry in layout.entries {
            let candidates = liveWindows.filter {
                $0.bundleIdentifier == entry.bundleIdentifier
                    && ($0.snapshot.isMovable || $0.isMinimized)
                    && !usedWindowIDs.contains($0.id)
            }

            let matched: LiveWindowDescriptor?
            if let title = entry.windowTitle, !title.isEmpty,
               let byTitle = candidates.first(where: { $0.windowTitle == title }) {
                matched = byTitle
            } else {
                matched = candidates.first
            }

            guard let window = matched else {
                if !missingBundles.contains(entry.bundleIdentifier) {
                    missingBundles.append(entry.bundleIdentifier)
                }
                continue
            }

            usedWindowIDs.insert(window.id)

            let target = Rect(
                x: (usable.minX + usable.width * entry.xFraction).rounded(),
                y: (usable.minY + usable.height * entry.yFraction).rounded(),
                width: (usable.width * entry.widthFraction).rounded(),
                height: (usable.height * entry.heightFraction).rounded()
            )
            let clamped = target.clampedOrigin(within: usable)
            placements.append(WindowPlacement(windowID: window.id, frame: clamped))
        }

        return SavedLayoutRestorePlan(
            placements: placements,
            missingBundleIdentifiers: missingBundles
        )
    }

    private static func round4(_ value: Double) -> Double {
        (value * 10_000).rounded() / 10_000
    }
}
