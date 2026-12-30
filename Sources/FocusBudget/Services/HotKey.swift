import Foundation
import Carbon.HIToolbox

/// System-wide shortcut (default ⌃⌥F, spec N1). Carbon hot keys need no permission.
@MainActor
final class GlobalHotKey {
    private var ref: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private static var lastID: UInt32 = 0
    private let id: UInt32
    var action: (() -> Void)?

    init() { Self.lastID += 1; id = Self.lastID }

    private static let returnKey: Character = "\r"
    private static let keyCodes: [Character: UInt32] = [
        "A": 0, "S": 1, "D": 2, "F": 3, "H": 4, "G": 5, "Z": 6, "X": 7, "C": 8, "V": 9, "B": 11, "Q": 12, "W": 13,
        "E": 14, "R": 15, "Y": 16, "T": 17, "O": 31, "U": 32, "I": 34, "P": 35, "L": 37, "J": 38, "K": 40, "N": 45, "M": 46, "\r": 36
    ]
    static let letters: [String] = keyCodes.keys.filter { $0 != returnKey }.map(String.init).sorted()

    func register(letter: String, control: Bool = true, option: Bool = true, command: Bool = false, shift: Bool = false) {
        unregister()
        guard let ch = letter.uppercased().first, let code = Self.keyCodes[ch] else { return }
        var mods: UInt32 = 0
        if control { mods |= UInt32(controlKey) }
        if option { mods |= UInt32(optionKey) }
        if command { mods |= UInt32(cmdKey) }
        if shift { mods |= UInt32(shiftKey) }

        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let selfPtr = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(GetApplicationEventTarget(), { _, event, userData in
            guard let userData else { return noErr }
            let me = Unmanaged<GlobalHotKey>.fromOpaque(userData).takeUnretainedValue()
            // Every handler sees every shortcut, so each one answers only its own.
            var pressed = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &pressed)
            guard pressed.id == me.id else { return OSStatus(eventNotHandledErr) }
            DispatchQueue.main.async { me.action?() }
            return noErr
        }, 1, &spec, selfPtr, &handler)
        let hotKeyID = EventHotKeyID(signature: OSType(0x46424B59), id: id)   // 'FBKY'
        RegisterEventHotKey(code, mods, hotKeyID, GetApplicationEventTarget(), 0, &ref)
    }

    func unregister() {
        if let ref { UnregisterEventHotKey(ref) }
        if let handler { RemoveEventHandler(handler) }
        ref = nil; handler = nil
    }
}
