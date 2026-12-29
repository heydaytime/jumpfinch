import JumpfinchCore
import SwiftUI

enum Editor: Identifiable {
    case shortcut(Destination), mapping(Mapping)
    var id: UUID {
        switch self {
        case .shortcut(let destination): destination.id
        case .mapping(let mapping): mapping.id
        }
    }
}

struct SettingsView: View {
    let model: AppModel
    @State private var editor: Editor?

    var body: some View {
        Group {
            if model.welcome {
                Welcome(model: model, add: addShortcut)
            } else {
                HStack(spacing: 0) {
                    sidebar.frame(width: 200)
                    Rectangle().fill(Theme.rule).frame(width: 1)
                    ScrollView {
                        VStack(alignment: .leading, spacing: 23) {
                            switch model.selection {
                            case .shortcuts: ShortcutsPage(model: model, editor: $editor, add: addShortcut)
                            case .keyboard: KeyboardPage(model: model, editor: $editor)
                            case .behavior: BehaviorPage(model: model)
                            case .about: AboutPage(model: model)
                            }
                        }
                        .padding(.horizontal, 29).padding(.vertical, 33)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .id(model.selection)
                }
            }
        }
        .background(Theme.canvas)
        .foregroundStyle(Theme.ink)
        .tint(Theme.accent)
        .sheet(item: $editor) { item in
            Group {
                switch item {
                case .shortcut(let destination): DestinationEditor(model: model, draft: destination)
                case .mapping(let mapping): MappingEditor(model: model, draft: mapping)
                }
            }
            .padding(24).frame(width: 510).background(Theme.canvas)
            .settingsError(model)
            .tint(Theme.accent)
        }
        .settingsError(model, active: editor == nil)
        .onChange(of: model.addDestination, initial: true) {
            if model.addDestination {
                model.addDestination = false
                addShortcut()
            }
        }
    }

    private func addShortcut() {
        if model.welcome { model.finishWelcome() }
        model.selection = .shortcuts
        editor = .shortcut(Destination(name: "", bundleID: ""))
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 7) {
                Finch(size: 38)
                Text("Jumpfinch").font(.system(size: 19, weight: .bold, design: .rounded))
            }
            .padding(.leading, 7).padding(.top, 36).padding(.bottom, 25)
            item(.shortcuts, "Shortcuts", "command", count: model.settings.destinations.count)
            item(.keyboard, "Keymaps", "keyboard", count: model.settings.mappings.count)
            Divider().padding(.horizontal, 11).padding(.vertical, 12)
            item(.behavior, "General", "slider.horizontal.3")
            item(.about, "Help & About", "questionmark.circle")
            Spacer()
            HStack {
                Circle().fill(statusColor).frame(width: 8, height: 8)
                Text(status).font(.system(size: 12, weight: .medium))
                Spacer()
                Button { model.paused.toggle() } label: {
                    Image(systemName: model.paused ? "play.fill" : "pause.fill").frame(width: 24, height: 24)
                }
                .help(model.paused ? "Resume shortcuts" : "Pause shortcuts")
                .accessibilityLabel(model.paused ? "Resume shortcuts" : "Pause shortcuts")
                .buttonStyle(.plain)
            }
            .padding(.leading, 12).padding(.trailing, 7).padding(.vertical, 6)
            .background(Theme.ink.opacity(0.05), in: .rect(cornerRadius: 10))
            .padding(.bottom, 15)
        }
        .padding(.horizontal, 12)
        .background(Theme.panel)
    }

    private var configured: Bool {
        model.settings.destinations.contains(where: \.enabled) || model.settings.back != nil || model.settings.toggleFill != nil
    }
    private var statusColor: Color {
        if model.paused || !configured { return .secondary }
        return model.trusted && model.shortcutProblems.isEmpty ? .green : .orange
    }
    private var status: String {
        if model.paused { return "Paused" }
        if !configured { return "No shortcuts" }
        if !model.shortcutProblems.isEmpty { return "Shortcut conflict" }
        return model.trusted ? "Shortcuts on" : "Access needed"
    }

    private func item(_ section: SectionID, _ title: String, _ icon: String, count: Int = 0) -> some View {
        let active = model.selection == section
        return Button {
            model.selection = section
        } label: {
            HStack(spacing: 10) {
                Image(systemName: icon).font(.system(size: 15, weight: .medium)).frame(width: 19)
                Text(title)
                Spacer()
                if count > 0 {
                    Text("\(count)").font(.caption.weight(.medium)).monospacedDigit().foregroundStyle(Theme.muted)
                }
            }
            .font(.system(size: 13, weight: active ? .semibold : .regular))
            .foregroundStyle(active ? Theme.accent : Theme.ink)
            .padding(.horizontal, 11).frame(height: 36)
            .background(active ? Theme.accent.opacity(0.11) : .clear, in: .rect(cornerRadius: 10))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}

private struct Welcome: View {
    let model: AppModel
    var add: () -> Void
    var body: some View {
        HStack(spacing: 0) {
            ZStack {
                RadialGradient(colors: [Theme.hero, Theme.hero.opacity(0.4)], center: .center,
                               startRadius: 20, endRadius: 390)
                ForEach(0..<3) { i in
                    Circle().strokeBorder(Theme.accent.opacity(0.12), lineWidth: 1)
                        .frame(width: CGFloat(310 + i * 130))
                }
                VStack(spacing: -13) {
                    Finch(size: 195).offset(x: 36, y: 9)
                    HStack(spacing: 10) {
                        Keycap(label: "⌥", width: 90, height: 80, size: 40)
                        Keycap(label: "S", width: 90, height: 80, size: 40, selected: true)
                    }
                    .shadow(color: .black.opacity(0.11), radius: 10, y: 10)
                }
            }
            .frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity)
            .clipped().accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 19) {
                Text("JUMPFINCH").font(.system(size: 12, weight: .bold)).tracking(2).foregroundStyle(Theme.accent)
                Text("Go straight to\nyour window.").font(.system(size: 37, weight: .bold, design: .rounded))
                Text("Pick an app and give it a shortcut. Press those keys from anywhere to bring its window forward.")
                    .font(.system(size: 15)).lineSpacing(4).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
                VStack(alignment: .leading, spacing: 13) {
                    Label("Remap keys across apps", systemImage: "keyboard")
                    Label("Choose when windows resize", systemImage: "rectangle.expand.vertical")
                    Label("Keep settings on this Mac", systemImage: "lock")
                }
                .padding(.vertical, 10)
                Button("Add my first shortcut", systemImage: "plus", action: add).buttonStyle(Primary())
                Button("Remap a key", systemImage: "keyboard") {
                    model.selection = .keyboard
                    model.finishWelcome()
                }.buttonStyle(.link)
                Button("Explore settings", action: model.finishWelcome).buttonStyle(.link).foregroundStyle(Theme.accent)
            }
            .padding(.horizontal, 46).frame(width: 438)
        }
    }
}
