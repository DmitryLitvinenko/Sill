import Foundation

public enum ModifierFlag: String, CaseIterable, Codable, Hashable, Sendable {
    case control
    case option
    case shift
    case command

    public var symbol: String {
        switch self {
        case .control: return "⌃"
        case .option: return "⌥"
        case .shift: return "⇧"
        case .command: return "⌘"
        }
    }

    public var carbonMask: UInt32 {
        switch self {
        case .command: return 1 << 8   // cmdKey
        case .shift: return 1 << 9     // shiftKey
        case .option: return 1 << 11   // optionKey
        case .control: return 1 << 12  // controlKey
        }
    }

    public static func parse(_ token: String) -> ModifierFlag? {
        switch token.lowercased() {
        case "ctrl", "control": return .control
        case "opt", "option", "alt": return .option
        case "shift": return .shift
        case "cmd", "command": return .command
        default: return nil
        }
    }
}

public enum KeyCode: String, CaseIterable, Codable, Hashable, Sendable {
    case left, right, up, down
    case returnKey = "return"
    case space, tab
    case a, b, c, d, e, f, g, h, i, j, k, l, m
    case n, o, p, q, r, s, t, u, v, w, x, y, z
    case zero = "0", one = "1", two = "2", three = "3", four = "4"
    case five = "5", six = "6", seven = "7", eight = "8", nine = "9"

    public var symbol: String {
        switch self {
        case .left: return "←"
        case .right: return "→"
        case .up: return "↑"
        case .down: return "↓"
        case .returnKey: return "↩"
        case .space: return "␣"
        case .tab: return "⇥"
        default: return rawValue.uppercased()
        }
    }

    /// Standard macOS Carbon virtual key codes (HIToolbox/Events.h).
    public var carbonVirtualKeyCode: UInt32 {
        switch self {
        case .a: return 0x00
        case .s: return 0x01
        case .d: return 0x02
        case .f: return 0x03
        case .h: return 0x04
        case .g: return 0x05
        case .z: return 0x06
        case .x: return 0x07
        case .c: return 0x08
        case .v: return 0x09
        case .b: return 0x0B
        case .q: return 0x0C
        case .w: return 0x0D
        case .e: return 0x0E
        case .r: return 0x0F
        case .y: return 0x10
        case .t: return 0x11
        case .one: return 0x12
        case .two: return 0x13
        case .three: return 0x14
        case .four: return 0x15
        case .six: return 0x16
        case .five: return 0x17
        case .nine: return 0x19
        case .seven: return 0x1A
        case .eight: return 0x1C
        case .zero: return 0x1D
        case .o: return 0x1F
        case .u: return 0x20
        case .i: return 0x22
        case .p: return 0x23
        case .returnKey: return 0x24
        case .l: return 0x25
        case .j: return 0x26
        case .k: return 0x28
        case .n: return 0x2D
        case .m: return 0x2E
        case .tab: return 0x30
        case .space: return 0x31
        case .left: return 0x7B
        case .right: return 0x7C
        case .down: return 0x7D
        case .up: return 0x7E
        }
    }

    public static func parse(_ token: String) -> KeyCode? {
        switch token.lowercased() {
        case "enter", "return": return .returnKey
        default: return KeyCode(rawValue: token.lowercased())
        }
    }
}

public enum HotkeyParseError: Error, Equatable, Sendable {
    case emptyInput
    case missingKey
    case invalidToken(String)
}

public struct HotkeyShortcut: Codable, Equatable, Hashable, Sendable {
    public let modifiers: Set<ModifierFlag>
    public let key: KeyCode

    public init(modifiers: Set<ModifierFlag>, key: KeyCode) {
        self.modifiers = modifiers
        self.key = key
    }

    public var carbonModifiers: UInt32 {
        modifiers.reduce(0) { $0 | $1.carbonMask }
    }

    public var displayString: String {
        let orderedModifiers: [ModifierFlag] = [.control, .option, .shift, .command]
        let modString = orderedModifiers
            .filter { modifiers.contains($0) }
            .map(\.symbol)
            .joined()
        return modString + key.symbol
    }

    public static func parse(_ raw: String) throws -> HotkeyShortcut {
        let tokens = raw
            .split(separator: "+")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        guard !tokens.isEmpty else {
            throw HotkeyParseError.emptyInput
        }

        var parsedModifiers: Set<ModifierFlag> = []
        var parsedKey: KeyCode?

        for (index, token) in tokens.enumerated() {
            let isLast = (index == tokens.count - 1)
            if !isLast {
                guard let modifier = ModifierFlag.parse(token) else {
                    throw HotkeyParseError.invalidToken(token)
                }
                parsedModifiers.insert(modifier)
            } else {
                if ModifierFlag.parse(token) != nil {
                    throw HotkeyParseError.missingKey
                }
                guard let key = KeyCode.parse(token) else {
                    throw HotkeyParseError.invalidToken(token)
                }
                parsedKey = key
            }
        }

        guard let key = parsedKey else {
            throw HotkeyParseError.missingKey
        }
        return HotkeyShortcut(modifiers: parsedModifiers, key: key)
    }
}

public struct SillConfig: Codable, Equatable, Sendable {
    public var isEnabled: Bool
    public var hotkeysEnabled: Bool
    public var elasticResizeEnabled: Bool
    public var swapModeEnabled: Bool
    public var windowGap: Double
    public var centerRatio: Double
    public var shortcuts: [LayoutPreset: HotkeyShortcut]
    public var customPresets: [CustomPreset]
    public var savedLayouts: [SavedLayout]

    public init(
        isEnabled: Bool = true,
        hotkeysEnabled: Bool = true,
        elasticResizeEnabled: Bool = false,
        swapModeEnabled: Bool = false,
        windowGap: Double = 0,
        centerRatio: Double = 0.7,
        shortcuts: [LayoutPreset: HotkeyShortcut],
        customPresets: [CustomPreset] = [],
        savedLayouts: [SavedLayout] = []
    ) {
        self.isEnabled = isEnabled
        self.hotkeysEnabled = hotkeysEnabled
        self.elasticResizeEnabled = elasticResizeEnabled
        self.swapModeEnabled = swapModeEnabled
        self.windowGap = windowGap
        self.centerRatio = centerRatio
        self.shortcuts = shortcuts
        self.customPresets = customPresets
        self.savedLayouts = savedLayouts
    }

    enum CodingKeys: String, CodingKey {
        case isEnabled
        case hotkeysEnabled
        case elasticResizeEnabled
        case swapModeEnabled
        case windowGap
        case centerRatio
        case shortcuts
        case customPresets
        case savedLayouts
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.isEnabled = try container.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? true
        self.hotkeysEnabled = try container.decodeIfPresent(Bool.self, forKey: .hotkeysEnabled) ?? true
        self.elasticResizeEnabled = try container.decodeIfPresent(Bool.self, forKey: .elasticResizeEnabled) ?? false
        self.swapModeEnabled = try container.decodeIfPresent(Bool.self, forKey: .swapModeEnabled) ?? false
        self.windowGap = try container.decodeIfPresent(Double.self, forKey: .windowGap) ?? 0
        self.centerRatio = try container.decodeIfPresent(Double.self, forKey: .centerRatio) ?? 0.7
        self.shortcuts = try container.decodeIfPresent([LayoutPreset: HotkeyShortcut].self, forKey: .shortcuts)
            ?? SillConfig.default.shortcuts
        self.customPresets = try container.decodeIfPresent([CustomPreset].self, forKey: .customPresets) ?? []
        self.savedLayouts = try container.decodeIfPresent([SavedLayout].self, forKey: .savedLayouts) ?? []
    }

    public var layoutConfiguration: LayoutConfiguration {
        LayoutConfiguration(windowGap: windowGap, centerRatio: centerRatio)
    }

    public static let `default` = SillConfig(
        isEnabled: true,
        hotkeysEnabled: true,
        windowGap: 0,
        centerRatio: 0.7,
        shortcuts: [
            .leftHalf: HotkeyShortcut(modifiers: [.control, .option], key: .left),
            .rightHalf: HotkeyShortcut(modifiers: [.control, .option], key: .right),
            .topHalf: HotkeyShortcut(modifiers: [.control, .option], key: .up),
            .bottomHalf: HotkeyShortcut(modifiers: [.control, .option], key: .down),
            .firstThird: HotkeyShortcut(modifiers: [.control, .option], key: .d),
            .centerThird: HotkeyShortcut(modifiers: [.control, .option], key: .f),
            .lastThird: HotkeyShortcut(modifiers: [.control, .option], key: .g),
            .firstTwoThirds: HotkeyShortcut(modifiers: [.control, .option], key: .e),
            .lastTwoThirds: HotkeyShortcut(modifiers: [.control, .option], key: .t),
            .topLeftQuarter: HotkeyShortcut(modifiers: [.control, .option], key: .u),
            .topRightQuarter: HotkeyShortcut(modifiers: [.control, .option], key: .i),
            .bottomLeftQuarter: HotkeyShortcut(modifiers: [.control, .option], key: .j),
            .bottomRightQuarter: HotkeyShortcut(modifiers: [.control, .option], key: .k),
            .center: HotkeyShortcut(modifiers: [.control, .option], key: .c),
            .maximize: HotkeyShortcut(modifiers: [.control, .option], key: .returnKey),
            .nextDisplay: HotkeyShortcut(modifiers: [.control, .option, .command], key: .right),
            .previousDisplay: HotkeyShortcut(modifiers: [.control, .option, .command], key: .left)
        ]
    )
}

public enum ConfigValidationError: Equatable, Hashable, Sendable {
    case missingModifier(LayoutPreset)
    case duplicateShortcut(HotkeyShortcut, [LayoutPreset])
    case reservedSystemShortcut(LayoutPreset, HotkeyShortcut)
    case invalidWindowGap(Double)
    case invalidCenterRatio(Double)
}

public enum ConfigValidator {
    private static let reservedShortcuts: Set<HotkeyShortcut> = [
        HotkeyShortcut(modifiers: [.command], key: .q),
        HotkeyShortcut(modifiers: [.command], key: .w),
        HotkeyShortcut(modifiers: [.command], key: .h),
        HotkeyShortcut(modifiers: [.command], key: .m),
        HotkeyShortcut(modifiers: [.command], key: .tab),
        HotkeyShortcut(modifiers: [.command], key: .space),
        HotkeyShortcut(modifiers: [.command], key: .c),
        HotkeyShortcut(modifiers: [.command], key: .v),
        HotkeyShortcut(modifiers: [.command], key: .x),
        HotkeyShortcut(modifiers: [.command], key: .z)
    ]

    public static func validate(_ config: SillConfig) -> [ConfigValidationError] {
        var errors: [ConfigValidationError] = []

        if config.windowGap < 0 || config.windowGap > 64 {
            errors.append(.invalidWindowGap(config.windowGap))
        }
        if config.centerRatio < 0.2 || config.centerRatio > 1.0 {
            errors.append(.invalidCenterRatio(config.centerRatio))
        }

        var byShortcut: [HotkeyShortcut: [LayoutPreset]] = [:]

        for preset in LayoutPreset.allCases {
            guard let shortcut = config.shortcuts[preset] else { continue }
            if shortcut.modifiers.isEmpty {
                errors.append(.missingModifier(preset))
            }
            if reservedShortcuts.contains(shortcut) {
                errors.append(.reservedSystemShortcut(preset, shortcut))
            }
            byShortcut[shortcut, default: []].append(preset)
        }

        for (shortcut, presets) in byShortcut where presets.count > 1 {
            errors.append(.duplicateShortcut(shortcut, presets))
        }

        return errors
    }
}

public enum SillConfigCodec {
    public static func encode(_ config: SillConfig) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(config)
    }

    public static func decode(_ data: Data) throws -> SillConfig {
        let decoder = JSONDecoder()
        return try decoder.decode(SillConfig.self, from: data)
    }
}
