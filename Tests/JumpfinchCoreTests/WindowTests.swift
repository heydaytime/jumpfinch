@testable import JumpfinchCore
import Carbon.HIToolbox
import Testing

struct WindowTests {
    private let first = Destination(name: "Research", bundleID: "org.example.browser")
    private let second = Destination(name: "Reading", bundleID: "org.example.browser")
    private let notes = Destination(name: "Notes", bundleID: "org.example.notes")

    @Test func sameAppWindowsRetainTheirOwnersAcrossFocusChangesAndEdits() {
        var slots = WindowAssignments<Int>()
        let initialScan = slots.configure([first, second, notes])
        #expect(initialScan)
        slots.adopt([1, 1, 2], for: first.bundleID)
        #expect(slots.windows == [first.id: 1, second.id: 2])
        var edited = first
        edited.shortcut = Chord(keycode: Key.a, mods: .option)
        let needsRescan = slots.configure([second, edited, notes])
        #expect(!needsRescan)
        slots.adopt([2, 1], for: first.bundleID)
        #expect(slots.windows == [first.id: 1, second.id: 2])
    }

    @Test func focusDistinguishesAssignedOtherAndUnrelatedWindows() {
        var slots = WindowAssignments<Int>()
        slots.configure([first, notes])
        slots.adopt([1], for: first.bundleID)
        #expect(slots.focus(of: 1, in: first.bundleID) == .assigned(first.id))
        #expect(slots.focus(of: 2, in: first.bundleID) == .otherWindow(first.id))
        #expect(slots.focus(of: 2, in: "org.example.unknown") == .elsewhere)
        slots.pin(1, to: notes.id)
        #expect(slots.focus(of: 1, in: first.bundleID) == .assigned(notes.id))
    }

    @Test func resizeRequiresExplicitFillAndSeparateConsentForNewWindows() {
        var destination = first
        func fill(requested: Bool = false, new: Bool = true, automatic: Bool = true, count: Int = 1) -> Bool {
            WindowAssignments<Int>.shouldFill(destination, requested: requested, newWindow: new,
                                              autoFill: automatic, windowCount: count)
        }
        #expect(!fill())
        #expect(!fill(requested: true))
        destination.fill = true
        #expect(fill(requested: true, new: false, automatic: false))
        #expect(!fill(new: false))
        #expect(!fill(automatic: false))
        #expect(!fill(count: 2))
        #expect(fill())
    }

    @Test func pinningAnotherAppsWindowPreservesExclusiveOwnershipUntilClose() {
        var slots = WindowAssignments<Int>()
        slots.configure([first, notes])
        slots.adopt([1], for: first.bundleID)
        slots.pin(1, to: notes.id)
        slots.adopt([1, 2], for: first.bundleID)
        slots.adopt([3], for: notes.bundleID)
        #expect(slots.windows == [first.id: 2, notes.id: 1])
        slots.remove { $0 == 1 }
        slots.adopt([3], for: notes.bundleID)
        #expect(slots.windows == [first.id: 2, notes.id: 3])
    }

    @Test func aColdLaunchGoesToTheRequestedShortcut() {
        var slots = WindowAssignments<Int>()
        slots.configure([first, second, notes])
        slots.adopt([1], for: first.bundleID, preferred: second.id)
        #expect(slots.windows == [second.id: 1])
        slots.adopt([1, 2], for: first.bundleID, preferred: notes.id)
        #expect(slots.windows == [first.id: 2, second.id: 1])
    }

    @Test func historyTracksDistinctDestinationsAndForgetsDisabledOnes() {
        var slots = WindowAssignments<Int>()
        slots.configure([first, second, notes])
        slots.visit(first.id)
        slots.visit(second.id)
        slots.visit(second.id)
        #expect(slots.previous == first.id)
        slots.visit(first.id)
        #expect(slots.previous == second.id)
        var disabled = second
        disabled.enabled = false
        slots.configure([first, disabled])
        slots.adopt([1, 2], for: first.bundleID)
        #expect(slots.previous == nil)
        #expect(slots.windows == [first.id: 1])
    }

    @Test func changingTheApplicationClearsTheOldPinAndHistory() {
        var slots = WindowAssignments<Int>()
        slots.configure([first])
        slots.pin(1, to: first.id)
        slots.visit(first.id)
        var edited = first
        edited.bundleID = notes.bundleID
        slots.configure([edited])
        #expect(slots.windows.isEmpty)
        #expect(slots.current == nil)
    }

    @Test func carbonFlagsMapEachChosenModifier() {
        #expect(Mods.command.carbonFlags == UInt32(cmdKey))
        #expect(Mods.option.carbonFlags == UInt32(optionKey))
        #expect(Mods.control.carbonFlags == UInt32(controlKey))
        #expect(Mods.shift.carbonFlags == UInt32(shiftKey))
        let all: Mods = [.command, .option, .control, .shift]
        #expect(all.carbonFlags == UInt32(cmdKey | optionKey | controlKey | shiftKey))
    }

    @MainActor @Test func emptySettingsAndPausedActionsStayIdle() {
        let engine = WindowEngine()
        var focused = false
        var error = false
        engine.onFocus = { if $0 != .elsewhere { focused = true } }
        engine.onError = { _ in error = true }
        #expect(engine.apply(Settings()).isEmpty)
        engine.setRecording(true)
        engine.setRecording(false)
        engine.stop()
        engine.perform(.jump(first.id))
        engine.perform(.pin(first.id))
        #expect(!focused)
        #expect(!error)
    }
}
