import CoreGraphics
import Testing
import JumpfinchCore
@testable import Jumpfinch

private func filter(_ replacements: [UInt16: UInt16] = [:],
                    bindings: [UInt16: JumpfinchCore.Binding] = [:], taps: [UInt16: Output] = [:]) -> KeymapFilter {
    KeymapFilter(layout: Layout(remaps: replacements, bindings: bindings, modifierTaps: taps))
}

@Test func swapsAreSinglePassAndPreserveShortcutModifiers() {
    var keys = filter([Key.a: Key.b, Key.b: Key.a])
    for (source, target) in [(Key.a, Key.b), (Key.b, Key.a)] {
        for type in [CGEventType.keyDown, .keyUp] {
            #expect(keys.process(type, code: source, flags: .maskCommand) ==
                    [.init(type: type, code: target, flags: .maskCommand)])
        }
    }
    #expect(keys.releaseAll().isEmpty)
}

@Test func bindingKeepsItsOutputThroughRepeatAndRelease() {
    var keys = filter(bindings: [Key.a: .init(plain: Output(Key.b), shifted: Output(Key.g, .control))])
    let down = keys.process(.keyDown, code: Key.a, flags: .maskShift)
    #expect(down.first?.code == Key.g)
    #expect(down.first?.flags.contains(.maskControl) == true)
    #expect(down.first?.flags.contains(.maskShift) == false)
    #expect(keys.process(.keyDown, code: Key.a, flags: [], repeating: true) == down)
    #expect(keys.process(.keyUp, code: Key.a, flags: []).first?.code == Key.g)
    #expect(keys.process(.keyDown, code: Key.a, flags: .maskCommand).first?.code == Key.a)
    #expect(keys.process(.keyUp, code: Key.a, flags: []).first?.code == Key.a)
}

@Test func mappedModifiersRespectBothSidesAndRelease() {
    var keys = filter([Key.rightOption: Key.command])
    let changed = keys.process(.flagsChanged, code: Key.rightOption, flags: [.maskAlternate, .init(rawValue: 64)])
    #expect(changed.first?.code == Key.command)
    #expect(changed.first?.flags.contains(.maskAlternate) == false)
    let both = keys.process(.keyDown, code: Key.a, flags: [.maskAlternate, .init(rawValue: 96)])
    #expect(both.first?.flags.contains([.maskAlternate, .maskCommand]) == true)
    #expect(keys.process(.flagsChanged, code: Key.rightOption, flags: []).first?.flags == [])
    #expect(keys.process(.keyUp, code: Key.a, flags: []).first?.flags == [])
}

@Test func physicalKeyCanActAsModifierWithoutRepeating() {
    var keys = filter([Key.a: Key.shift])
    #expect(keys.process(.keyDown, code: Key.a, flags: []).first?.type == .flagsChanged)
    #expect(keys.process(.keyDown, code: Key.a, flags: [], repeating: true).isEmpty)
    #expect(keys.process(.keyDown, code: Key.b, flags: []).first?.flags.contains(.maskShift) == true)
    #expect(keys.releaseAll() == [.init(type: .flagsChanged, code: Key.shift, flags: [])])
    #expect(keys.releaseAll().isEmpty)
}

@Test func modifierAloneProducesAPairedKeystroke() {
    var keys = filter(taps: [Key.option: Output(Key.returnKey)])
    #expect(keys.process(.flagsChanged, code: Key.option, flags: .maskAlternate) ==
            [.init(type: .keyDown, code: Key.returnKey, flags: [])])
    #expect(keys.process(.flagsChanged, code: Key.option, flags: []) ==
            [.init(type: .keyUp, code: Key.returnKey, flags: [])])
    #expect(keys.process(.flagsChanged, code: Key.option, flags: [.maskAlternate, .maskShift]).first?.code == Key.option)
}

@Test func capsLockToEscapeHandlesBothEdgesWithoutUppercasing() {
    var keys = filter([Key.capsLock: Key.escape])
    for flags in [CGEventFlags.maskAlphaShift, []] {
        #expect(keys.process(.flagsChanged, code: Key.capsLock, flags: flags) ==
                [.init(type: .keyDown, code: Key.escape, flags: []), .init(type: .keyUp, code: Key.escape, flags: [])])
        #expect(keys.process(.keyDown, code: Key.a, flags: flags).first?.flags == [])
    }
}

@Test func unmappedEventsRemainIntact() {
    var keys = filter([Key.a: Key.left])
    let flags: CGEventFlags = [.maskShift, .maskNumericPad, .maskSecondaryFn]
    #expect(keys.process(.keyDown, code: Key.right, flags: flags) == [.init(type: .keyDown, code: Key.right, flags: flags)])
    #expect(keys.process(.keyDown, code: Key.a, flags: .maskShift).first?.flags == flags)
    #expect(keys.releaseAll().first?.code == Key.left)
}
