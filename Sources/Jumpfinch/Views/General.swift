import JumpfinchCore
import SwiftUI

struct BehaviorPage: View {
    let model: AppModel
    var body: some View {
        Heading(title: "General", subtitle: "How Jumpfinch works on this Mac.")
        Card {
            DetailRow("Open at login", "Start Jumpfinch when you sign in.") {
                Toggle("Open at login", isOn: .init(get: { model.loginEnabled }, set: model.setLogin))
            }
            Divider()
            DetailRow("Show active shortcut", "Display the current destination in the menu bar.") {
                Toggle("Show active shortcut", isOn: model.preference(\.showActive))
            }
            Divider()
            DetailRow("Fill new windows automatically", "Allow Jumpfinch to resize new windows of apps set to fill.") {
                Toggle("Fill new windows", isOn: model.preference(\.autoFill))
            }
            Divider()
            UpdateSettings()
        }
        .toggleStyle(.switch).labelsHidden()
        Card {
            DetailRow("Accessibility", "Lets Jumpfinch focus and resize windows when you use a shortcut.") {
                if model.trusted {
                    Label("Allowed", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                } else {
                    Button("Set up…", action: model.requestAccess)
                }
            }
            Divider()
            DetailRow("Profile", "Move shortcuts, preferences and keymaps between Macs.") {
                ProfileButtons(model: model)
            }
        }
    }
}

struct AboutPage: View {
    let model: AppModel
    private let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "Development"
    var body: some View {
        HStack(spacing: 13) {
            Finch(size: 70)
            Heading(title: "Jumpfinch", subtitle: "Version \(version)  ·  MIT License")
        }
        Card {
            DetailRow("How do I jump to a specific window?", "Add an app under Shortcuts and record a second shortcut for assigning a window. Focus the window you want, then press the assignment shortcut. The pin lasts while the window and Jumpfinch stay open.") { }
            Divider()
            DetailRow("Can I switch between windows of one app?", "Add the same app twice. Give each destination its own shortcuts and assign a different window to each one.") { }
            Divider()
            DetailRow("Why does a shortcut do nothing?", "Check that shortcuts are on, Accessibility is allowed and the app is open. To start a closed app, enable that option in the shortcut editor.") { }
            Divider()
            DetailRow("Do I need keymaps?", "No. They change typing on your built-in keyboard and require a separate helper. Leave them off to use only window shortcuts.") { }
        }
        Text("Jumpfinch began as a fork of Nikita Bobko’s AeroSpace. It is now an independent project.")
            .foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
        HStack {
            Button("Show welcome screen") { model.welcome = true }
            if let license = Bundle.main.url(forResource: "LICENSE", withExtension: nil),
               let notice = Bundle.main.url(forResource: "THIRD_PARTY_NOTICES", withExtension: "md") {
                Button("License and notices") { NSWorkspace.shared.activateFileViewerSelecting([license, notice]) }
            }
        }
    }
}
