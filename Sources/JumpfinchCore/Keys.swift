import CoreGraphics

/// macOS virtual keycodes (US ANSI positions), from HIToolbox `kVK_*`.
public enum Key {
    public static let a: UInt16 = 0, b: UInt16 = 11, g: UInt16 = 5
    public static let one: UInt16 = 18, two: UInt16 = 19, three: UInt16 = 20, four: UInt16 = 21
    public static let five: UInt16 = 23, six: UInt16 = 22, seven: UInt16 = 26, eight: UInt16 = 28
    public static let nine: UInt16 = 25, zero: UInt16 = 29
    public static let leftBracket: UInt16 = 33, rightBracket: UInt16 = 30, semicolon: UInt16 = 41
    public static let returnKey: UInt16 = 36, tab: UInt16 = 48, backspace: UInt16 = 51, escape: UInt16 = 53, capsLock: UInt16 = 57
    public static let command: UInt16 = 55, rightCommand: UInt16 = 54, shift: UInt16 = 56, rightShift: UInt16 = 60
    public static let option: UInt16 = 58, rightOption: UInt16 = 61, control: UInt16 = 59, rightControl: UInt16 = 62
    public static let function: UInt16 = 63
    public static let f1: UInt16 = 122, f2: UInt16 = 120, f3: UInt16 = 99, f4: UInt16 = 118, f5: UInt16 = 96, f6: UInt16 = 97
    public static let f7: UInt16 = 98, f8: UInt16 = 100, f9: UInt16 = 101, f10: UInt16 = 109, f11: UInt16 = 103, f12: UInt16 = 111
    public static let left: UInt16 = 123, right: UInt16 = 124, down: UInt16 = 125, up: UInt16 = 126
    public static let home: UInt16 = 115, end: UInt16 = 119, pageUp: UInt16 = 116, pageDown: UInt16 = 121
    public static let forwardDelete: UInt16 = 117, enter: UInt16 = 76
    // Keycodes Apple keyboards send for their system keys.
    public static let missionControl: UInt16 = 160, dictation: UInt16 = 176, spotlight: UInt16 = 177, doNotDisturb: UInt16 = 178
}

/// Modifiers as the layout sees them. Fn is handled separately: it switches the Mac's fn layer.
public struct Mods: OptionSet, Hashable, Sendable, Codable {
    public let rawValue: UInt8
    public init(rawValue: UInt8) { self.rawValue = rawValue }

    public static let shift = Mods(rawValue: 1 << 0)
    public static let control = Mods(rawValue: 1 << 1)
    public static let option = Mods(rawValue: 1 << 2)
    public static let command = Mods(rawValue: 1 << 3)

    static let flags: [(Mods, CGEventFlags)] = [
        (.shift, .maskShift), (.control, .maskControl), (.option, .maskAlternate), (.command, .maskCommand),
    ]
}

/// Modifier keys: what they are and the per-side device bit (IOKit NX_DEVICE*KEYMASK) real events carry.
let modifierKeys: [UInt16: (mod: Mods, deviceBit: UInt64)] = [
    Key.control: (.control, 0x01), Key.shift: (.shift, 0x02), Key.rightShift: (.shift, 0x04),
    Key.command: (.command, 0x08), Key.rightCommand: (.command, 0x10), Key.option: (.option, 0x20),
    Key.rightOption: (.option, 0x40), Key.rightControl: (.control, 0x2000),
]

/// HID keyboard page (0x07) usages → macOS virtual keycodes, as Apple's keyboard driver maps them (ANSI).
let hidKeycodes: [UInt32: UInt16] = [
    0x04: 0, 0x05: 11, 0x06: 8, 0x07: 2, 0x08: 14, 0x09: 3, 0x0A: 5, 0x0B: 4, 0x0C: 34, 0x0D: 38,
    0x0E: 40, 0x0F: 37, 0x10: 46, 0x11: 45, 0x12: 31, 0x13: 35, 0x14: 12, 0x15: 15, 0x16: 1, 0x17: 17,
    0x18: 32, 0x19: 9, 0x1A: 13, 0x1B: 7, 0x1C: 16, 0x1D: 6,
    0x1E: 18, 0x1F: 19, 0x20: 20, 0x21: 21, 0x22: 23, 0x23: 22, 0x24: 26, 0x25: 28, 0x26: 25, 0x27: 29,
    0x28: 36, 0x29: 53, 0x2A: 51, 0x2B: 48, 0x2C: 49, 0x2D: 27, 0x2E: 24, 0x2F: 33, 0x30: 30, 0x31: 42,
    0x32: 42, 0x33: 41, 0x34: 39, 0x35: 50, 0x36: 43, 0x37: 47, 0x38: 44, 0x39: 57,
    0x3A: 122, 0x3B: 120, 0x3C: 99, 0x3D: 118, 0x3E: 96, 0x3F: 97, 0x40: 98, 0x41: 100, 0x42: 101,
    0x43: 109, 0x44: 103, 0x45: 111,
    0x49: 114, 0x4A: 115, 0x4B: 116, 0x4C: 117, 0x4D: 119, 0x4E: 121, 0x4F: 124, 0x50: 123, 0x51: 125, 0x52: 126,
    0x64: 10, 0x65: 110,
    0xE0: Key.control, 0xE1: Key.shift, 0xE2: Key.option, 0xE3: Key.command,
    0xE4: Key.rightControl, 0xE5: Key.rightShift, 0xE6: Key.rightOption, 0xE7: Key.rightCommand,
]

/// The Fn (Globe) key: Apple vendor top-case page, keyboard_fn usage.
let fnUsage = (page: UInt32(0xFF), usage: UInt32(0x03))

/// System-defined media key types (NX_KEYTYPE_*).
public enum MediaKey: Int32, Sendable {
    case volumeUp = 0, volumeDown = 1, brightnessUp = 2, brightnessDown = 3, mute = 7
    case play = 16, next = 17, previous = 18

    var repeats: Bool { [.volumeUp, .volumeDown, .brightnessUp, .brightnessDown].contains(self) }
}

/// What the top row does without Fn, as printed on a MacBook keyboard. With Fn they are F1–F12.
enum TopRowKey: Equatable { case media(MediaKey), key(UInt16) }
let topRow: [UInt16: TopRowKey] = [
    Key.f1: .media(.brightnessDown), Key.f2: .media(.brightnessUp), Key.f3: .key(Key.missionControl),
    Key.f4: .key(Key.spotlight), Key.f5: .key(Key.dictation), Key.f6: .key(Key.doNotDisturb),
    Key.f7: .media(.previous), Key.f8: .media(.play), Key.f9: .media(.next),
    Key.f10: .media(.mute), Key.f11: .media(.volumeDown), Key.f12: .media(.volumeUp),
]

/// Keys that Fn turns into others.
let fnLayer: [UInt16: UInt16] = [
    Key.left: Key.home, Key.right: Key.end, Key.up: Key.pageUp, Key.down: Key.pageDown,
    Key.backspace: Key.forwardDelete, Key.returnKey: Key.enter,
]

/// Flags macOS always sets on certain keys' events, whatever is held.
func inherentFlags(_ keycode: UInt16) -> CGEventFlags {
    switch keycode {
    case Key.left, Key.right, Key.down, Key.up: [.maskSecondaryFn, .maskNumericPad]
    case Key.enter: .maskNumericPad
    case Key.home, Key.end, Key.pageUp, Key.pageDown, Key.forwardDelete, 114,
         Key.f1, Key.f2, Key.f3, Key.f4, Key.f5, Key.f6, Key.f7, Key.f8, Key.f9, Key.f10, Key.f11, Key.f12:
        .maskSecondaryFn
    default: []
    }
}

/// Physical key positions on a US Mac keyboard. These never depend on typed text.
public enum KeyNames {
    public static let modifiers = Set(modifierKeys.keys)
    private static let labels: [UInt16: String] = {
        var names: [UInt16: String] = [
            10: "§", 24: "=", 27: "-", 30: "]", 33: "[", 36: "Return", 39: "'", 41: ";",
            42: "\\", 43: ",", 44: "/", 47: ".", 48: "Tab", 49: "Space", 50: "`", 51: "Delete",
            53: "Esc", 54: "Right ⌘", 55: "Left ⌘", 56: "Left ⇧", 57: "Caps Lock", 58: "Left ⌥",
            59: "Left ⌃", 60: "Right ⇧", 61: "Right ⌥", 62: "Right ⌃", 123: "←", 124: "→", 125: "↓", 126: "↑"
        ]
        for (index, ch) in "ABCDEFGHIJKLMNOPQRSTUVWXYZ1234567890".enumerated() {
            names[hidKeycodes[UInt32(4 + index)]!] = String(ch)
        }
        for index in 0..<12 { names[hidKeycodes[UInt32(0x3A + index)]!] = "F\(index + 1)" }
        return names
    }()
    public static let codes = labels.keys.sorted { label($0) < label($1) }
    public static func label(_ code: UInt16) -> String { labels[code] ?? "Key \(code)" }
}
