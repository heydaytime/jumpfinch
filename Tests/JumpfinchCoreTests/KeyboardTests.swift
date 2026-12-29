import CoreGraphics
import Foundation
@testable import JumpfinchCore
import Testing

private let fixture = Layout(
    remaps: [Key.capsLock: Key.backspace, Key.rightCommand: Key.returnKey],
    bindings: [
        Key.one: Binding(plain: Output(Key.one, .shift), shifted: Output(Key.one)),
        Key.two: Binding(plain: Output(Key.rightBracket), shifted: nil),
        Key.three: Binding(plain: Output(Key.rightBracket, .shift), shifted: nil),
        Key.backspace: Binding(plain: Output(Key.five, .control), shifted: nil),
    ],
    modifierTaps: [Key.rightShift: Output(Key.seven, .control)]
)

private func key(_ usage: UInt32, _ down: Bool) -> HIDInput { HIDInput(page: 7, usage: usage, value: down ? 1 : 0) }
private let fn = (down: HIDInput(page: 0xFF, usage: 3, value: 1), up: HIDInput(page: 0xFF, usage: 3, value: 0))
private let leftShift: CGEventFlags = [.maskShift, CGEventFlags(rawValue: 0x02)]
private let leftControl: CGEventFlags = [.maskControl, CGEventFlags(rawValue: 0x01)]

@Test func numberRowTypesSymbolsAndShiftTypesDigits() {
    var keyboard = Keyboard(layout: fixture)
    #expect(keyboard.handle(key(0x1E, true)) == [
        .modifiers(Key.shift, flags: leftShift), .key(Key.one, down: true, flags: leftShift),
    ])
    #expect(keyboard.repeating == .key(Key.one, down: true, flags: leftShift))
    #expect(keyboard.handle(key(0x1E, false)) == [
        .key(Key.one, down: false, flags: leftShift), .modifiers(Key.shift, flags: []),
    ])
    #expect(keyboard.handle(key(0xE1, true)) == [.modifiers(Key.shift, flags: leftShift)])
    #expect(keyboard.handle(key(0x1E, true)) == [
        .modifiers(Key.shift, flags: []), .key(Key.one, down: true, flags: []),
    ])
    #expect(keyboard.repeating == .key(Key.one, down: true, flags: []))
    #expect(keyboard.handle(key(0x1E, false)) == [
        .key(Key.one, down: false, flags: []), .modifiers(Key.shift, flags: leftShift),
    ])
    #expect(keyboard.handle(key(0xE1, false)) == [.modifiers(Key.shift, flags: [])])
}

@Test func releaseUsesOriginalKeycodeAndCurrentModifiers() {
    var keyboard = Keyboard(layout: fixture)
    #expect(keyboard.handle(key(0x1F, true)) == [.key(Key.rightBracket, down: true, flags: [])])
    _ = keyboard.handle(key(0xE1, true))
    #expect(keyboard.handle(key(0x1F, false)) == [.key(Key.rightBracket, down: false, flags: leftShift)])
}

@Test func overlappingKeysUseOnlyTheNewestBinding() {
    var keyboard = Keyboard(layout: fixture)
    _ = keyboard.handle(key(0x1E, true)) // !
    #expect(keyboard.handle(key(0x20, true)) == [.key(Key.rightBracket, down: true, flags: leftShift)]) // }
    #expect(keyboard.handle(key(0x1E, false)) == [.key(Key.one, down: false, flags: leftShift)])
    #expect(keyboard.handle(key(0x04, true)) == [
        .modifiers(Key.shift, flags: []), .key(Key.a, down: true, flags: []),
    ])
    #expect(keyboard.handle(key(0x20, false)) == [.key(Key.rightBracket, down: false, flags: [])])
    #expect(keyboard.repeating == .key(Key.a, down: true, flags: []))
}

@Test func releasingSuppressedShiftDoesNotPressItAgain() {
    var keyboard = Keyboard(layout: fixture)
    _ = keyboard.handle(key(0xE1, true))
    _ = keyboard.handle(key(0x1E, true))
    #expect(keyboard.handle(key(0xE1, false)) == [])
    #expect(keyboard.handle(key(0x1E, false)) == [.key(Key.one, down: false, flags: [])])
    #expect(keyboard.releaseAll() == [])
}

@Test func optionInterruptsControlBindingBeforeShortcut() {
    var keyboard = Keyboard(layout: fixture)
    _ = keyboard.handle(key(0x2A, true))
    let option: CGEventFlags = [.maskAlternate, CGEventFlags(rawValue: 0x20)]
    #expect(keyboard.handle(key(0xE2, true)) == [
        .modifiers(Key.control, flags: []), .modifiers(Key.option, flags: option),
    ])
    #expect(keyboard.repeating == nil)
    #expect(keyboard.handle(key(0x04, true)) == [.key(Key.a, down: true, flags: option)])
    #expect(keyboard.handle(key(0x2A, false)) == [.key(Key.five, down: false, flags: option)])
}

@Test func disconnectReleasesOnlyVisibleModifiers() {
    var keyboard = Keyboard(layout: fixture)
    _ = keyboard.handle(key(0x2A, true))
    #expect(keyboard.releaseAll() == [
        .key(Key.five, down: false, flags: leftControl), .modifiers(Key.control, flags: []),
    ])
    _ = keyboard.handle(key(0xE1, true))
    _ = keyboard.handle(key(0x1E, true))
    #expect(keyboard.releaseAll() == [.key(Key.one, down: false, flags: [])])
    #expect(keyboard.repeating == nil)
}

@Test func otherModifiersTypeTheKeyItselfWithTheirSide() {
    var keyboard = Keyboard(layout: fixture)
    _ = keyboard.handle(key(0xE6, true))  // right option
    #expect(keyboard.handle(key(0x1E, true)) == [.key(Key.one, down: true, flags: [.maskAlternate, CGEventFlags(rawValue: 0x40)])])
}

@Test func replacementSkipsBindingsOnItsDestination() {
    var keyboard = Keyboard(layout: fixture)
    #expect(keyboard.handle(key(0x39, true)) == [.key(Key.backspace, down: true, flags: [])])
    #expect(keyboard.handle(key(0x2A, true)) == [
        .modifiers(Key.control, flags: leftControl), .key(Key.five, down: true, flags: leftControl),
    ])
    #expect(keyboard.repeating == .key(Key.five, down: true, flags: leftControl))
    #expect(keyboard.handle(key(0x2A, false)) == [
        .key(Key.five, down: false, flags: leftControl), .modifiers(Key.control, flags: []),
    ])
    _ = keyboard.handle(key(0xE2, true))  // option
    #expect(keyboard.handle(key(0x2A, true)) == [.key(Key.backspace, down: true, flags: [.maskAlternate, CGEventFlags(rawValue: 0x20)])])
}

@Test func modifierReplacementAndConditionalModifierOutput() {
    var keyboard = Keyboard(layout: fixture)
    #expect(keyboard.handle(key(0xE7, true)) == [.key(Key.returnKey, down: true, flags: [])])
    #expect(keyboard.handle(key(0xE5, true)) == [
        .modifiers(Key.control, flags: leftControl), .key(Key.seven, down: true, flags: leftControl),
    ])
    #expect(keyboard.handle(key(0xE5, false)) == [
        .key(Key.seven, down: false, flags: leftControl), .modifiers(Key.control, flags: []),
    ])
    _ = keyboard.handle(key(0xE3, true))  // command
    #expect(keyboard.handle(key(0xE5, true)) == [.modifiers(Key.rightShift, flags: [.maskCommand, CGEventFlags(rawValue: 0x08), .maskShift, CGEventFlags(rawValue: 0x04)])])
}

@Test func topRowIsMediaKeysUnlessFnIsHeld() {
    var keyboard = Keyboard(layout: fixture)
    #expect(keyboard.handle(key(0x45, true)) == [.media(.volumeUp, down: true)])
    #expect(keyboard.repeating == .media(.volumeUp, down: true))
    #expect(keyboard.handle(key(0x3C, true)) == [.key(Key.missionControl, down: true, flags: [])])
    #expect(keyboard.repeating == nil)
    _ = keyboard.handle(fn.down)
    #expect(keyboard.handle(key(0x3A, true)) == [.key(Key.f1, down: true, flags: .maskSecondaryFn)])
}

@Test func fnLayerTurnsArrowsAndBackspaceIntoNavigation() {
    var keyboard = Keyboard(layout: fixture)
    #expect(keyboard.handle(fn.down) == [.modifiers(Key.function, flags: .maskSecondaryFn)])
    #expect(keyboard.handle(key(0x50, true)) == [.key(Key.home, down: true, flags: .maskSecondaryFn)])
    #expect(keyboard.handle(key(0x2A, true)) == [.key(Key.forwardDelete, down: true, flags: .maskSecondaryFn)])
    #expect(keyboard.handle(fn.up) == [.modifiers(Key.function, flags: [])])
    #expect(keyboard.handle(key(0x50, false)) == [.key(Key.home, down: false, flags: .maskSecondaryFn)])
}

@Test func lastHeldKeyRepeats() {
    var keyboard = Keyboard(layout: fixture)
    _ = keyboard.handle(key(0x04, true))
    #expect(keyboard.repeating == .key(Key.a, down: true, flags: []))
    _ = keyboard.handle(key(0x05, true))
    _ = keyboard.handle(key(0x05, false))
    #expect(keyboard.repeating == nil)
}

@Test func reportStatesAndUnknownInputs() {
    var keyboard = Keyboard(layout: fixture)
    #expect(keyboard.handle(key(0x01, true)) == [])
    let vendor = HIDInput(page: 0xFF00, usage: 9, value: 1)
    #expect(keyboard.handle(vendor) == [.unknown(vendor)])
}

@Test func wireRoundTrips() {
    let inputs = [HIDInput(page: 7, usage: 0x1E, value: 1), HIDInput(page: 0xFF, usage: 3, value: -1)]
    var buffer = inputs.map(Wire.encode).reduce(Data(), +) + Data([1, 2])
    #expect(Wire.decode(&buffer) == inputs)
    #expect(buffer.count == 2)
}

@Test func releaseAllLetsGoOfKeysModifiersAndFn() {
    var keyboard = Keyboard(layout: fixture)
    _ = keyboard.handle(key(0xE1, true))  // left shift
    _ = keyboard.handle(fn.down)
    _ = keyboard.handle(key(0x04, true))  // a
    #expect(keyboard.releaseAll() == [
        .key(Key.a, down: false, flags: [leftShift, .maskSecondaryFn]),
        .modifiers(Key.shift, flags: .maskSecondaryFn),
        .modifiers(Key.function, flags: []),
    ])
    #expect(keyboard.repeating == nil)
    #expect(keyboard.releaseAll() == [])
}

@Test func overlappingModifierSwapReleasesThePhysicalOwner() {
    var keyboard = Keyboard(layout: Layout(remaps: [Key.a: Key.shift, Key.shift: Key.escape],
                                           bindings: [:], modifierTaps: [:]))
    #expect(keyboard.handle(key(0x04, true)) == [.modifiers(Key.shift, flags: leftShift)])
    #expect(keyboard.handle(key(0xE1, true)) == [.key(Key.escape, down: true, flags: leftShift)])
    #expect(keyboard.handle(key(0x04, false)) == [.modifiers(Key.shift, flags: [])])
    #expect(keyboard.handle(key(0xE1, false)) == [.key(Key.escape, down: false, flags: [])])
    #expect(keyboard.releaseAll().isEmpty)
}

@Test func modifierStaysHeldUntilItsLastPhysicalKeyLifts() {
    var keyboard = Keyboard(layout: Layout(remaps: [Key.a: Key.shift], bindings: [:], modifierTaps: [:]))
    _ = keyboard.handle(key(0x04, true))
    #expect(keyboard.handle(key(0xE1, true)).isEmpty)
    #expect(keyboard.handle(key(0x04, false)).isEmpty)
    #expect(keyboard.handle(key(0x05, true)) == [.key(Key.b, down: true, flags: leftShift)])
    #expect(keyboard.handle(key(0xE1, false)) == [.modifiers(Key.shift, flags: [])])
}

@Test func fragmentedWireReadsPreservePartialRecords() {
    let sequence = (0..<128).map { HIDInput(page: 7, usage: UInt32($0), value: Int32($0 - 50)) }
    let data = sequence.reduce(into: Data()) { $0.append(Wire.encode($1)) }
    var pending = Data()
    var decoded: [HIDInput] = []
    for start in stride(from: 0, to: data.count, by: 17) {
        pending.append(data[start..<min(start + 17, data.count)])
        decoded += Wire.decode(&pending)
        #expect(pending.count < Wire.recordSize)
    }
    #expect(decoded == sequence)
    #expect(pending.isEmpty)
}

@Test func keyboardServiceIsScopedToItsAgent() {
    let path = Wire.socketPath(for: "org.example.shortcuts")
    #expect(path == "/var/run/org.example.shortcuts-keyboardd.sock")
    #expect(path != Wire.socketPath(for: "org.example.other"))
}
