import AppKit
@testable import Jumpfinch
import JumpfinchCore
import SwiftUI
import Testing

/// Render the settings views in an unordered window, with no profile I/O,
/// Accessibility requests, registration of global shortcuts or keyboard helper.
@Test(.enabled(if: ProcessInfo.processInfo.environment["JUMPFINCH_PREVIEW_DIR"] != nil))
@MainActor func previewImages() throws {
    let folder = URL(filePath: try #require(ProcessInfo.processInfo.environment["JUMPFINCH_PREVIEW_DIR"]), directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    _ = NSApplication.shared
    if NSImage(named: "Finch") == nil {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let finch = try #require(NSImage(contentsOf: root.appending(path: "resources/Finch.png")))
        finch.setName("Finch")
        let icon = try #require(NSImage(contentsOf: root.appending(path: "resources/AppIcon.icns")))
        NSApp.applicationIconImage = icon
    }

    func render(_ name: String, _ content: some View, width: CGFloat = 960, height: CGFloat? = 680, dark: Bool = false) throws {
        let view = NSHostingView(rootView: content.environment(\.colorScheme, dark ? .dark : .light)
            .environment(\.controlActiveState, .key)
            .frame(width: width, height: height))
        let size = NSSize(width: width, height: height ?? view.fittingSize.height.rounded(.up))
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        window.isReleasedWhenClosed = false
        window.contentView = view
        defer { window.close() }
        view.frame = NSRect(origin: .zero, size: size)
        view.layoutSubtreeIfNeeded()
        let bitmap = try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width * 2), pixelsHigh: Int(size.height * 2),
                                                  bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                                  bytesPerRow: 0, bitsPerPixel: 0))
        bitmap.size = size
        view.cacheDisplay(in: view.bounds, to: bitmap)
        let data = try #require(bitmap.representation(using: .png, properties: [:]))
        try data.write(to: folder.appending(component: name + ".png"))
    }

    let model = AppModel(helperBundled: false)
    try render("welcome", SettingsView(model: model))
    model.welcome = false
    try render("empty", SettingsView(model: model))
    func destination(_ name: String, _ app: String, _ code: UInt16, fill: Bool = false) -> Destination {
        var item = Destination(name: name, bundleID: "com.apple." + app)
        item.shortcut = Chord(keycode: code, mods: .option)
        item.fill = fill
        return item
    }
    var safari = destination("Safari", "Safari", 1, fill: true)
    safari.pin = Chord(keycode: 1, mods: [.option, .shift])
    model.settings.destinations = [safari]
    try render("permission", SettingsView(model: model))
    model.trusted = true
    model.settings.destinations = [safari, destination("Notes", "Notes", 45), destination("Messages", "MobileSMS", 46),
                                   destination("Finder", "finder", 3)]
    model.settings.back = Chord(keycode: 48, mods: .option)
    model.settings.toggleFill = Chord(keycode: 3, mods: [.option, .shift])
    let first = Mapping(source: Key.capsLock, kind: .replace, output: Chord(keycode: Key.escape))
    model.settings.mappings = [first, Mapping(source: Key.rightOption, kind: .replace, output: Chord(keycode: Key.returnKey))]
    for page in SectionID.allCases {
        model.selection = page
        try render(page.rawValue, SettingsView(model: model))
        if page == .shortcuts || page == .keyboard {
            try render(page.rawValue + "-dark", SettingsView(model: model), dark: true)
        }
    }
    try render("chooser", ChordPicker(title: "Jump to window", mode: .shortcut, draft: safari.shortcut) { _ in }, width: 620, height: nil)
    try render("editor", DestinationEditor(model: model, draft: safari).padding(24).background(Theme.canvas)
        .tint(Theme.accent), width: 510, height: nil)
    try render("mapping", MappingEditor(model: model, draft: first).padding(24).background(Theme.canvas)
        .tint(Theme.accent), width: 510, height: nil)
    try render("access", AccessGuide {}, width: 352, height: nil)
}
