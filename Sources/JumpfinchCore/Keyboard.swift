import CoreGraphics

/// One HID input value from the built-in keyboard, as the helper streams it.
public struct HIDInput: Equatable, Hashable, Sendable {
    public let page: UInt32
    public let usage: UInt32
    public let value: Int32
    public init(page: UInt32, usage: UInt32, value: Int32) {
        self.page = page
        self.usage = usage
        self.value = value
    }
}

/// An event for the agent to post.
public enum Action: Equatable, Sendable {
    case key(UInt16, down: Bool, flags: CGEventFlags)
    /// A modifier key changed; `flags` is the new modifier state.
    case modifiers(UInt16, flags: CGEventFlags)
    case media(MediaKey, down: Bool)
    /// An input this model doesn't know.
    case unknown(HIDInput)
}

/// Turns the built-in keyboard's raw key presses into the events a Mac keyboard with `layout` would produce.
/// It does what macOS's keyboard driver does for a keyboard it no longer sees: modifier state,
/// the Fn layer and the top-row media keys. Key repeat timing is left to the caller via `repeating`.
public struct Keyboard {
    private enum Press: Equatable {
        /// A binding specifies its own modifiers. Other keys follow the physical keyboard.
        case key(UInt16, mods: Mods?)
        case media(MediaKey)
    }

    private let layout: Layout
    // Multiple physical keys can produce the same logical modifier.
    private var modifierOwners: [UInt16: UInt16] = [:]
    private var heldModifiers: Set<UInt16> { Set(modifierOwners.values) }
    /// Screen Sharing can track modifier transitions independently of the flags on a key.
    /// Only the latest press can override physically held modifiers.
    private var postedModifiers: Set<UInt16> = []
    private var fn = false
    /// Non-modifier keys (and tapped modifier keys) held, by physical keycode, with what they produce.
    private var pressed: [UInt16: Press] = [:]
    private var repeatingKey: UInt16?

    public init(layout: Layout) { self.layout = layout }

    /// The down event the held key repeats, if the last key pressed is still held and repeats.
    public var repeating: Action? {
        guard let key = repeatingKey, let press = pressed[key] else { return nil }
        if case .media(let media) = press, !media.repeats { return nil }
        if case .key(let code, _) = press, [Key.capsLock, Key.missionControl, Key.spotlight, Key.dictation, Key.doNotDisturb].contains(code) {
            return nil
        }
        return action(press, down: true)
    }

    public mutating func handle(_ input: HIDInput) -> [Action] {
        if input.page == fnUsage.page && input.usage == fnUsage.usage {
            var actions = resumePhysicalModifiers()
            fn = input.value != 0
            actions.append(.modifiers(Key.function, flags: modifierFlags))
            return actions
        }
        guard input.page == 0x07 else { return [.unknown(input)] }
        // Usages 0–3 are report states (no event, rollover), not keys.
        guard input.usage > 3 && input.usage <= 0xE7 else { return [] }
        guard let physical = hidKeycodes[input.usage] else { return [.unknown(input)] }
        let down = input.value != 0
        let remapped = layout.remaps[physical]
        let code = remapped ?? physical

        if modifierKeys[code] != nil {
            if !down { return releaseModifier(physical) }
            if remapped == nil, let tap = layout.modifierTaps[code], modifierOwners.isEmpty && !fn {
                return start(.key(tap.keycode, mods: tap.mods), physical: physical)
            }
            modifierOwners[physical] = code
            return resumePhysicalModifiers()
        }
        guard down else { return release(physical) }
        let press: Press
        if fn {
            press = .key(fnLayer[code] ?? code, mods: nil)
        } else if let top = topRow[code] {
            switch top {
            case .media(let media): press = .media(media)
            case .key(let key): press = .key(key, mods: nil)
            }
        } else if remapped == nil, let output = layout.bindings[code]?.resolve(heldMods) {
            press = .key(output.keycode, mods: output.mods)
        } else {
            press = .key(code, mods: nil)
        }
        return start(press, physical: physical)
    }

    /// Releases every held key, modifier and Fn, for when key presses stop arriving mid-press.
    public mutating func releaseAll() -> [Action] {
        modifierOwners.removeAll()
        var actions = pressed.keys.sorted().flatMap { release($0) }
        actions += transition(to: [])
        if fn {
            fn = false
            actions.append(.modifiers(Key.function, flags: modifierFlags))
        }
        return actions
    }

    private mutating func releaseModifier(_ physical: UInt16) -> [Action] {
        if pressed[physical] != nil { return release(physical) }
        guard modifierOwners.removeValue(forKey: physical) != nil else { return [] }
        return resumePhysicalModifiers()
    }

    private mutating func start(_ press: Press, physical: UInt16) -> [Action] {
        pressed[physical] = press
        repeatingKey = physical
        let heldModifiers = self.heldModifiers
        var target = heldModifiers
        if case .key(_, let mods?) = press {
            target = heldModifiers.filter { mods.contains(modifierKeys[$0]!.mod) }
            let missing = mods.subtracting(heldMods)
            for code in [Key.shift, Key.control, Key.option, Key.command] where missing.contains(modifierKeys[code]!.mod) {
                target.insert(code)
            }
        }
        var actions = transition(to: target)
        actions.append(action(press, down: true))
        return actions
    }

    private mutating func release(_ physical: UInt16) -> [Action] {
        guard let press = pressed.removeValue(forKey: physical) else { return [] }
        var actions = [action(press, down: false)]
        if repeatingKey == physical {
            repeatingKey = nil
            actions += transition(to: heldModifiers)
        }
        return actions
    }

    private func action(_ press: Press, down: Bool) -> Action {
        switch press {
        case .media(let media): return .media(media, down: down)
        case .key(let code, _):
            return .key(code, down: down, flags: modifierFlags.union(inherentFlags(code)))
        }
    }

    private mutating func resumePhysicalModifiers() -> [Action] {
        // A modifier change must not turn a repeating binding like Ctrl-B into a stream of b's.
        if let key = repeatingKey, case .key(_, .some) = pressed[key] {
            repeatingKey = nil
        }
        return transition(to: heldModifiers)
    }

    private mutating func transition(to target: Set<UInt16>) -> [Action] {
        guard postedModifiers != target else { return [] }
        var actions: [Action] = []
        for code in postedModifiers.subtracting(target).sorted() {
            postedModifiers.remove(code)
            actions.append(.modifiers(code, flags: modifierFlags))
        }
        for code in target.subtracting(postedModifiers).sorted() {
            postedModifiers.insert(code)
            actions.append(.modifiers(code, flags: modifierFlags))
        }
        return actions
    }

    private var heldMods: Mods {
        Mods(modifierOwners.values.compactMap { modifierKeys[$0]?.mod })
    }

    /// The modifier flags a real keyboard would report now, including which side each modifier is on.
    private var modifierFlags: CGEventFlags {
        var flags: CGEventFlags = []
        for code in postedModifiers {
            let (mod, deviceBit) = modifierKeys[code]!
            for (m, flag) in Mods.flags where m == mod { flags.insert(flag) }
            flags.insert(CGEventFlags(rawValue: deviceBit))
        }
        if fn { flags.insert(.maskSecondaryFn) }
        return flags
    }
}
