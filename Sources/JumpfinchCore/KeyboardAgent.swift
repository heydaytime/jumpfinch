import AppKit
import Foundation

/// Receives the built-in keyboard's key presses from the helper, applies the selected layout
/// and types the result. Everything here runs on `queue`, never the main thread: window code there can
/// wait up to a second on an unresponsive app, and typing must not.
package final class KeyboardAgent: @unchecked Sendable { // state is only touched on `queue`
    private let queue: DispatchQueue
    private let socketPath: String
    private let driver: Driver
    private var running = false
    private var generation = 0
    private var fd: Int32 = -1
    private var readSource: DispatchSourceRead?
    private var heartbeat: DispatchSourceTimer?
    private var buffer = Data()
    package enum State: Sendable { case connected, waiting, accessLost }
    private let onState: @MainActor @Sendable (State) -> Void

    package init(agentIdentifier: String, layout: Layout, onState: @escaping @MainActor @Sendable (State) -> Void) {
        queue = DispatchQueue(label: agentIdentifier + ".keyboard", qos: .userInteractive)
        socketPath = Wire.socketPath(for: agentIdentifier)
        self.onState = onState
        driver = Driver(queue: queue, layout: layout)
    }

    package func start() {
        queue.async {
            self.running = true
            self.connect()
        }
    }

    /// Releases held keys before the app exits, so nothing stays pressed system-wide.
    package func stop() {
        queue.sync {
            self.running = false
            self.disconnect()
        }
    }

    private func connect() {
        guard AXIsProcessTrusted() else { return accessLost() }
        let generation = self.generation
        let socketFD = socket(AF_UNIX, SOCK_STREAM, 0)
        guard socketFD >= 0 else { return retry() }
        fd = socketFD
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        withUnsafeMutableBytes(of: &address.sun_path) { buffer in
            socketPath.utf8CString.withUnsafeBytes { buffer.copyMemory(from: $0) }
        }
        let result = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { Darwin.connect(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
        }
        guard result == 0 else { return retry() }
        var uid: uid_t = 0
        var gid: gid_t = 0
        guard getpeereid(socketFD, &uid, &gid) == 0, uid == 0,
              fcntl(socketFD, F_SETFL, O_NONBLOCK) == 0 else { return retry() }
        var noSigPipe: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &noSigPipe, socklen_t(MemoryLayout<Int32>.size))

        let read = DispatchSource.makeReadSource(fileDescriptor: fd, queue: queue)
        read.setCancelHandler { close(socketFD) }
        read.setEventHandler { [weak self] in
            guard let self, self.running, self.generation == generation else { return }
            var chunk = [UInt8](repeating: 0, count: 4096)
            let count = Darwin.read(fd, &chunk, chunk.count)
            guard count > 0 else { return retry() }
            buffer.append(contentsOf: chunk[0 ..< count])
            for input in Wire.decode(&buffer) {
                if input == Wire.holding {
                    let onState = onState
                    DispatchQueue.main.async { onState(.connected) }
                } else {
                    driver.handle(input)
                }
            }
        }
        read.resume()
        readSource = read

        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now(), repeating: Wire.heartbeatInterval)
        timer.setEventHandler { [weak self] in
            guard let self, self.running, self.generation == generation else { return }
            guard AXIsProcessTrusted() else { return accessLost() }
            let written = Wire.heartbeat.withUnsafeBytes { write(socketFD, $0.baseAddress, Wire.recordSize) }
            if written != Wire.recordSize { retry() }
        }
        timer.resume()
        heartbeat = timer
    }

    private func accessLost() {
        running = false
        disconnect()
        let changed = onState
        DispatchQueue.main.async { changed(.accessLost) }
    }

    private func retry() {
        disconnect()
        guard running else { return }
        let generation = self.generation
        let onState = onState
        DispatchQueue.main.async { onState(.waiting) }
        queue.asyncAfter(deadline: .now() + 2) { [weak self] in
            guard let self, self.running, self.generation == generation else { return }
            self.connect()
        }
    }

    private func disconnect() {
        generation += 1
        heartbeat?.cancel()
        heartbeat = nil
        if let readSource {
            readSource.cancel()
            self.readSource = nil
        } else if fd >= 0 { close(fd) }
        fd = -1
        buffer.removeAll()
        driver.releaseAll()
    }

    /// Feeds key presses through the keyboard model and posts the result, repeating held keys.
    private final class Driver {
        private var keyboard: Keyboard
        private let poster = Poster()
        private let queue: DispatchQueue
        private var repeatTimer: DispatchSourceTimer?
        private let initialDelay: TimeInterval
        private let interval: TimeInterval

        init(queue: DispatchQueue, layout: Layout) {
            keyboard = Keyboard(layout: layout)
            self.queue = queue
            // macOS stores these in units of 15 ms.
            let defaults = UserDefaults.standard
            initialDelay = Double(defaults.object(forKey: "InitialKeyRepeat") as? Int ?? 15) * 0.015
            interval = Double(defaults.object(forKey: "KeyRepeat") as? Int ?? 2) * 0.015
        }

        func handle(_ input: HIDInput) {
            let before = keyboard.repeating
            for action in keyboard.handle(input) { poster.post(action) }
            let after = keyboard.repeating
            if after == before && after != nil { return }
            repeatTimer?.cancel()
            repeatTimer = nil
            guard after != nil else { return }
            let timer = DispatchSource.makeTimerSource(queue: queue)
            timer.schedule(deadline: .now() + initialDelay, repeating: interval)
            timer.setEventHandler { [weak self] in
                guard let self, let action = keyboard.repeating else { return }
                poster.post(action, isRepeat: true)
            }
            timer.resume()
            repeatTimer = timer
        }

        /// Releases everything held, so a lost connection never leaves a key or modifier down system-wide.
        func releaseAll() {
            repeatTimer?.cancel()
            repeatTimer = nil
            for action in keyboard.releaseAll() { poster.post(action) }
        }
    }
}

/// Posts `Action`s as system events. Uses the HID system state, so held modifiers also apply to
/// other input (⌘-click on the trackpad).
package final class Poster {
    private let source: CGEventSource
    private let marker: Int64

    package init(marker: Int64 = 0) {
        self.marker = marker
        source = CGEventSource(stateID: .hidSystemState)!
    }

    package func post(_ action: Action, isRepeat: Bool = false) {
        switch action {
            case .key(let code, let down, let flags):
                post(keyboard(code, down: down, flags: flags, isRepeat: isRepeat))
            case .modifiers(let code, let flags):
                let event = keyboard(code, down: true, flags: flags, isRepeat: false)
                event.type = .flagsChanged
                post(event)
            case .media(let key, let down):
                let data1 = Int(key.rawValue) << 16 | (down ? 0xA : 0xB) << 8 | (isRepeat ? 1 : 0)
                let event = NSEvent.otherEvent(
                    with: .systemDefined, location: .zero, modifierFlags: NSEvent.ModifierFlags(rawValue: down ? 0xA00 : 0xB00),
                    timestamp: 0, windowNumber: 0, context: nil, subtype: 8, data1: data1, data2: -1,
                )!.cgEvent!
                post(event)
            case .unknown: break
        }
    }

    private func keyboard(_ code: UInt16, down: Bool, flags: CGEventFlags, isRepeat: Bool) -> CGEvent {
        let event = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: down)!
        // Preserve Caps Lock state shared with external keyboards.
        let capsLock = CGEventSource.flagsState(.hidSystemState).intersection(.maskAlphaShift)
        event.flags = flags.union(capsLock).union(.maskNonCoalesced)
        event.setIntegerValueField(.keyboardEventAutorepeat, value: isRepeat ? 1 : 0)
        return event
    }

    private func post(_ event: CGEvent) {
        event.setIntegerValueField(.eventSourceUserData, value: marker)
        event.post(tap: .cghidEventTap)
    }
}
