import JumpfinchCore
import SwiftUI
import UniformTypeIdentifiers

private extension Destination {
    init?(application url: URL) {
        guard url.isFileURL, url.pathExtension.lowercased() == "app",
              let identifier = Bundle(url: url)?.bundleIdentifier, identifier != Bundle.main.bundleIdentifier else { return nil }
        let name = FileManager.default.displayName(atPath: url.path)
        self.init(name: name.hasSuffix(".app") ? String(name.dropLast(4)) : name, bundleID: identifier)
    }
}

private struct AppIcon: View {
    let bundleID: String
    private var icon: NSImage? {
        let workspace = NSWorkspace.shared
        return workspace.urlForApplication(withBundleIdentifier: bundleID).map { workspace.icon(forFile: $0.path) }
    }
    var body: some View {
        Group {
            if let icon {
                Image(nsImage: icon).resizable().scaledToFit()
            } else {
                Image(systemName: "app.dashed").resizable().scaledToFit().foregroundStyle(Theme.muted).padding(4)
            }
        }
        .frame(width: 36, height: 36)
        .accessibilityHidden(true)
    }
}

struct ShortcutsPage: View {
    let model: AppModel
    @SwiftUI.Binding var editor: Editor?
    let add: () -> Void
    @State private var hovering = false

    var body: some View {
        HStack {
            Heading(title: "Shortcuts", subtitle: "Give each window a shortcut of its own.")
            Button("Add shortcut", systemImage: "plus", action: add).buttonStyle(Primary())
        }
        if !model.trusted && (!model.settings.destinations.isEmpty || !model.settings.bindings.isEmpty) {
            HStack(spacing: 12) {
                Image(systemName: "lock.open").font(.title2)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Allow window control").fontWeight(.semibold)
                    Text("Turn on Accessibility to start using your shortcuts.").foregroundStyle(Theme.muted)
                }
                Spacer()
                Button("Set up…", action: model.requestAccess)
            }
            .padding(15).background(Theme.hero, in: .rect(cornerRadius: 12))
        }
        if !model.shortcutProblems.isEmpty {
            Label(model.shortcutProblems.joined(separator: "\n"), systemImage: "exclamationmark.triangle")
                .foregroundStyle(Theme.accent)
                .fixedSize(horizontal: false, vertical: true)
                .padding(15).frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.hero, in: .rect(cornerRadius: 12))
        } else if model.showFirstJump && model.trusted && !model.paused,
                  let first = model.firstJump, let shortcut = first.shortcut {
            HStack(spacing: 12) {
                Image(systemName: "checkmark.circle.fill").font(.title2).foregroundStyle(.green)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Window control is ready").fontWeight(.semibold)
                    Text("With \(first.name) open, try your shortcut.").foregroundStyle(Theme.muted)
                }
                Spacer()
                ChordView(chord: shortcut)
                Button { model.showFirstJump = false } label: { Image(systemName: "xmark") }
                    .buttonStyle(.plain).accessibilityLabel("Dismiss")
            }
            .padding(15).background(Theme.hero, in: .rect(cornerRadius: 12))
        }
        VStack(alignment: .leading, spacing: 10) {
            if model.settings.destinations.isEmpty {
                Button(action: add) {
                    VStack(spacing: 10) {
                        Image(systemName: "macwindow.badge.plus").font(.system(size: 36)).foregroundStyle(Theme.accent)
                        Text("Choose an app to get started").font(.system(size: 16, weight: .semibold))
                        Text("Click here or drop an app from Finder.").foregroundStyle(Theme.muted)
                    }
                    .frame(maxWidth: .infinity, minHeight: 166)
                    .background(Theme.card, in: .rect(cornerRadius: 15))
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .overlay(RoundedRectangle(cornerRadius: 15).strokeBorder(Theme.ink.opacity(0.21), style: StrokeStyle(dash: [5, 5])))
            } else {
                HStack {
                    Text("Applications").font(.headline)
                    Spacer()
                    Text("Drop an app here to add it").font(.caption).foregroundStyle(Theme.muted)
                }
                Card {
                    ForEach(model.settings.destinations) { item in
                        if item.id != model.settings.destinations.first?.id { Divider().padding(.leading, 65) }
                        row(item)
                    }
                }
            }
        }
        .overlay(RoundedRectangle(cornerRadius: 15).strokeBorder(hovering ? Theme.accent : .clear, lineWidth: 2))
        .dropDestination(for: URL.self) { urls, _ in
            guard urls.count == 1, let item = Destination(application: urls[0]) else {
                model.error = "Drop a single Mac application from Finder."
                return false
            }
            editor = .shortcut(item)
            return true
        } isTargeted: { hovering = $0 }

        VStack(alignment: .leading, spacing: 10) {
            Text("Window actions").font(.headline)
            Card {
                DetailRow("Jump back", "Return to the previous destination.") {
                    Recorder(model: model, title: "Jump back", value: model.preference(\.back))
                }
                Divider()
                DetailRow("Fill or restore", "Toggle between the visible screen and the previous window size.") {
                    Recorder(model: model, title: "Fill or restore", value: model.preference(\.toggleFill))
                }
            }
        }
    }

    private func row(_ item: Destination) -> some View {
        HStack(spacing: 14) {
            Button {
                editor = .shortcut(item)
            } label: {
                HStack(spacing: 12) {
                    AppIcon(bundleID: item.bundleID)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.name).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                        Text([item.fill ? "Focus & fill" : "Focus", item.launch ? "Open if closed" : nil,
                              item.pin.map { "Assign \($0.label)" }].compactMap { $0 }.joined(separator: "  ·  "))
                            .font(.system(size: 12)).foregroundStyle(Theme.muted).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    if let chord = item.shortcut {
                        ChordView(chord: chord)
                    } else {
                        Text("Menu only").foregroundStyle(Theme.muted)
                    }
                }
                .contentShape(.rect).opacity(item.enabled ? 1 : 0.57)
            }
            .buttonStyle(.plain).help("Edit \(item.name)")
            Toggle("Enable \(item.name)", isOn: .init(get: { item.enabled }, set: { enabled in
                model.editSettings { draft in
                    if let i = draft.destinations.firstIndex(where: { $0.id == item.id }) {
                        draft.destinations[i].enabled = enabled
                    }
                }
            }))
            .toggleStyle(.switch).labelsHidden().controlSize(.small)
            Button { editor = .shortcut(item) } label: {
                Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.muted)
            }
            .buttonStyle(.plain).accessibilityLabel("Edit \(item.name)")
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
    }
}

struct DestinationEditor: View {
    let model: AppModel
    @State var draft: Destination
    @Environment(\.dismiss) private var dismiss
    @State private var browsing = false
    @State private var deleting = false
    @State private var runningApps: [Destination] = []

    private var editing: Bool { model.settings.destinations.contains { $0.id == draft.id } }
    private var chosen: Bool { !draft.bundleID.isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: 17) {
            Heading(title: editing ? "Edit shortcut" : "Add shortcut",
                    subtitle: "Choose an app, then record the keys that bring it forward.")
            Card {
                HStack(spacing: 12) {
                    AppIcon(bundleID: draft.bundleID)
                    if chosen {
                        TextField("Destination name", text: $draft.name)
                            .textFieldStyle(.roundedBorder).accessibilityLabel("Destination name")
                    } else {
                        Text("Application").fontWeight(.medium)
                        Spacer()
                    }
                    Button(chosen ? "Change…" : "Browse…") { browsing = true }
                    Menu("Running apps") {
                        ForEach(runningApps, id: \.bundleID) { app in
                            Button(app.name) { select(app) }
                        }
                    }
                    .fixedSize()
                }
                .padding(14)
            }
            .onAppear { runningApps = availableApps() }
            .fileImporter(isPresented: $browsing, allowedContentTypes: [.applicationBundle]) { result in
                do { choose(try result.get()) }
                catch { model.error = error.localizedDescription }
            }
            .dropDestination(for: URL.self) { urls, _ in
                guard let url = urls.first, urls.count == 1 else { return false }
                return choose(url)
            }

            Card {
                DetailRow("Jump to window", "Use ⌘, ⌥ or ⌃ with another key.") {
                    Recorder(model: model, title: "Jump to window", value: $draft.shortcut)
                }
                Divider()
                DetailRow("Assign current window", "Optional. Press this shortcut on the window you want to remember.") {
                    Recorder(model: model, title: "Assign current window", value: $draft.pin)
                }
                Divider()
                DetailRow("Fill screen", "Resize the window when you jump to it.") {
                    Toggle("Fill screen", isOn: $draft.fill)
                }
                Divider()
                DetailRow("Open if closed", "Launch this app if it isn’t running.") {
                    Toggle("Open if closed", isOn: $draft.launch)
                }
            }
            .toggleStyle(.switch).labelsHidden()
            HStack {
                if editing {
                    Button("Remove…", role: .destructive) { deleting = true }
                        .confirmationDialog("Remove \(draft.name)?", isPresented: $deleting) {
                            Button("Remove shortcut", role: .destructive) {
                                if model.editSettings({ $0.destinations.removeAll { $0.id == draft.id } }) { dismiss() }
                            }
                        }
                } else if draft.shortcut == nil {
                    Text("Leave the keys blank for menu access only.").font(.caption).foregroundStyle(Theme.muted)
                }
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save", action: save)
                    .keyboardShortcut(.defaultAction).buttonStyle(Primary())
                    .disabled(!chosen || draft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
    }

    private func availableApps() -> [Destination] {
        var seen = Set<String>()
        return NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular }
            .compactMap(\.bundleURL).compactMap(Destination.init(application:))
            .filter { seen.insert($0.bundleID).inserted }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    @discardableResult
    private func choose(_ url: URL) -> Bool {
        guard let item = Destination(application: url) else {
            model.error = "Choose a Mac application other than Jumpfinch."
            return false
        }
        select(item)
        return true
    }

    private func select(_ item: Destination) {
        draft.bundleID = item.bundleID
        draft.name = item.name
    }

    private func save() {
        draft.name = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        if model.editSettings({ profile in
            if let index = profile.destinations.firstIndex(where: { $0.id == draft.id }) {
                profile.destinations[index] = draft
            } else {
                profile.destinations.append(draft)
            }
        }) { dismiss() }
    }
}
