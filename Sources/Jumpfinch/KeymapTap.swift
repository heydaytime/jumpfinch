import Foundation
import CoreGraphics
import JumpfinchCore

/// Only the event thread touches the filter. The main actor waits for startup and shutdown.
final class KeymapTap: @unchecked Sendable {
    private var gate: KeyboardGate
    private var filter: KeymapFilter
    private var port: CFMachPort?
    private var loop: CFRunLoop!
    private let disabled: @MainActor @Sendable (KeymapTap) -> Void
    private let ready = DispatchSemaphore(value: 0)
    private let finished = DispatchSemaphore(value: 0)

    @MainActor init?(layout: Layout, gate: KeyboardGate, disabled: @escaping @MainActor @Sendable (KeymapTap) -> Void) {
        self.gate = gate
        self.disabled = disabled
        filter = KeymapFilter(layout: layout)
        Thread.detachNewThread { [self] in run() }
        ready.wait()
        if port == nil { return nil }
    }

    private func run() {
        Thread.current.name = "Jumpfinch keymaps"
        let mask: CGEventMask = [CGEventType.keyDown, .keyUp, .flagsChanged].reduce(0) { $0 | (1 << $1.rawValue) }
        port = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap,
                                 options: .defaultTap, eventsOfInterest: mask, callback: { proxy, type, event, context in
            let owner = Unmanaged<KeymapTap>.fromOpaque(context!).takeUnretainedValue()
            return owner.receive(proxy, type, event)
        }, userInfo: Unmanaged.passUnretained(self).toOpaque())
        guard let port else { ready.signal(); return }
        loop = CFRunLoopGetCurrent()
        let source = CFMachPortCreateRunLoopSource(nil, port, 0)
        CFRunLoopAddSource(loop, source, .defaultMode)
        ready.signal()
        CFRunLoopRun()
        CFMachPortInvalidate(port)
        finished.signal()
    }

    @MainActor func stop() {
        CFRunLoopPerformBlock(loop, CFRunLoopMode.defaultMode.rawValue) { @Sendable [self] in
            if let port { CGEvent.tapEnable(tap: port, enable: false) }
            releaseKeys()
            CFRunLoopStop(loop)
        }
        CFRunLoopWakeUp(loop)
        finished.wait()
    }

    private func releaseKeys() {
        for change in filter.releaseAll() {
            let event = CGEvent(keyboardEventSource: nil, virtualKey: change.code, keyDown: false)
            event?.type = change.type
            event?.flags = change.flags
            event?.post(tap: .cgAnnotatedSessionEventTap)
        }
    }

    private func receive(_ proxy: CGEventTapProxy, _ type: CGEventType, _ event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            releaseKeys()
            if type == .tapDisabledByUserInput {
                Task { @MainActor in disabled(self) }
            } else if let port {
                CGEvent.tapEnable(tap: port, enable: true)
            }
            return Unmanaged.passUnretained(event)
        }
        // Check before touching held keys, repeats, modifiers or Caps Lock state.
        guard gate.accepts(event) else { return Unmanaged.passUnretained(event) }
        let code = UInt16(truncatingIfNeeded: event.getIntegerValueField(.keyboardEventKeycode))
        let changes = filter.process(type, code: code, flags: event.flags,
                                     repeating: event.getIntegerValueField(.keyboardEventAutorepeat) != 0)
        guard let last = changes.last else { return nil }
        for first in changes.dropLast() {
            if let copy = event.copy() {
                apply(first, to: copy)
                copy.tapPostEvent(proxy)
            }
        }
        if last.type != type || code != last.code || last.flags != event.flags { apply(last, to: event) }
        return Unmanaged.passUnretained(event)
    }

    private func apply(_ change: KeymapFilter.Change, to event: CGEvent) {
        event.type = change.type
        event.setIntegerValueField(.keyboardEventKeycode, value: Int64(change.code))
        event.flags = change.flags
    }
}
