import JumpfinchCore
import SwiftUI

struct KeyboardPage: View {
    let model: AppModel
    @SwiftUI.Binding var editor: Editor?
    @State private var removing = false

    var body: some View {
        HStack {
            Heading(title: "Keymaps", subtitle: "Choose a physical key to change what it types.")
            Menu {
                ForEach(KeyNames.codes, id: \.self) { code in
                    Button(KeyNames.label(code)) { edit(code) }
                }
            } label: {
                Label("Choose key", systemImage: "plus")
            }
            .fixedSize()
        }
        VStack(spacing: 11) {
            KeyboardDiagram(mappings: model.settings.mappings, edit: edit)
            HStack {
                Text("US key positions  ·  Built-in keyboard")
                Spacer()
                Circle().fill(Theme.accent).frame(width: 7, height: 7)
                Text("Mapped keys")
            }
            .font(.caption).foregroundStyle(Theme.muted)
        }
        if !model.settings.mappings.isEmpty {
            Card {
                ForEach(model.settings.mappings) { mapping in
                    if mapping.id != model.settings.mappings.first?.id { Divider() }
                    Button { editor = .mapping(mapping) } label: {
                        HStack(spacing: 11) {
                            Keycap(label: KeyNames.label(mapping.source), selected: true)
                            Image(systemName: "arrow.right").foregroundStyle(Theme.muted)
                            ChordView(chord: mapping.output)
                            if let shifted = mapping.shifted {
                                Text("With ⇧").foregroundStyle(Theme.muted)
                                ChordView(chord: shifted)
                            }
                            Spacer()
                            Text(mapping.kind.title).font(.system(size: 12)).foregroundStyle(Theme.muted)
                            Image(systemName: "chevron.right").foregroundStyle(Theme.muted)
                        }
                        .padding(.horizontal, 17).padding(.vertical, 13).contentShape(.rect)
                    }
                    .buttonStyle(.plain).help("Edit \(KeyNames.label(mapping.source))")
                }
            }
        }
        if model.helperBundled {
            Card {
                DetailRow("Use keymaps", model.keyboardRequested ? model.keyboardStatus : "Off · Optional helper with access to all built-in key presses") {
                    if model.keyboardRequested {
                        Button("Turn off") { model.setKeyboard(false) }
                    } else {
                        Button("Enable…") { model.setKeyboard(true) }.disabled(model.settings.mappings.isEmpty)
                    }
                }
                if model.keyboardRequested, !model.keyboardActive {
                    Divider()
                    DetailRow("Helper permissions", model.awaitingApproval ? "Allow the helper to run in the background." : "Allow jumpfinch-keyboardd in Input Monitoring. Window shortcuts work without it.") {
                        if model.awaitingApproval {
                            Button("Login Items…", action: model.openLoginItems)
                        } else if model.trusted {
                            Button("Input Monitoring…", action: model.openInputMonitoring)
                        } else {
                            Button("Allow Accessibility…", action: model.requestAccess)
                        }
                    }
                }
            }
            HStack {
                Text("Saving a changed map turns keymaps off until you enable them again.").foregroundStyle(Theme.muted)
                Spacer()
                Button("Remove helper…", role: .destructive) { removing = true }
                    .confirmationDialog("Turn off keymaps and remove the helper?", isPresented: $removing) {
                        Button("Remove helper", role: .destructive, action: model.removeHelper)
                    }
            }
        } else {
            Text("This build can edit and export keymaps. Applying them needs a signed build with the keyboard helper.")
                .foregroundStyle(Theme.muted)
        }
    }

    private func edit(_ code: UInt16) {
        if let existing = model.settings.mappings.first(where: { $0.source == code }) {
            editor = .mapping(existing)
        } else {
            editor = .mapping(Mapping(source: code, kind: .replace, output: Chord(keycode: code)))
        }
    }
}

struct KeyboardDiagram: View {
    let mappings: [Mapping]
    var chosen: UInt16?
    var excluded: Set<UInt16> = []
    let edit: (UInt16) -> Void
    private static let rows: [[UInt16]] = [
        [53,122,120,99,118,96,97,98,100,101,109,103,111],
        [50,18,19,20,21,23,22,26,28,25,29,27,24,51],
        [48,12,13,14,15,17,16,32,34,31,35,33,30,42],
        [57,0,1,2,3,5,4,38,40,37,41,39,36],
        [56,6,7,8,9,11,45,46,43,47,44,60],
        [59,58,55,49,54,61,123,126,125,124]
    ]
    private static let units: [UInt16: CGFloat] = [
        51: 2, 48: 1.5, 42: 1.5, 57: 1.8, 36: 2.2, 56: 2.3, 60: 2.7,
        55: 1.55, 54: 1.55, 59: 1.25, 58: 1.25, 61: 1.25, 49: 4.15
    ]
    private static let symbols: [UInt16: String] = [
        51: "⌫", 48: "⇥", 57: "⇪", 36: "↩", 56: "⇧", 60: "⇧", 55: "⌘", 54: "⌘",
        59: "⌃", 58: "⌥", 61: "⌥"
    ]
    var body: some View {
        GeometryReader { geometry in
            VStack(spacing: 6) {
                ForEach(Self.rows.indices, id: \.self) { row in
                    HStack(spacing: 4) {
                        ForEach(Self.rows[row], id: \.self) { code in
                            key(code, width: max(0, (geometry.size.width + 4) * (row == 0 ? 1 / 13 : (Self.units[code] ?? 1) / 15) - 4))
                        }
                    }
                }
            }
        }
        .frame(height: 210)
        .padding(13)
        .background(Theme.ink.opacity(0.062), in: .rect(cornerRadius: 15))
    }

    private func key(_ code: UInt16, width: CGFloat) -> some View {
        let name = KeyNames.label(code)
        let mapping = mappings.first { $0.source == code }
        let description = mapping.map { "\(name) → \($0.output.label)" } ?? name
        return Button {
            edit(code)
        } label: {
            Keycap(label: Self.symbols[code] ?? name, width: width, height: 30, size: 12, selected: mapping != nil || chosen == code)
                .frame(width: width)
        }
        .buttonStyle(.plain)
        .disabled(excluded.contains(code))
        .opacity(excluded.contains(code) ? 0.4 : 1)
        .help(description).accessibilityLabel(description)
    }
}

private extension MappingKind {
    var title: String {
        switch self {
        case .replace: "Replace key"
        case .binding: "Custom output"
        case .modifierTap: "Modifier alone"
        }
    }
    var detail: String {
        switch self {
        case .replace: "Use a different physical key, including in shortcuts."
        case .binding: "Choose what the key sends on its own or with Shift. Other modifier combinations pass through."
        case .modifierTap: "This fires as soon as you press a modifier by itself. The key won’t act as a modifier when pressed first."
        }
    }
}

struct MappingEditor: View {
    let model: AppModel
    @State var draft: Mapping
    @State private var swap = false
    @Environment(\.dismiss) private var dismiss
    private var editing: Bool { model.settings.mappings.contains { $0.id == draft.id } }
    private var modifier: Bool { KeyNames.modifiers.contains(draft.source) }
    private var topRow: Bool {
        [Key.f1, Key.f2, Key.f3, Key.f4, Key.f5, Key.f6, Key.f7, Key.f8, Key.f9, Key.f10, Key.f11, Key.f12].contains(draft.source)
    }
    private var canSwap: Bool {
        draft.kind == .replace && draft.source != draft.output.keycode
        && !model.settings.mappings.contains { $0.source == draft.output.keycode && $0.id != draft.id }
    }
    private var noChange: Bool {
        draft.output == Chord(keycode: draft.source) && draft.shifted == nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 17) {
            Heading(title: editing ? "Edit mapping" : "Map a key", subtitle: "Key labels follow US keyboard positions.")
            Card {
                DetailRow("Physical key", "The key you press.") {
                    keyPicker("Physical key", value: $draft.source)
                }
            }
            if !topRow {
                Picker("Mapping", selection: $draft.kind) {
                    Text(MappingKind.replace.title).tag(MappingKind.replace)
                    let alternate = modifier ? MappingKind.modifierTap : .binding
                    Text(alternate.title).tag(alternate)
                }
                .pickerStyle(.segmented).labelsHidden()
            }
            Text(draft.kind.detail).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
            Card {
                if draft.kind == .replace {
                    DetailRow("Send instead", "Select a replacement key.") {
                        keyPicker("Replacement", value: .init(get: { draft.output.keycode }, set: {
                            draft.output = Chord(keycode: $0)
                        }))
                    }
                    if canSwap {
                        Divider()
                        DetailRow("Swap both ways", "Also add \(KeyNames.label(draft.output.keycode)) → \(KeyNames.label(draft.source)) as a separate mapping.") {
                            Toggle("Swap both ways", isOn: $swap).toggleStyle(.switch).labelsHidden()
                        }
                    }
                } else {
                    DetailRow("When pressed", "Choose one key or record a combination.") {
                        outputPicker("Output", value: .init(get: { noChange ? nil : draft.output }, set: {
                            draft.output = $0 ?? Chord(keycode: draft.source)
                        }))
                    }
                    if draft.kind == .binding {
                        Divider()
                        DetailRow("With Shift", "Optional. Leave blank for normal typing.") {
                            outputPicker("Shift output", value: $draft.shifted)
                        }
                    }
                }
            }
            HStack {
                if editing {
                    Button("Remove", role: .destructive) {
                        if model.editSettings({ $0.mappings.removeAll { $0.id == draft.id } }) { dismiss() }
                    }
                }
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save", action: save)
                    .buttonStyle(Primary()).keyboardShortcut(.defaultAction)
                    .disabled(noChange || (draft.kind != .replace && KeyNames.modifiers.contains(draft.output.keycode)))
            }
        }
        .onChange(of: draft.source) { old, new in
            if draft.output == Chord(keycode: old), draft.shifted == nil {
                draft.output = Chord(keycode: new)
            }
            if topRow { draft.kind = .replace }
            else if draft.kind != .replace { draft.kind = modifier ? .modifierTap : .binding }
            swap = false
        }
        .onChange(of: draft.kind) {
            swap = false
            draft.shifted = nil
            if draft.kind == .replace {
                draft.output = Chord(keycode: draft.output.keycode)
            } else if KeyNames.modifiers.contains(draft.output.keycode) {
                draft.output = Chord(keycode: draft.source)
            }
        }
    }

    private func outputPicker(_ label: String, value: SwiftUI.Binding<Chord?>) -> some View {
        Recorder(model: model, title: label, value: value, output: true)
    }

    private func keyPicker(_ label: String, value: SwiftUI.Binding<UInt16>) -> some View {
        HStack {
            Picker(label, selection: value) {
                ForEach(KeyNames.codes, id: \.self) { code in
                    Text(KeyNames.label(code)).tag(code)
                }
            }
            .labelsHidden().frame(width: 116)
            KeyChooser(title: label, mode: .single, value: .init(get: { Chord(keycode: value.wrappedValue) }, set: {
                if let chord = $0 { value.wrappedValue = chord.keycode }
            }))
        }
    }

    private func save() {
        if model.editSettings({ profile in
            if let i = profile.mappings.firstIndex(where: { $0.id == draft.id }) {
                profile.mappings[i] = draft
            } else {
                profile.mappings.append(draft)
            }
            if swap && canSwap {
                profile.mappings.append(Mapping(source: draft.output.keycode, kind: .replace, output: Chord(keycode: draft.source)))
            }
        }) { dismiss() }
    }
}
