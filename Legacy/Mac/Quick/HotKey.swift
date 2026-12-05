import Carbon.HIToolbox

/// A shortcut that works from any app, through Carbon's hot keys: still the system's way to
/// register one without asking for Accessibility access. Held for as long as it should work.
final class HotKey {
    struct Combination: Equatable {
        let keyCode: UInt32
        let modifiers: UInt32

        /// ⌥Space: the quick window.
        static let optionSpace = Combination(
            keyCode: UInt32(kVK_Space), modifiers: UInt32(optionKey))
        /// ⌃⌥Space, for when another app such as a launcher has ⌥Space.
        static let controlOptionSpace = Combination(
            keyCode: UInt32(kVK_Space), modifiers: UInt32(optionKey | controlKey))
    }

    private var reference: EventHotKeyRef?
    private let id: UInt32
    /// Whether the system gave us the combination; another app may hold it.
    private(set) var isRegistered = false

    private static var next: UInt32 = 1
    private static var handlers: [UInt32: () -> Void] = [:]
    private static var installed = false

    init(_ combination: Combination, pressed: @escaping () -> Void) {
        id = Self.next
        Self.next += 1
        Self.installHandler()
        Self.handlers[id] = pressed
        let hotKeyID = EventHotKeyID(signature: OSType(0x4B55_4D4F), id: id)  // "KUMO"
        let status = RegisterEventHotKey(
            combination.keyCode, combination.modifiers, hotKeyID, GetApplicationEventTarget(), 0,
            &reference)
        isRegistered = status == noErr
    }

    /// Lets the combination go, for another app or another choice.
    func unregister() {
        if let reference { UnregisterEventHotKey(reference) }
        reference = nil
        isRegistered = false
        Self.handlers[id] = nil
    }

    /// One handler for every hot key: it finds which was pressed by its id.
    private static func installHandler() {
        guard !installed else { return }
        installed = true
        var type = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, _ in
                var hotKeyID = EventHotKeyID()
                GetEventParameter(
                    event, EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID),
                    nil, MemoryLayout<EventHotKeyID>.size, nil, &hotKeyID)
                let id = hotKeyID.id
                Task { @MainActor in HotKey.handlers[id]?() }
                return noErr
            }, 1, &type, nil, nil)
    }
}
