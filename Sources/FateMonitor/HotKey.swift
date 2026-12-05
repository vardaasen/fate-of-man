import Carbon.HIToolbox

/// Global hurtigtast via Carbon `RegisterEventHotKey`. Krever ikke Accessibility-tillatelse,
/// fordi appen bare får beskjed om sin egen registrerte tast og ikke ser andre tastetrykk.
@MainActor
final class HotKey {
    static let defaultKeyCode = UInt32(kVK_ANSI_F)
    static let defaultModifiers = UInt32(controlKey | optionKey | cmdKey)

    private var hotKeyRef: EventHotKeyRef?
    private var handlerRef: EventHandlerRef?
    private let action: @MainActor () -> Void

    var isRegistered: Bool { hotKeyRef != nil }

    init(keyCode: UInt32, modifiers: UInt32, action: @escaping @MainActor () -> Void) {
        self.action = action

        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let me = Unmanaged.passUnretained(self).toOpaque()
        let installed = InstallEventHandler(GetApplicationEventTarget(), { _, _, userData in
            guard let userData else { return OSStatus(eventNotHandledErr) }
            // Carbon-hendelser leveres på hovedtråden.
            MainActor.assumeIsolated {
                Unmanaged<HotKey>.fromOpaque(userData).takeUnretainedValue().action()
            }
            return noErr
        }, 1, &spec, me, &handlerRef)
        guard installed == noErr else { return }

        let id = EventHotKeyID(signature: OSType(0x4641_5445) /* "FATE" */, id: 1)
        let status = RegisterEventHotKey(keyCode, modifiers, id, GetApplicationEventTarget(), 0, &hotKeyRef)
        if status != noErr { hotKeyRef = nil }
    }

    func unregister() {
        if let hotKeyRef { UnregisterEventHotKey(hotKeyRef) }
        if let handlerRef { RemoveEventHandler(handlerRef) }
        hotKeyRef = nil
        handlerRef = nil
    }
}
