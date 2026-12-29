import CryptoKit
import Foundation
import SystemConfiguration
import IOKit.hid
import Security
import Synchronization

private let helperName = ProcessInfo.processInfo.processName.split(separator: ".").last!
private func log(_ message: String) { print("\(helperName): \(message)") }
private func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("\(helperName): \(message)\n".utf8))
    exit(1)
}

// MARK: Agent verification

/// Accepts only the agent signed with the same certificate as this helper.
private func agentRequirement(for agentIdentifier: String) -> SecRequirement {
    var selfCode: SecCode?
    var staticCode: SecStaticCode?
    var info: CFDictionary?
    guard SecCodeCopySelf([], &selfCode) == errSecSuccess,
          SecCodeCopyStaticCode(selfCode!, [], &staticCode) == errSecSuccess,
          SecCodeCopySigningInformation(staticCode!, SecCSFlags(rawValue: kSecCSSigningInformation), &info) == errSecSuccess,
          let certificates = (info as? [String: Any])?[kSecCodeInfoCertificates as String] as? [SecCertificate],
          let leaf = certificates.first
    else { fail("this helper is not signed with a certificate") }
    let hash = Insecure.SHA1.hash(data: SecCertificateCopyData(leaf) as Data).map { String(format: "%02X", $0) }.joined()
    let text = "identifier \"\(agentIdentifier)\" and anchor apple generic and certificate leaf = H\"\(hash)\""
    var requirement: SecRequirement?
    guard SecRequirementCreateWithString(text as CFString, [], &requirement) == errSecSuccess else { fail("bad requirement \(text)") }
    return requirement!
}

private func consoleUser() -> uid_t? {
    var uid: uid_t = 0
    guard SCDynamicStoreCopyConsoleUser(nil, &uid, nil) != nil, uid != 0 else { return nil }
    return uid
}

private func peerIsAgent(_ fd: Int32, uid: uid_t, requirement: SecRequirement) -> Bool {
    var peerUID: uid_t = 0
    var peerGID: gid_t = 0
    guard getpeereid(fd, &peerUID, &peerGID) == 0, peerUID == uid else { return false }
    var token = audit_token_t()
    var length = socklen_t(MemoryLayout<audit_token_t>.size)
    guard getsockopt(fd, SOL_LOCAL, LOCAL_PEERTOKEN, &token, &length) == 0 else { return false }
    let tokenData = withUnsafeBytes(of: &token) { Data($0) }
    var code: SecCode?
    guard SecCodeCopyGuestWithAttributes(nil, [kSecGuestAttributeAudit: tokenData] as CFDictionary, [], &code) == errSecSuccess
    else { return false }
    return SecCodeCheckValidity(code!, [], requirement) == errSecSuccess
}

// MARK: Keyboard

@MainActor
private final class Session {
    let uid: uid_t
    let fd: Int32
    let source: DispatchSourceRead
    /// Watches for keyboards; never opened, so it holds nothing itself.
    var monitor: IOHIDManager?
    var held: [IOHIDDevice] = []
    /// Uptime, which stops while the Mac sleeps, so sleeping never counts as a missed heartbeat.
    var lastHeartbeat = DispatchTime.now()

    init(fd: Int32, uid: uid_t, source: DispatchSourceRead) {
        self.uid = uid
        self.fd = fd
        self.source = source
    }

    /// Seizes every built-in keyboard, now and as they appear; their key presses go only to this session.
    func seize() -> Bool {
        let monitor = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        // IOHIDManager matching ignores kIOHIDBuiltInKey, so `hold` checks it on each device.
        IOHIDManagerSetDeviceMatching(monitor, [
            kIOHIDPrimaryUsagePageKey: kHIDPage_GenericDesktop, kIOHIDPrimaryUsageKey: kHIDUsage_GD_Keyboard,
        ] as CFDictionary)
        let context = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerRegisterDeviceMatchingCallback(monitor, { context, _, _, device in
            MainActor.assumeIsolated {
                _ = Unmanaged<Session>.fromOpaque(context!).takeUnretainedValue().hold(device)
            }
        }, context)
        IOHIDManagerRegisterDeviceRemovalCallback(monitor, { context, _, _, device in
            MainActor.assumeIsolated {
                let session = Unmanaged<Session>.fromOpaque(context!).takeUnretainedValue()
                session.held.removeAll { $0 == device }
                if session.held.isEmpty { session.end("device removed") }
            }
        }, context)
        self.monitor = monitor
        let devices = (IOHIDManagerCopyDevices(monitor) as? Set<IOHIDDevice>) ?? []
        for device in devices { guard hold(device) else { return false } }
        guard !held.isEmpty else {
            log("found no built-in keyboard")
            return false
        }
        IOHIDManagerScheduleWithRunLoop(monitor, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
        return true
    }

    /// Seizes `device` if it is a built-in keyboard not yet held. False only if seizing it failed.
    func hold(_ device: IOHIDDevice) -> Bool {
        guard IOHIDDeviceGetProperty(device, kIOHIDBuiltInKey as CFString) as? Bool == true,
              !held.contains(device) else { return true }
        let context = Unmanaged.passUnretained(self).toOpaque()
        IOHIDDeviceRegisterInputValueCallback(device, { context, _, _, value in
            MainActor.assumeIsolated {
                let session = Unmanaged<Session>.fromOpaque(context!).takeUnretainedValue()
                let element = IOHIDValueGetElement(value)
                session.send(HIDInput(page: IOHIDElementGetUsagePage(element), usage: IOHIDElementGetUsage(element),
                                      value: Int32(truncatingIfNeeded: IOHIDValueGetIntegerValue(value))))
            }
        }, context)
        IOHIDDeviceScheduleWithRunLoop(device, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
        let result = IOHIDDeviceOpen(device, IOOptionBits(kIOHIDOptionsTypeSeizeDevice))
        let name = IOHIDDeviceGetProperty(device, kIOHIDProductKey as CFString) as? String ?? "unnamed device"
        guard result == kIOReturnSuccess else {
            let hint = result == kIOReturnNotPermitted ? "; Input Monitoring is not granted" : ""
            log(String(format: "could not seize %@ (IOReturn 0x%08x)%@", name, result, hint))
            IOHIDDeviceUnscheduleFromRunLoop(device, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
            return false
        }
        held.append(device)
        log("holding \(name)")
        return true
    }

    func send(_ input: HIDInput) {
        let record = Wire.encode(input)
        let written = record.withUnsafeBytes { write(fd, $0.baseAddress, record.count) }
        if written != record.count { end("write failed") }
    }

    func end(_ reason: String) {
        guard current === self else { return }
        current = nil
        if let monitor {
            IOHIDManagerUnscheduleFromRunLoop(monitor, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
        }
        for device in held {
            IOHIDDeviceClose(device, IOOptionBits(kIOHIDOptionsTypeSeizeDevice))
            IOHIDDeviceUnscheduleFromRunLoop(device, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
        }
        if !held.isEmpty { log("released the built-in keyboard: \(reason)") }
        held = []
        source.cancel()
    }
}

@MainActor private var current: Session?

/// A signed app can hold the built-in keyboard only while connected as the current console user.
package enum KeyboardDaemon {
    @MainActor
    package static func run(agentIdentifier: String) {
        setvbuf(stdout, nil, _IOLBF, 0)
        setvbuf(stderr, nil, _IOLBF, 0)
        let requirement = agentRequirement(for: agentIdentifier)
        let socketPath = Wire.socketPath(for: agentIdentifier)
        unlink(socketPath)
        let listener = socket(AF_UNIX, SOCK_STREAM, 0)
        guard listener >= 0 else { fail("socket: \(errno)") }
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        withUnsafeMutableBytes(of: &address.sun_path) { buffer in
            socketPath.utf8CString.withUnsafeBytes { buffer.copyMemory(from: $0) }
        }
        let bound = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(listener, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
        }
        guard bound == 0 else { fail("bind \(socketPath): \(errno)") }
        // Anyone may connect; only the signed agent is accepted (checked per connection).
        guard chmod(socketPath, 0o666) == 0 else { fail("chmod \(socketPath): \(errno)") }
        guard listen(listener, 4) == 0 else { fail("listen: \(errno)") }

        let acceptSource = DispatchSource.makeReadSource(fileDescriptor: listener, queue: .main)
        acceptSource.setEventHandler {
            let fd = accept(listener, nil, nil)
            guard fd >= 0 else { return }
            guard current == nil else { log("rejected a second connection"); close(fd); return }
            guard let uid = consoleUser(), peerIsAgent(fd, uid: uid, requirement: requirement) else {
                log("rejected a connection that is not the signed agent for the console user")
                close(fd)
                return
            }
            var noSigPipe: Int32 = 1
            setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &noSigPipe, socklen_t(MemoryLayout<Int32>.size))
            // Non-blocking: an agent that stops reading ends the session instead of stalling this loop.
            guard fcntl(fd, F_SETFL, O_NONBLOCK) == 0 else {
                log("could not set up a non-blocking session")
                close(fd)
                return
            }
            let source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: .main)
            let session = Session(fd: fd, uid: uid, source: source)
            source.setEventHandler {
                var buffer = [UInt8](repeating: 0, count: 256)
                let count = read(fd, &buffer, buffer.count)
                if count <= 0 { session.end("agent disconnected") } else { session.lastHeartbeat = DispatchTime.now() }
            }
            source.setCancelHandler { close(fd) }
            source.resume()
            current = session
            log("agent connected")
            if session.seize() { session.send(Wire.holding) } else { session.end("seize failed") }
        }
        acceptSource.resume()

        // The agent must keep sending heartbeats; a stalled agent must not leave the keyboard held.
        let heartbeatTimer = DispatchSource.makeTimerSource(queue: .main)
        heartbeatTimer.schedule(deadline: .now(), repeating: Wire.heartbeatInterval)
        let mainTick = Atomic<UInt64>(0)
        heartbeatTimer.setEventHandler {
            mainTick.add(1, ordering: .relaxed)
            if let session = current, session.uid != consoleUser() {
                session.end("console user changed")
            }
            if let session = current, DispatchTime.now() > session.lastHeartbeat + Wire.timeout {
                session.end("agent stopped responding")
            }
        }
        heartbeatTimer.resume()

        // If this process's own main loop stalls, exit so the kernel releases the keyboard; launchd restarts it.
        Thread.detachNewThread {
            var last = mainTick.load(ordering: .relaxed)
            while true {
                Thread.sleep(forTimeInterval: 2)
                let now = mainTick.load(ordering: .relaxed)
                if now == last { FileHandle.standardError.write(Data("\(helperName): main loop stalled, exiting\n".utf8)); _exit(1) }
                last = now
            }
        }

        // Holding the keyboard needs Input Monitoring. Requesting it lists this helper in System Settings.
        if IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) != kIOHIDAccessTypeGranted {
            IOHIDRequestAccess(kIOHIDRequestTypeListenEvent)
            log("needs Input Monitoring: System Settings → Privacy & Security → Input Monitoring → \(agentIdentifier)-keyboardd")
        }

        signal(SIGPIPE, SIG_IGN)
        log("listening on \(socketPath)")
        withExtendedLifetime((acceptSource, heartbeatTimer)) { CFRunLoopRun() }
    }
}
