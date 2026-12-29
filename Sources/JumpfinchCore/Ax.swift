import AppKit
import ApplicationServices

/// Typed access to the macOS Accessibility API. All calls run on the main thread;
/// `setGlobalTimeout` caps how long an unresponsive app can block it.
package enum Ax {
    package static func setGlobalTimeout() {
        AXUIElementSetMessagingTimeout(AXUIElementCreateSystemWide(), 1.0)
    }

    package static func isTrusted(prompt: Bool) -> Bool {
        AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": prompt] as CFDictionary)
    }

    static func app(_ pid: pid_t) -> AXUIElement { AXUIElementCreateApplication(pid) }

    static func focusedWindow() -> AXUIElement? {
        guard let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier else { return nil }
        return app(pid).element(kAXFocusedWindowAttribute)
    }
}

extension AXUIElement {
    var pid: pid_t {
        var pid: pid_t = 0
        AXUIElementGetPid(self, &pid)
        return pid
    }

    func element(_ attribute: String) -> AXUIElement? {
        guard let value = copy(attribute), CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (value as! AXUIElement)
    }

    var windows: [AXUIElement] {
        (copy(kAXWindowsAttribute) as? [AXUIElement]) ?? []
    }

    /// False once the window is closed or its app has quit.
    var isAlive: Bool {
        // A quit app gives the same error as a busy one, whose window is still there.
        guard NSRunningApplication(processIdentifier: pid) != nil else { return false }
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(self, kAXRoleAttribute as CFString, &value) != .invalidUIElement
    }

    /// A normal document window, not a dialog, sheet, popover or panel.
    var isStandardWindow: Bool {
        var values: CFArray?
        let names = [kAXRoleAttribute, kAXSubroleAttribute] as CFArray
        guard AXUIElementCopyMultipleAttributeValues(self, names, [], &values) == .success,
              let fields = values as? [String] else { return false }
        return fields == [kAXWindowRole, kAXStandardWindowSubrole]
    }

    var isMinimized: Bool {
        get { copy(kAXMinimizedAttribute) as? Bool == true }
        set { AXUIElementSetAttributeValue(self, kAXMinimizedAttribute as CFString, newValue as CFBoolean) }
    }

    /// macOS native full screen (the green button), which has its own Space.
    var isNativeFullScreen: Bool { copy("AXFullScreen") as? Bool == true }

    /// In Accessibility coordinates: origin at the top-left of the primary screen, y grows down.
    var frame: CGRect? {
        guard let position = axValue(kAXPositionAttribute, .cgPoint, CGPoint.zero),
              let size = axValue(kAXSizeAttribute, .cgSize, CGSize.zero) else { return nil }
        return CGRect(origin: position, size: size)
    }

    func setFrame(_ frame: CGRect) -> Bool {
        // Browsers animate frame changes while AXEnhancedUserInterface is on, which makes them lag behind.
        let app = Ax.app(pid)
        let enhancedUi = "AXEnhancedUserInterface" as CFString
        let wasEnhanced = app.copy(enhancedUi as String) as? Bool == true
        if wasEnhanced { AXUIElementSetAttributeValue(app, enhancedUi, kCFBooleanFalse) }
        defer { if wasEnhanced { AXUIElementSetAttributeValue(app, enhancedUi, kCFBooleanTrue) } }

        // Size, position, size: macOS clamps a size that doesn't fit at the old position,
        // and clamps a position that doesn't fit with the old size.
        _ = setAxValue(kAXSizeAttribute, .cgSize, frame.size)
        let moved = setAxValue(kAXPositionAttribute, .cgPoint, frame.origin)
        return setAxValue(kAXSizeAttribute, .cgSize, frame.size) && moved
    }

    func raiseAndFocus() -> Bool {
        if isMinimized { isMinimized = false }
        // NSRunningApplication.activate only asks: since macOS 14 the active app can refuse a background
        // app's request. Setting AXFrontmost as a trusted Accessibility client is not refused.
        let front = AXUIElementSetAttributeValue(Ax.app(pid), kAXFrontmostAttribute as CFString, kCFBooleanTrue)
        let main = AXUIElementSetAttributeValue(self, kAXMainAttribute as CFString, kCFBooleanTrue)
        let raise = AXUIElementPerformAction(self, kAXRaiseAction as CFString)
        return (front == .success && (main == .success || raise == .success)) || Ax.focusedWindow() == self
    }

    private func copy(_ attribute: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(self, attribute as CFString, &value) == .success else { return nil }
        return value
    }

    private func axValue<T: BitwiseCopyable>(_ attribute: String, _ type: AXValueType, _ initial: T) -> T? {
        guard let value = copy(attribute), CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        var result = initial
        return AXValueGetValue(value as! AXValue, type, &result) ? result : nil
    }

    private func setAxValue<T: BitwiseCopyable>(_ attribute: String, _ type: AXValueType, _ value: T) -> Bool {
        var value = value
        guard let axValue = AXValueCreate(type, &value) else { return false }
        return AXUIElementSetAttributeValue(self, attribute as CFString, axValue) == .success
    }
}
