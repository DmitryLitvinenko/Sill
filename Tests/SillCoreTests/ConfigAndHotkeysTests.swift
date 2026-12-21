import Foundation
import Testing
@testable import SillCore

@Suite("Config & Hotkey Parsing and Validation")
struct ConfigAndHotkeysTests {
    @Test("Default configuration is valid and has conflict-free shortcuts")
    func defaultConfigIsValid() {
        let errors = ConfigValidator.validate(.default)
        #expect(errors.isEmpty)
        #expect(SillConfig.default.hotkeysEnabled == true)
        #expect(SillConfig.default.isEnabled == true)
    }

    @Test("Parses hotkey strings case-insensitively and formats macOS symbols")
    func parseAndFormatHotkey() throws {
        let shortcut = try HotkeyShortcut.parse("Ctrl + Opt + Left")
        #expect(shortcut.modifiers == [.control, .option])
        #expect(shortcut.key == .left)
        #expect(shortcut.displayString == "⌃⌥←")

        let alt = try HotkeyShortcut.parse("control+option+return")
        #expect(alt.modifiers == [.control, .option])
        #expect(alt.key == .returnKey)
        #expect(alt.displayString == "⌃⌥↩")
    }

    @Test("Rejects malformed hotkey strings")
    func rejectsMalformedHotkeyStrings() {
        #expect(throws: HotkeyParseError.self) {
            _ = try HotkeyShortcut.parse("")
        }
        #expect(throws: HotkeyParseError.self) {
            _ = try HotkeyShortcut.parse("ctrl+opt")
        }
        #expect(throws: HotkeyParseError.self) {
            _ = try HotkeyShortcut.parse("super+a")
        }
        #expect(throws: HotkeyParseError.self) {
            _ = try HotkeyShortcut.parse("ctrl+unknownkey")
        }
    }

    @Test("Detects missing modifier on global hotkey")
    func detectsMissingModifier() {
        var config = SillConfig.default
        config.shortcuts[.leftHalf] = HotkeyShortcut(modifiers: [], key: .a)
        let errors = ConfigValidator.validate(config)
        #expect(errors.contains(.missingModifier(.leftHalf)))
    }

    @Test("Detects duplicate shortcut conflict across presets")
    func detectsDuplicateShortcut() {
        var config = SillConfig.default
        let shared = HotkeyShortcut(modifiers: [.control, .option], key: .left)
        config.shortcuts[.leftHalf] = shared
        config.shortcuts[.rightHalf] = shared

        let errors = ConfigValidator.validate(config)
        let hasDuplicate = errors.contains { error in
            if case let .duplicateShortcut(shortcut, presets) = error {
                return shortcut == shared && Set(presets) == Set([.leftHalf, .rightHalf])
            }
            return false
        }
        #expect(hasDuplicate)
    }

    @Test("Detects reserved macOS system shortcuts")
    func detectsReservedSystemShortcut() {
        var config = SillConfig.default
        let quitShortcut = HotkeyShortcut(modifiers: [.command], key: .q)
        config.shortcuts[.maximize] = quitShortcut

        let errors = ConfigValidator.validate(config)
        #expect(errors.contains(.reservedSystemShortcut(.maximize, quitShortcut)))
    }

    @Test("Detects out-of-range windowGap")
    func detectsInvalidWindowGap() {
        var negativeGap = SillConfig.default
        negativeGap.windowGap = -4
        #expect(ConfigValidator.validate(negativeGap).contains(.invalidWindowGap(-4)))

        var hugeGap = SillConfig.default
        hugeGap.windowGap = 120
        #expect(ConfigValidator.validate(hugeGap).contains(.invalidWindowGap(120)))
    }

    @Test("Encodes and decodes SillConfig JSON round-trip")
    func jsonRoundTrip() throws {
        var original = SillConfig.default
        original.windowGap = 8
        original.hotkeysEnabled = false
        original.shortcuts[.center] = HotkeyShortcut(modifiers: [.control, .option, .shift], key: .c)

        let data = try SillConfigCodec.encode(original)
        let decoded = try SillConfigCodec.decode(data)
        #expect(decoded == original)
    }
}
