@testable import JumpfinchCore
import CoreGraphics
import Testing

struct GeometryTests {
    @Test func flipsCocoaToAccessibilityCoordinates() {
        // A 1000pt-tall primary screen with a 25pt menu bar: the visible frame starts 25pt from the top.
        let visible = CGRect(x: 0, y: 0, width: 1500, height: 975)
        #expect(Geometry.axRect(fromCocoa: visible, primaryHeight: 1000) == CGRect(x: 0, y: 25, width: 1500, height: 975))
    }

    @Test func nearlyFullCountsAsFullScreen() {
        let screen = CGRect(x: 0, y: 25, width: 1500, height: 975)
        #expect(Geometry.isFullScreen(CGRect(x: 0, y: 25, width: 1490, height: 960), in: screen))
        #expect(!Geometry.isFullScreen(Geometry.centered(in: screen), in: screen))
    }
}
