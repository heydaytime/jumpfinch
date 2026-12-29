import JumpfinchCore
import SwiftUI

enum Theme {
    static let accent = color(0xC34710, 0xFF9F60)
    static let ink = color(0x27231F, 0xF9F5EE)
    static let panel = color(0xF4F2EE, 0x242321)
    static let canvas = color(0xFBFAF8, 0x1B1A19)
    static let muted = color(0x69635D, 0xBBB6AF)
    static let card = color(0xFFFFFF, 0x2A2928)
    static let key = color(0xF9F8F6, 0x393735)
    static let rule = ink.opacity(0.105)
    static let hero = color(0xFFEACE, 0x382B23)

    private static func color(_ light: Int, _ dark: Int) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let rgb = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
            return NSColor(
                srgbRed: CGFloat((rgb >> 16) & 255) / 255,
                green: CGFloat((rgb >> 8) & 255) / 255,
                blue: CGFloat(rgb & 255) / 255, alpha: 1
            )
        })
    }
}

struct Finch: View {
    var size: CGFloat = 40
    var body: some View {
        Image(nsImage: NSImage(named: "Finch") ?? NSApp.applicationIconImage)
            .resizable().scaledToFit().frame(width: size, height: size).accessibilityHidden(true)
    }
}

struct Primary: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .padding(.horizontal, 15).frame(height: 35)
            .foregroundStyle(Color.white)
            .background(Color(red: 0.78, green: 0.28, blue: 0.05), in: .rect(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.black.opacity(0.09)))
            .shadow(color: Theme.accent.opacity(0.13), radius: 3, y: 2)
            .brightness(configuration.isPressed ? -0.09 : 0)
            .opacity(enabled ? 1 : 0.45)
            .contentShape(.rect)
    }
}

struct Card<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        VStack(spacing: 0) { content }
            .frame(maxWidth: .infinity)
            .background(Theme.card, in: .rect(cornerRadius: 15))
            .overlay(RoundedRectangle(cornerRadius: 15).strokeBorder(Theme.rule))
    }
}

struct DetailRow<Content: View>: View {
    let title: String
    let detail: String
    @ViewBuilder let content: Content

    init(_ title: String, _ detail: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.detail = detail
        self.content = content()
    }

    var body: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: 13, weight: .medium))
                if !detail.isEmpty {
                    Text(detail).font(.system(size: 12)).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
            content
        }
        .padding(.horizontal, 17).padding(.vertical, 14)
    }
}

struct Heading: View {
    let title: String
    let subtitle: String
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.system(size: 28, weight: .bold, design: .rounded)).accessibilityAddTraits(.isHeader)
            Text(subtitle).font(.system(size: 13)).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct Keycap: View {
    var label: String
    var width: CGFloat = 26
    var height: CGFloat = 25
    var size: CGFloat = 13
    var selected = false
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: height * 0.23)
        Text(label)
            .font(.system(size: size, weight: .medium, design: .rounded))
            .lineLimit(1).minimumScaleFactor(0.65)
            .padding(.horizontal, 5).frame(minWidth: width).frame(height: height)
            .foregroundStyle(selected ? Theme.accent : Theme.ink)
            .background(selected ? Theme.hero : Theme.key, in: shape)
            .overlay(shape.strokeBorder(selected ? Theme.accent.opacity(0.45) : Theme.rule))
            .background(shape.fill(selected ? Theme.accent : Theme.ink.opacity(0.19)).offset(y: max(height / 18, 1.5)))
    }
}

struct ChordView: View {
    let chord: Chord
    var body: some View {
        HStack(spacing: 4) {
            if chord.mods.contains(.control) { Keycap(label: "⌃") }
            if chord.mods.contains(.option) { Keycap(label: "⌥") }
            if chord.mods.contains(.shift) { Keycap(label: "⇧") }
            if chord.mods.contains(.command) { Keycap(label: "⌘") }
            Keycap(label: KeyNames.label(chord.keycode))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(chord.label)
    }
}

struct ProfileButtons: View {
    let model: AppModel
    var body: some View {
        HStack {
            Button("Import…", systemImage: "square.and.arrow.down", action: model.importProfile)
            Button("Export…", systemImage: "square.and.arrow.up", action: model.exportProfile)
        }
    }
}

extension View {
    func settingsError(_ model: AppModel, active: Bool = true) -> some View {
        alert("Jumpfinch", isPresented: SwiftUI.Binding(get: { active && model.error != nil },
                                                        set: { if !$0 { model.error = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.error ?? "")
        }
    }
}

extension AppModel {
    @discardableResult
    func editSettings(_ change: (inout JumpfinchCore.Settings) -> Void) -> Bool {
        var draft = settings
        change(&draft)
        return save(draft)
    }

    func preference<Value>(_ key: WritableKeyPath<JumpfinchCore.Settings, Value>) -> SwiftUI.Binding<Value> {
        SwiftUI.Binding(get: { self.settings[keyPath: key] },
                        set: { value in self.editSettings { $0[keyPath: key] = value } })
    }
}
