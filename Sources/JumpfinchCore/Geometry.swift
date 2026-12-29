import AppKit

/// Frames here use Accessibility coordinates: origin at the top-left of the primary screen, y grows down.
/// AppKit's NSScreen frames have their origin at the bottom-left, y growing up.
public enum Geometry {
    /// The visible area (without menu bar and Dock) of the screen that holds most of `windowFrame`.
    /// Nil while macOS reports no screens, briefly, during display changes.
    @MainActor
    public static func fullScreenFrame(for windowFrame: CGRect) -> CGRect? {
        let screens = NSScreen.screens
        guard let primaryHeight = screens.first?.frame.height,
              let screen = screens.max(by: { overlap(axRect(fromCocoa: $0.frame, primaryHeight: primaryHeight), windowFrame) <
                  overlap(axRect(fromCocoa: $1.frame, primaryHeight: primaryHeight), windowFrame) })
        else { return nil }
        return axRect(fromCocoa: screen.visibleFrame, primaryHeight: primaryHeight)
    }

    public static func axRect(fromCocoa rect: CGRect, primaryHeight: CGFloat) -> CGRect {
        CGRect(x: rect.minX, y: primaryHeight - rect.maxY, width: rect.width, height: rect.height)
    }

    /// Apps that size in steps (terminals snap to the character grid) can't fill the screen exactly,
    /// so covering almost all of it counts.
    public static func isFullScreen(_ frame: CGRect, in screen: CGRect) -> Bool {
        overlap(frame, screen) >= 0.95 * area(screen)
    }

    /// Where a full-screen window goes when toggled off and it has no earlier frame to return to.
    public static func centered(in screen: CGRect) -> CGRect {
        let size = CGSize(width: screen.width * 0.7, height: screen.height * 0.8)
        return CGRect(origin: CGPoint(x: screen.midX - size.width / 2, y: screen.midY - size.height / 2), size: size)
    }

    private static func overlap(_ a: CGRect, _ b: CGRect) -> CGFloat { area(a.intersection(b)) }
    private static func area(_ r: CGRect) -> CGFloat { r.isNull ? 0 : r.width * r.height }
}
