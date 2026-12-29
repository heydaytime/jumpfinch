import AppKit
import Carbon.HIToolbox

package enum WindowFocus: Equatable {
    case assigned(UUID)
    case otherWindow(UUID)
    case elsewhere

    package var destinationID: UUID? {
        if case .assigned(let id) = self { return id }
        return nil
    }
}

@MainActor
package final class WindowEngine {
    private let slots = Slots()
    private lazy var watcher = AppWatcher(slots: slots)
    private lazy var keys = GlobalShortcuts { [weak self] in self?.perform($0) }
    private var bindings: [(Chord, ShortcutAction)] = []
    private var focus: WindowFocus = .elsewhere
    private var running = false
    private var recording = false
    package var onFocus: (WindowFocus) -> Void = { _ in }
    package var onError: (String) -> Void = { _ in }

    package init() {
        slots.onFocus = { [weak self] next in
            guard let self, focus != next else { return }
            focus = next
            onFocus(next)
        }
        slots.onError = { [weak self] in self?.onError($0) }
    }

    package func apply(_ settings: Settings) -> [String] {
        bindings = settings.bindings
        let destinationsChanged = slots.configure(settings)
        if !running || destinationsChanged { watcher.update() }
        running = true
        return recording ? [] : keys.register(bindings)
    }

    package func stop() {
        running = false
        bindings.removeAll()
        keys.stop()
        watcher.stop()
        slots.suspend()
    }

    @discardableResult
    package func setRecording(_ active: Bool) -> [String]? {
        guard recording != active else { return nil }
        recording = active
        guard running else { return nil }
        if !active { return keys.register(bindings) }
        keys.stop()
        return nil
    }

    package func perform(_ action: ShortcutAction) {
        guard running, !recording else { return }
        switch action {
        case let .jump(id): slots.go(id)
        case let .pin(id): pin(id)
        case .back: slots.back()
        case .toggleFill: slots.toggleFill()
        }
    }

    package func pin(_ id: UUID) {
        guard running, !recording else { return }
        slots.bind(id)
        watcher.update()
    }
}

extension Mods {
    var carbonFlags: UInt32 {
        var flags: UInt32 = 0
        if contains(.command) { flags |= UInt32(cmdKey) }
        if contains(.option) { flags |= UInt32(optionKey) }
        if contains(.control) { flags |= UInt32(controlKey) }
        if contains(.shift) { flags |= UInt32(shiftKey) }
        return flags
    }
}

/// Register only the chosen combinations. No event tap or keyboard monitoring is needed.
@MainActor
private final class GlobalShortcuts {
    private static let signature: OSType = 0x4A464348 // JFCH
    private var handler: EventHandlerRef?
    private var nextID: UInt32 = 0
    private var entries: [UInt32: (key: Chord, action: ShortcutAction, ref: EventHotKeyRef)] = [:]
    private let dispatch: (ShortcutAction) -> Void

    init(dispatch: @escaping (ShortcutAction) -> Void) {
        self.dispatch = dispatch
    }

    isolated deinit { stop() }

    func stop() {
        for entry in entries.values { UnregisterEventHotKey(entry.ref) }
        entries.removeAll()
        if let handler { RemoveEventHandler(handler) }
        handler = nil
    }

    func register(_ bindings: [(Chord, ShortcutAction)]) -> [String] {
        guard !bindings.isEmpty else {
            stop()
            return []
        }
        if handler == nil {
            var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            let status = InstallEventHandler(GetEventDispatcherTarget(), { _, event, context in
                guard let context, let event else { return OSStatus(eventNotHandledErr) }
                var id = EventHotKeyID()
                let status = GetEventParameter(event, EventParamName(kEventParamDirectObject),
                                               EventParamType(typeEventHotKeyID), nil,
                                               MemoryLayout<EventHotKeyID>.size, nil, &id)
                guard status == noErr else { return status }
                return MainActor.assumeIsolated {
                    let owner = Unmanaged<GlobalShortcuts>.fromOpaque(context).takeUnretainedValue()
                    guard id.signature == GlobalShortcuts.signature,
                          let action = owner.entries[id.id]?.action else { return OSStatus(eventNotHandledErr) }
                    owner.dispatch(action)
                    return noErr
                }
            }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), &handler)
            guard status == noErr else { return ["macOS could not start shortcuts (error \(status))."] }
        }

        // Editing one destination must not relinquish unrelated registrations.
        let desired = Dictionary(uniqueKeysWithValues: bindings)
        var kept = Set<Chord>()
        for (id, entry) in entries {
            if desired[entry.key] == entry.action {
                kept.insert(entry.key)
            } else {
                UnregisterEventHotKey(entry.ref)
                entries.removeValue(forKey: id)
            }
        }

        var issues: [String] = []
        for (key, action) in bindings where !kept.contains(key) {
            nextID &+= 1
            let id = EventHotKeyID(signature: Self.signature, id: nextID)
            var ref: EventHotKeyRef?
            let status = RegisterEventHotKey(UInt32(key.keycode), key.mods.carbonFlags, id,
                                             GetEventDispatcherTarget(), OptionBits(kEventHotKeyExclusive), &ref)
            if status == noErr, let ref {
                entries[id.id] = (key, action, ref)
            } else if status == eventHotKeyExistsErr {
                issues.append("\(key.label) is already in use. Choose another shortcut.")
            } else {
                issues.append("macOS rejected \(key.label) (error \(status)). Try another key combination.")
            }
        }
        return issues
    }
}
