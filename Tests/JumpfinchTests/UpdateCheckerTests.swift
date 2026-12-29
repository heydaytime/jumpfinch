import Foundation
import Testing
@testable import Jumpfinch

private func release(_ tag: String, draft: Bool = false, prerelease: Bool = false,
                     asset: String = "Jumpfinch.dmg", state: String = "uploaded") throws -> PublishedRelease {
    let json = """
    {"tag_name":"\(tag)","draft":\(draft),"prerelease":\(prerelease),"assets":[{"name":"\(asset)","state":"\(state)"}]}
    """
    return try JSONDecoder().decode(PublishedRelease.self, from: Data(json.utf8))
}

@Test func stableVersionsUseNumericOrder() throws {
    let latest = try release("v0.10.0")
    #expect(try latest.update(for: "0.9.9") == "0.10.0")
    #expect(try latest.update(for: "0.10.0") == nil)
    #expect(try latest.update(for: "1.0.0") == nil)
    #expect(throws: PublishedRelease.Failure.noBuild) { try latest.update(for: "Development") }
}

@Test func incompleteOrUnstableReleasesAreRejected() throws {
    let invalid = try [
        release("v1.0.0", draft: true), release("v1.0.0", prerelease: true),
        release("v1.0.0", asset: "Another.dmg"), release("v1.0.0", state: "starting"),
        release("v1.0.0/../other"), release("v1.0.0-rc1"), release("v1.0"), release("v1.0.0."),
        release("v-1.2.3"), release("v0.01.0"), release("1.0.0")
    ]
    for candidate in invalid {
        #expect(throws: PublishedRelease.Failure.invalidRelease) { try candidate.update(for: "0.1.0") }
    }
}
