import Carbon.HIToolbox
import ClippyCore
import Foundation

public enum HotKeyError: LocalizedError, Sendable {
    case invalidSpec
    case registrationFailed(OSStatus)

    public var errorDescription: String? {
        switch self {
        case .invalidSpec:
            return "Choose a modifier (⌘, ⌥, or ⌃) plus a letter, number, or Space."
        case .registrationFailed(let status):
            if status == OSStatus(eventHotKeyExistsErr) {
                return "That shortcut is already claimed by macOS or another app. Pick a different combo."
            }
            return "Could not register shortcut (error \(status)). Try another combo."
        }
    }
}

private final class HotKeyCarbonHandles: @unchecked Sendable {
    var eventHandlerRef: EventHandlerRef?
    var hotKeyRef: EventHotKeyRef?

    deinit {
        if let hotKeyRef {
            UnregisterEventHotKey(hotKeyRef)
        }
        if let eventHandlerRef {
            RemoveEventHandler(eventHandlerRef)
        }
    }
}

private final class HotKeyCallbackBox: @unchecked Sendable {
    weak var manager: HotKeyManager?
}

@MainActor
public final class HotKeyManager {
    private static let signature: OSType = 0x434C_5059 // 'CLPY'
    private static let hotKeyIDValue: UInt32 = 1

    private let handles = HotKeyCarbonHandles()
    private let callbackBox = HotKeyCallbackBox()
    private var activeSpec: HotKeySpec?
    private var isSuspended = false

    public var onHotKeyPressed: (@MainActor () -> Void)?

    public init() {
        callbackBox.manager = self
    }

    @discardableResult
    public func register(spec: HotKeySpec) -> Result<Void, HotKeyError> {
        guard spec.isValid else {
            return .failure(.invalidSpec)
        }

        installHandlerIfNeeded()
        unregisterCurrentHotKey()

        activeSpec = spec
        if isSuspended {
            return .success(())
        }

        return bindCarbonHotKey(spec)
    }

    /// Temporarily unregisters the active Carbon hotkey while the user records a new shortcut.
    public func suspend() {
        guard !isSuspended else { return }
        isSuspended = true
        unregisterCurrentHotKey()
    }

    /// Re-registers the active Carbon hotkey after shortcut recording finishes or cancels.
    @discardableResult
    public func resume() -> Result<Void, HotKeyError> {
        guard isSuspended else { return .success(()) }
        isSuspended = false
        guard let activeSpec else { return .success(()) }
        return bindCarbonHotKey(activeSpec)
    }

    public func unregisterAll() {
        unregisterCurrentHotKey()
        activeSpec = nil
    }

    private func installHandlerIfNeeded() {
        guard handles.eventHandlerRef == nil else { return }

        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        let userData = Unmanaged.passUnretained(callbackBox).toOpaque()
        let callback: EventHandlerUPP = { _, event, userData in
            guard let event, let userData else {
                return OSStatus(eventNotHandledErr)
            }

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

            guard status == noErr,
                  hotKeyID.signature == HotKeyManager.signature,
                  hotKeyID.id == HotKeyManager.hotKeyIDValue else {
                return OSStatus(eventNotHandledErr)
            }

            let box = Unmanaged<HotKeyCallbackBox>.fromOpaque(userData).takeUnretainedValue()
            if Thread.isMainThread {
                MainActor.assumeIsolated {
                    box.manager?.handleHotKeyPressed()
                }
            } else {
                DispatchQueue.main.async {
                    box.manager?.handleHotKeyPressed()
                }
            }
            return noErr
        }

        var handlerRef: EventHandlerRef?
        let status = InstallEventHandler(
            GetApplicationEventTarget(),
            callback,
            1,
            &eventType,
            userData,
            &handlerRef
        )
        if status == noErr {
            handles.eventHandlerRef = handlerRef
        }
    }

    private func bindCarbonHotKey(_ spec: HotKeySpec) -> Result<Void, HotKeyError> {
        let hotKeyID = EventHotKeyID(signature: Self.signature, id: Self.hotKeyIDValue)
        var newRef: EventHotKeyRef?
        let status = RegisterEventHotKey(
            spec.keyCode,
            spec.carbonModifiers,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &newRef
        )

        guard status == noErr, let newRef else {
            return .failure(.registrationFailed(status))
        }

        handles.hotKeyRef = newRef
        return .success(())
    }

    private func unregisterCurrentHotKey() {
        if let existing = handles.hotKeyRef {
            UnregisterEventHotKey(existing)
            handles.hotKeyRef = nil
        }
    }

    private func handleHotKeyPressed() {
        guard !isSuspended else { return }
        onHotKeyPressed?()
    }
}
