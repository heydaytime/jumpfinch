@testable import JumpfinchCore
import ApplicationServices
import Foundation
import Testing

struct AxTests {
    /// Otherwise a key keeps pointing at its app's old window after the app restarts, and does nothing.
    @Test func elementsOfAQuitAppAreNotAlive() throws {
        let process = try Process.run(URL(fileURLWithPath: "/usr/bin/true"), arguments: [])
        process.waitUntilExit()
        #expect(!Ax.app(process.processIdentifier).isAlive)
    }
}
