import CoreGraphics
import JumpfinchCore

/// Translates virtual key positions. macOS supplies the layout, Fn layer and repeat timing.
struct KeymapFilter {
    struct Change: Equatable {
        var type: CGEventType
        var code: UInt16
        var flags: CGEventFlags
    }

    private struct Modifier {
        let mod: Mods
        let flag: CGEventFlags
        let side: CGEventFlags
        let both: CGEventFlags
    }

    // Left/right NX_DEVICE* bits accompany the aggregate modifier flags on macOS.
    private static let modifiers: [UInt16: Modifier] = {
        var result = [UInt16: Modifier]()
        func pair(_ mod: Mods, _ flag: CGEventFlags, _ left: UInt16, _ right: UInt16, _ l: UInt64, _ r: UInt64) {
            for (code, bit) in [(left, l), (right, r)] {
                result[code] = Modifier(mod: mod, flag: flag, side: .init(rawValue: bit), both: .init(rawValue: l | r))
            }
        }
        pair(.control, .maskControl, Key.control, Key.rightControl, 1, 0x2000)
        pair(.shift, .maskShift, Key.shift, Key.rightShift, 2, 4)
        pair(.command, .maskCommand, Key.command, Key.rightCommand, 8, 16)
        pair(.option, .maskAlternate, Key.option, Key.rightOption, 32, 64)
        return result
    }()
    private static let left = [Key.control, Key.shift, Key.command, Key.option].map { modifiers[$0]! }

    private struct Press {
        let code: UInt16
        let mods: Mods?
    }
    let layout: Layout
    private var held: [UInt16: Press] = [:]
    private var capsOverride = false

    init(layout: Layout) { self.layout = layout }

    private func flags(_ physical: CGEventFlags) -> CGEventFlags {
        var result = physical
        if layout.remaps[Key.capsLock] != nil || layout.bindings[Key.capsLock] != nil {
            result.remove(.maskAlphaShift)
        }
        if capsOverride { result.formSymmetricDifference(.maskAlphaShift) }
        for source in held.keys {
            if let key = Self.modifiers[source] {
                result.remove(key.side)
                if result.intersection(key.both).isEmpty { result.remove(key.flag) }
            }
        }
        for press in held.values {
            if let key = Self.modifiers[press.code] { result.formUnion([key.flag, key.side]) }
        }
        return result
    }

    private func resolve(_ code: UInt16, _ flags: CGEventFlags) -> Press? {
        if let target = layout.remaps[code] { return Press(code: target, mods: nil) }
        if layout.bindings[code] == nil && layout.modifierTaps[code] == nil { return nil }
        let mods = Mods(Self.left.compactMap { flags.contains($0.flag) ? $0.mod : nil })
        let output = layout.bindings[code]?.resolve(mods) ?? (mods.isEmpty ? layout.modifierTaps[code] : nil)
        return output.map { Press(code: $0.keycode, mods: $0.mods) }
    }

    mutating func process(_ type: CGEventType, code: UInt16, flags raw: CGEventFlags, repeating: Bool = false) -> [Change] {
        // Caps Lock arrives as a latching flags change, without a matching physical up.
        if type == .flagsChanged && code == Key.capsLock {
            guard resolve(code, flags(raw)) != nil else { return [Change(type: type, code: code, flags: flags(raw))] }
            let down = process(.keyDown, code: code, flags: raw)
            return down + process(.keyUp, code: code, flags: raw)
        }

        var preceding = raw
        let down: Bool
        if type == .flagsChanged, let key = Self.modifiers[code] {
            down = raw.contains(key.side) || (raw.contains(key.flag) && raw.intersection(key.both).isEmpty)
            preceding.remove(key.side)
            if preceding.intersection(key.both).isEmpty { preceding.remove(key.flag) }
        } else {
            down = type == .keyDown
        }

        let press: Press?
        if down {
            if !repeating { held[code] = resolve(code, flags(preceding)) }
            press = held[code]
        } else {
            press = held.removeValue(forKey: code)
        }
        guard let press else { return [Change(type: type, code: code, flags: flags(raw))] }
        if press.code == Key.capsLock {
            guard down && !repeating else { return [] }
            capsOverride.toggle()
        }
        var output = flags(raw)
        if let mods = press.mods {
            for key in Self.left {
                output.subtract([key.flag, key.both])
                if mods.contains(key.mod) { output.formUnion([key.flag, key.side]) }
            }
        }
        if Self.modifiers[press.code] != nil || press.code == Key.capsLock {
            return repeating ? [] : [Change(type: .flagsChanged, code: press.code, flags: output)]
        }
        output.subtract([.maskNumericPad, .maskSecondaryFn])
        switch press.code {
        case Key.left, Key.right, Key.up, Key.down: output.formUnion([.maskNumericPad, .maskSecondaryFn])
        case Key.f1, Key.f2, Key.f3, Key.f4, Key.f5, Key.f6, Key.f7, Key.f8, Key.f9, Key.f10, Key.f11, Key.f12:
            output.insert(.maskSecondaryFn)
        default: break
        }
        return [Change(type: down ? .keyDown : .keyUp, code: press.code, flags: output)]
    }

    mutating func releaseAll() -> [Change] {
        held.keys.sorted().flatMap { process(.keyUp, code: $0, flags: []) }
    }
}
