import Carbon.HIToolbox
import Foundation
import SillCore

public struct HotkeyRegistrationReport: Equatable, Sendable {
    public let registeredCount: Int
    public let skippedPresets: [LayoutPreset]

    public init(registeredCount: Int, skippedPresets: [LayoutPreset]) {
        self.registeredCount = registeredCount
        self.skippedPresets = skippedPresets
    }
}

@MainActor
public final class GlobalHotkeyManager {
    private static let signature: OSType = 0x53494C4C // 'SILL'

    private var eventHandlerRef: EventHandlerRef?
    private var hotKeyRefs: [UInt32: EventHotKeyRef] = [:]
    private var presetByID: [UInt32: LayoutPreset] = [:]
    private var onTrigger: ((LayoutPreset) -> Void)?

    public init() {}

    public func shutdown() {
        unregisterAll()
        if let handler = eventHandlerRef {
            RemoveEventHandler(handler)
            eventHandlerRef = nil
        }
    }

    public func register(
        config: SillConfig,
        onTrigger: @escaping (LayoutPreset) -> Void
    ) -> HotkeyRegistrationReport {
        unregisterAll()
        self.onTrigger = onTrigger

        guard config.isEnabled && config.hotkeysEnabled else {
            return HotkeyRegistrationReport(registeredCount: 0, skippedPresets: [])
        }

        installEventHandlerIfNeeded()

        let validationErrors = ConfigValidator.validate(config)
        let blockedPresets = Self.extractBlockedPresets(from: validationErrors)

        var nextID: UInt32 = 1
        var registeredCount = 0
        var skipped: [LayoutPreset] = []

        for preset in LayoutPreset.allCases {
            guard let shortcut = config.shortcuts[preset] else { continue }
            if blockedPresets.contains(preset) {
                skipped.append(preset)
                continue
            }

            let hotKeyID = EventHotKeyID(signature: Self.signature, id: nextID)
            var ref: EventHotKeyRef?
            let status = RegisterEventHotKey(
                shortcut.key.carbonVirtualKeyCode,
                shortcut.carbonModifiers,
                hotKeyID,
                GetApplicationEventTarget(),
                0,
                &ref
            )

            if status == noErr, let ref {
                hotKeyRefs[nextID] = ref
                presetByID[nextID] = preset
                registeredCount += 1
            } else {
                skipped.append(preset)
            }
            nextID += 1
        }

        return HotkeyRegistrationReport(registeredCount: registeredCount, skippedPresets: skipped)
    }

    public func unregisterAll() {
        for ref in hotKeyRefs.values {
            UnregisterEventHotKey(ref)
        }
        hotKeyRefs.removeAll()
        presetByID.removeAll()
    }

    private func installEventHandlerIfNeeded() {
        guard eventHandlerRef == nil else { return }

        var eventSpec = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        let selfPtr = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, userData -> OSStatus in
                guard let event, let userData else { return noErr }
                var hotKeyID = EventHotKeyID()
                let status = GetEventParameter(
                    event,
                    EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID),
                    nil,
                    MemoryLayout<EventHotKeyID>.size,
                    nil,
                    &hotKeyID
                )
                guard status == noErr else { return status }

                let manager = Unmanaged<GlobalHotkeyManager>.fromOpaque(userData).takeUnretainedValue()
                let id = hotKeyID.id
                MainActor.assumeIsolated {
                    manager.handleHotKey(id: id)
                }
                return noErr
            },
            1,
            &eventSpec,
            selfPtr,
            &eventHandlerRef
        )
    }

    private func handleHotKey(id: UInt32) {
        guard let preset = presetByID[id] else { return }
        onTrigger?(preset)
    }

    private static func extractBlockedPresets(from errors: [ConfigValidationError]) -> Set<LayoutPreset> {
        var blocked: Set<LayoutPreset> = []
        for error in errors {
            switch error {
            case .missingModifier(let preset):
                blocked.insert(preset)
            case .reservedSystemShortcut(let preset, _):
                blocked.insert(preset)
            case .duplicateShortcut(_, let presets):
                // Keep the first preset and skip duplicates to avoid ambiguous registration
                for duplicate in presets.dropFirst() {
                    blocked.insert(duplicate)
                }
            case .invalidWindowGap, .invalidCenterRatio:
                break
            }
        }
        return blocked
    }
}
