import AppKit
import Carbon.HIToolbox

/// The key combinations that can open Thinglet from any app.
enum Shortcut: String, CaseIterable {
    case controlOptionCommandT, controlShiftT, optionCommandT

    private static let key = "shortcut"
    private static let off = "off"

    /// The one in use, or nil when it is turned off.
    static var current: Shortcut? {
        get {
            guard let saved = UserDefaults.standard.string(forKey: key) else { return .controlOptionCommandT }
            return Shortcut(rawValue: saved)
        }
        set { UserDefaults.standard.set(newValue?.rawValue ?? off, forKey: key) }
    }

    var title: String {
        switch self {
        case .controlOptionCommandT: "⌃⌥⌘T"
        case .controlShiftT: "⌃⇧T"
        case .optionCommandT: "⌥⌘T"
        }
    }

    fileprivate var modifiers: Int {
        switch self {
        case .controlOptionCommandT: controlKey | optionKey | cmdKey
        case .controlShiftT: controlKey | shiftKey
        case .optionCommandT: optionKey | cmdKey
        }
    }
}

/// Listens for a shortcut in every app. Unlike watching the keyboard, this needs no permission.
@MainActor
final class HotKey {
    var onPress: () -> Void = {}
    private var hotKey: EventHotKeyRef?
    private var handler: EventHandlerRef?

    /// Replaces the shortcut. Returns false when macOS refuses the new one.
    @discardableResult
    func use(_ shortcut: Shortcut?) -> Bool {
        if let hotKey { UnregisterEventHotKey(hotKey) }
        hotKey = nil
        guard let shortcut else { return true }
        installHandler()
        let id = EventHotKeyID(signature: 0x5448_4E47, id: 1) // "THNG"
        return RegisterEventHotKey(
            UInt32(kVK_ANSI_T), UInt32(shortcut.modifiers), id, GetApplicationEventTarget(), 0, &hotKey
        ) == noErr
    }

    /// The handler points at this object, which lives as long as the app.
    private func installHandler() {
        guard handler == nil else { return }
        var pressed = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, context in
            guard let context else { return noErr }
            MainActor.assumeIsolated {
                Unmanaged<HotKey>.fromOpaque(context).takeUnretainedValue().onPress()
            }
            return noErr
        }, 1, &pressed, Unmanaged.passUnretained(self).toOpaque(), &handler)
    }
}
