import CoreGraphics
import IOKit.hid
import Foundation

enum KeyboardScope: String {
    case builtIn
    case all
}

/// Quartz reports a keyboard type, which multiple devices can share. Only the
/// originating HID service can positively identify the Mac's built-in keyboard.
struct KeyboardSource {
    // These two macOS functions are not public SDK API. Missing symbols must
    // never turn a built-in-only preference into permission for every keyboard.
    private typealias CopyEvent = @convention(c) (CGEvent) -> Unmanaged<CFTypeRef>?
    private typealias GetSender = @convention(c) (CFTypeRef) -> UInt64

    private let copyEvent: CopyEvent
    private let getSender: GetSender

    init?() {
        let process = UnsafeMutableRawPointer(bitPattern: -2) // RTLD_DEFAULT
        guard let copy = dlsym(process, "CGEventCopyIOHIDEvent"),
              let sender = dlsym(process, "IOHIDEventGetSenderID") else { return nil }
        copyEvent = unsafeBitCast(copy, to: CopyEvent.self)
        getSender = unsafeBitCast(sender, to: GetSender.self)
    }

    func sender(of event: CGEvent) -> UInt64? {
        guard let hid = copyEvent(event)?.takeRetainedValue() else { return nil }
        let id = getSender(hid)
        return id == 0 ? nil : id
    }

    static func isBuiltInKeyboard(_ id: UInt64) -> Bool {
        guard let match = IORegistryEntryIDMatching(id) else { return false }
        let device = IOServiceGetMatchingService(kIOMainPortDefault, match)
        guard device != IO_OBJECT_NULL else { return false }
        defer { IOObjectRelease(device) }
        func property(_ key: String) -> Any? {
            IORegistryEntryCreateCFProperty(device, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
        }
        return property(kIOHIDBuiltInKey) as? Bool == true
            && property(kIOHIDPrimaryUsagePageKey) as? Int == kHIDPage_GenericDesktop
            && property(kIOHIDPrimaryUsageKey) as? Int == kHIDUsage_GD_Keyboard
    }
}

/// The tap consults this before changing any held-key state. An unidentified
/// event can pass through the filter only after explicit all-keyboard consent.
struct KeyboardGate {
    private let sender: ((CGEvent) -> UInt64?)?
    private let isBuiltIn: (UInt64) -> Bool
    private var lastDevice: (id: UInt64, allowed: Bool)?

    init?(scope: KeyboardScope) {
        switch scope {
        case .all:
            sender = nil
        case .builtIn:
            guard let source = KeyboardSource() else { return nil }
            sender = source.sender
        }
        isBuiltIn = KeyboardSource.isBuiltInKeyboard
    }

    init(sender: @escaping (CGEvent) -> UInt64?, isBuiltIn: @escaping (UInt64) -> Bool) {
        self.sender = sender
        self.isBuiltIn = isBuiltIn
    }

    mutating func accepts(_ event: CGEvent) -> Bool {
        guard let sender else { return true }
        guard let id = sender(event), id != 0 else { return false }
        // Registry IDs identify a single attachment. A reconnect gets a new ID.
        if let lastDevice, lastDevice.id == id { return lastDevice.allowed }
        let allowed = isBuiltIn(id)
        lastDevice = (id, allowed)
        return allowed
    }
}
