import JumpfinchCore
import SwiftUI

/// Capture only events sent to this app during recording. Jumpfinch's own
/// global shortcuts must be unregistered until the recording ends.
struct Recorder: View {
    let model: AppModel
    let title: String
    @SwiftUI.Binding var value: Chord?
    var output = false
    @State private var monitor: Any?
    @State private var invalid = false

    var body: some View {
        HStack(spacing: 7) {
            Button {
                if monitor == nil { start() }
            } label: {
                if monitor != nil {
                    Text(invalid ? (output ? "Try another key" : "Include ⌃, ⌥ or ⌘") : "Press keys…")
                        .font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.accent)
                        .padding(.horizontal, 11).frame(height: 30)
                        .background(Theme.hero, in: .rect(cornerRadius: 8))
                } else if let value {
                    ChordView(chord: value)
                } else {
                    Label("Record", systemImage: "record.circle")
                        .font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.accent)
                        .padding(.horizontal, 10).frame(height: 30)
                        .background(Theme.accent.opacity(0.08), in: .rect(cornerRadius: 8))
                }
            }
            .buttonStyle(.plain)
            .help("Record \(title). Press Esc to cancel.")
            .accessibilityLabel("Record \(title)")
            .accessibilityValue(value?.label ?? "Unassigned")
            if monitor == nil {
                KeyChooser(title: title, mode: output ? .output : .shortcut, value: $value)
            }
            if value != nil && monitor == nil {
                Button { value = nil } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.muted)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear \(title)")
                .help("Clear \(title)")
            }
        }
        .onDisappear(perform: stop)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.willResignActiveNotification)) { _ in stop() }
    }

    private func start() {
        model.setRecording(true)
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseDown, .rightMouseDown]) { event in
            if event.type != .keyDown {
                stop()
                return event
            }
            guard !event.isARepeat else { return nil }
            var mods: Mods = []
            if event.modifierFlags.contains(.shift) { mods.insert(.shift) }
            if event.modifierFlags.contains(.control) { mods.insert(.control) }
            if event.modifierFlags.contains(.option) { mods.insert(.option) }
            if event.modifierFlags.contains(.command) { mods.insert(.command) }
            let key = event.keyCode
            if key == Key.escape, mods.isEmpty {
                stop()
                return nil
            }
            guard KeyNames.codes.contains(key), !KeyNames.modifiers.contains(key),
                  output || (key != Key.capsLock && !mods.intersection([.option, .control, .command]).isEmpty) else {
                invalid = true
                return nil
            }
            stop()
            value = Chord(keycode: key, mods: mods)
            return nil
        }
    }

    private func stop() {
        guard let monitor else { return }
        NSEvent.removeMonitor(monitor)
        self.monitor = nil
        invalid = false
        model.setRecording(false)
    }
}

/// A pointer-only path for picking keys that macOS or another app intercepts.
struct KeyChooser: View {
    enum Mode { case shortcut, output, single }
    let title: String
    let mode: Mode
    @SwiftUI.Binding var value: Chord?
    @State private var open = false

    var body: some View {
        Button { open = true } label: {
            Image(systemName: "keyboard").foregroundStyle(Theme.muted).frame(width: 23, height: 24)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Choose \(title) visually")
        .help("Choose keys with the mouse")
        .popover(isPresented: $open) {
            ChordPicker(title: title, mode: mode, draft: value) { selected in
                open = false
                value = selected
            }
        }
    }
}

struct ChordPicker: View {
    let title: String
    let mode: KeyChooser.Mode
    @State private var draft: Chord?
    let accept: (Chord) -> Void
    @State private var mods: Mods

    init(title: String, mode: KeyChooser.Mode, draft: Chord?, accept: @escaping (Chord) -> Void) {
        self.title = title
        self.mode = mode
        self.accept = accept
        _draft = State(initialValue: draft)
        _mods = State(initialValue: draft?.mods ?? [])
    }

    private var excluded: Set<UInt16> {
        switch mode {
        case .shortcut: KeyNames.modifiers.union([Key.capsLock])
        case .output: KeyNames.modifiers
        case .single: []
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text(title).font(.title3.weight(.semibold))
                Spacer()
                Text("US key positions").font(.caption).foregroundStyle(Theme.muted)
            }
            if mode != .single {
                HStack(spacing: 7) {
                    modifier(.control, "⌃ Control")
                    modifier(.option, "⌥ Option")
                    modifier(.shift, "⇧ Shift")
                    modifier(.command, "⌘ Command")
                    Spacer()
                    if mode == .shortcut && mods.intersection([.control, .option, .command]).isEmpty {
                        Text("Include ⌃, ⌥ or ⌘").foregroundStyle(Theme.muted)
                    }
                }
            }
            KeyboardDiagram(mappings: [], chosen: draft?.keycode, excluded: excluded) { code in
                draft = Chord(keycode: code, mods: mods)
            }
            HStack {
                if let draft { ChordView(chord: Chord(keycode: draft.keycode, mods: mods)) }
                else { Text("Choose a key above").foregroundStyle(Theme.muted) }
                Spacer()
                Button("Use key") {
                    if let draft { accept(Chord(keycode: draft.keycode, mods: mods)) }
                }
                .buttonStyle(Primary())
                .disabled(draft == nil || (mode == .shortcut && mods.intersection([.control, .option, .command]).isEmpty))
            }
        }
        .padding(18).frame(width: 620)
        .background(Theme.canvas)
    }

    private func modifier(_ flag: Mods, _ title: String) -> some View {
        Button { mods.formSymmetricDifference(flag) } label: {
            Keycap(label: title, height: 29, size: 12, selected: mods.contains(flag))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(mods.contains(flag) ? .isSelected : [])
    }
}
