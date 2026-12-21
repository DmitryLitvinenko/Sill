import Foundation

public struct CustomPreset: Codable, Equatable, Hashable, Identifiable, Sendable {
    public let id: String
    public var name: String
    public var xFraction: Double
    public var yFraction: Double
    public var widthFraction: Double
    public var heightFraction: Double

    public init(
        id: String = UUID().uuidString,
        name: String,
        xFraction: Double,
        yFraction: Double,
        widthFraction: Double,
        heightFraction: Double
    ) {
        self.id = id
        self.name = name
        self.xFraction = xFraction
        self.yFraction = yFraction
        self.widthFraction = widthFraction
        self.heightFraction = heightFraction
    }

    /// Captures a CustomPreset from an existing window frame on a display,
    /// rounding fractions cleanly to 2 decimal places (1% increments).
    public static func capture(
        id: String = UUID().uuidString,
        name: String,
        windowFrame: Rect,
        display: Display
    ) -> CustomPreset? {
        let usable = display.usableFrame
        guard !usable.isEmpty else { return nil }

        func round2(_ v: Double) -> Double {
            (v * 100).rounded() / 100
        }

        let rawX = (windowFrame.minX - usable.minX) / usable.width
        let rawY = (windowFrame.minY - usable.minY) / usable.height
        let rawW = windowFrame.width / usable.width
        let rawH = windowFrame.height / usable.height

        let clampedX = min(max(round2(rawX), 0), 0.9)
        let clampedY = min(max(round2(rawY), 0), 0.9)
        let clampedW = min(max(round2(rawW), 0.1), 1.0 - clampedX)
        let clampedH = min(max(round2(rawH), 0.1), 1.0 - clampedY)

        return CustomPreset(
            id: id,
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            xFraction: clampedX,
            yFraction: clampedY,
            widthFraction: clampedW,
            heightFraction: clampedH
        )
    }

    public var summaryLabel: String {
        let w = Int((widthFraction * 100).rounded())
        let h = Int((heightFraction * 100).rounded())
        return "\(w)%×\(h)%"
    }
}

public enum CustomPresetValidationError: Equatable, Hashable, Sendable {
    case emptyName
    case sizeTooSmall
    case outOfBounds
}

public enum CustomPresetValidator {
    public static func validate(_ preset: CustomPreset) -> [CustomPresetValidationError] {
        var errors: [CustomPresetValidationError] = []

        if preset.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            errors.append(.emptyName)
        }
        if preset.widthFraction < 0.1 || preset.heightFraction < 0.1 {
            errors.append(.sizeTooSmall)
        }
        let eps = 0.0001
        if preset.xFraction < -eps || preset.yFraction < -eps
            || preset.xFraction + preset.widthFraction > 1.0 + eps
            || preset.yFraction + preset.heightFraction > 1.0 + eps {
            errors.append(.outOfBounds)
        }
        return errors
    }
}
