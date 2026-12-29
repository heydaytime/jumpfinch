import AppKit
import SwiftUI

struct AccessGuide: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var lifted = false
    @State private var showingHint = false
    let dismiss: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                Finch(size: 35)
                Text("Allow window control").font(.system(size: 17, weight: .semibold))
                Spacer()
                Button(action: dismiss) { Image(systemName: "xmark.circle.fill") }
                    .buttonStyle(.plain).foregroundStyle(.secondary).accessibilityLabel("Close guide")
            }
            Text("In Privacy & Security → Accessibility, turn on Jumpfinch. If it’s missing, drag this app into the list.")
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 44, height: 44)
                Text("Jumpfinch.app").font(.headline)
                Spacer()
                Image(systemName: "arrow.up.forward").font(.title2).foregroundStyle(Theme.accent)
                    .offset(x: lifted ? 3 : 0, y: lifted ? -3 : 0)
            }
            .padding(.horizontal, 14).frame(height: 68)
            .background(Theme.hero, in: .rect(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Theme.accent.opacity(0.6), style: StrokeStyle(lineWidth: 1, dash: [5, 4])))
            .contentShape(.rect)
            .onDrag { NSItemProvider(object: Bundle.main.bundleURL as NSURL) }
            .overlay(alignment: .trailing) {
                if showingHint {
                    Image(systemName: "cursorarrow")
                        .font(.system(size: 21, weight: .bold))
                        .foregroundStyle(Color.black)
                        .shadow(color: .white, radius: 1)
                        .offset(x: lifted ? -22 : -89, y: lifted ? -35 : 20)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .task {
                guard !reduceMotion else { return }
                for _ in 0..<3 {
                    showingHint = true
                    lifted = false
                    do {
                        try await Task.sleep(for: .milliseconds(320))
                        withAnimation(.easeInOut(duration: 0.85)) { lifted = true }
                        try await Task.sleep(for: .milliseconds(950))
                        showingHint = false
                        try await Task.sleep(for: .milliseconds(350))
                    } catch { return }
                }
                lifted = false
            }
            Text("You can also click + in the list and choose Jumpfinch from Applications.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL]) }
                Spacer()
                Button("Set up later", action: dismiss).keyboardShortcut(.cancelAction)
            }
        }
        .padding(22).frame(width: 352).background(Theme.canvas).foregroundStyle(Theme.ink)
    }
}

@MainActor
final class GuidePanel: NSPanel {
    init() {
        super.init(contentRect: .zero, styleMask: [.titled, .fullSizeContentView, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        isMovableByWindowBackground = true
        hidesOnDeactivate = false
        level = .floating
        let view = NSHostingView(rootView: AccessGuide { [weak self] in self?.orderOut(nil) })
        contentView = view
        setContentSize(view.fittingSize)
        if let screen = NSScreen.main {
            let area = screen.visibleFrame
            setFrameTopLeftPoint(NSPoint(x: area.maxX - frame.width - 24, y: area.maxY - 48))
        }
    }
}
