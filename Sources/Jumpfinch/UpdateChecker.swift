import AppKit
import SwiftUI

/// Read release metadata only. The browser opens a fixed GitHub origin and macOS
/// handles installation and signature checks. No remote message or URL is executed.
struct PublishedRelease: Decodable {
    private struct Asset: Decodable {
        let name: String
        let state: String
    }

    private let tag_name: String
    private let draft: Bool
    private let prerelease: Bool
    private let assets: [Asset]

    enum Failure: LocalizedError {
        case invalidRelease, noBuild, unavailable
        var errorDescription: String? {
            switch self {
            case .invalidRelease: "GitHub has no complete stable release. Try again later."
            case .noBuild: "Open the packaged Jumpfinch app to check for updates."
            case .unavailable: "Couldn’t check GitHub. Try again later."
            }
        }
    }

    func update(for installed: String) throws -> String? {
        func components(_ version: String) -> [Int]? {
            let fields = version.split(separator: ".", omittingEmptySubsequences: false)
            let numbers = fields.compactMap { Int($0) }
            guard numbers.count == 3, numbers.allSatisfy({ $0 >= 0 }),
                  numbers.map(String.init).joined(separator: ".") == version else { return nil }
            return numbers
        }
        guard let current = components(installed) else { throw Failure.noBuild }
        let version = String(tag_name.dropFirst())
        guard tag_name.first == "v", let latest = components(version), !draft, !prerelease,
              assets.contains(where: { $0.name == "Jumpfinch.dmg" && $0.state == "uploaded" })
        else { throw Failure.invalidRelease }
        return current.lexicographicallyPrecedes(latest) ? version : nil
    }
}

@MainActor @Observable
final class UpdateChecker {
    static let shared = UpdateChecker()
    private let defaults = UserDefaults.standard
    private var scheduled: Task<Void, Never>?
    private(set) var checking = false
    private(set) var result: String?
    var automatic = UserDefaults.standard.bool(forKey: "automaticUpdateChecks") {
        didSet {
            defaults.set(automatic, forKey: "automaticUpdateChecks")
            start()
        }
    }

    func start() {
        scheduled?.cancel()
        scheduled = nil
        guard automatic else { return }
        scheduled = Task {
            while !Task.isCancelled {
                if let last = defaults.object(forKey: "lastUpdateCheck") as? Date {
                    let week: TimeInterval = 7 * 24 * 60 * 60
                    let remaining = min(week, week + last.timeIntervalSinceNow)
                    if remaining > 0 {
                        do { try await Task.sleep(for: .seconds(remaining), tolerance: .seconds(60)) }
                        catch { return }
                    }
                }
                guard !Task.isCancelled else { return }
                defaults.set(Date(), forKey: "lastUpdateCheck")
                await check()
            }
        }
    }

    func check() async {
        guard !checking else { return }
        checking = true
        defer { checking = false }
        do {
            guard let installed = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
            else { throw PublishedRelease.Failure.noBuild }
            let endpoint = URL(string: "https://api.github.com/repos/heydaytime/jumpfinch/releases/latest")!
            var request = URLRequest(url: endpoint, timeoutInterval: 15)
            request.setValue("Jumpfinch", forHTTPHeaderField: "User-Agent")
            let session = URLSession(configuration: .ephemeral)
            defer { session.finishTasksAndInvalidate() }
            let (data, response) = try await session.data(for: request)
            guard response.url == endpoint, (response as? HTTPURLResponse)?.statusCode == 200
            else { throw PublishedRelease.Failure.unavailable }
            let release = try JSONDecoder().decode(PublishedRelease.self, from: data)
            try Task.checkCancellation()
            guard let version = try release.update(for: installed) else {
                result = "You’re up to date."
                return
            }

            let alert = NSAlert()
            alert.messageText = "Jumpfinch \(version) is available"
            alert.informativeText = "You have \(installed). Review the changes and download the signed disk image on GitHub."
            alert.addButton(withTitle: "View release")
            alert.addButton(withTitle: "Later")
            result = alert.messageText
            if alert.runModal() == .alertFirstButtonReturn {
                let page = URL(string: "https://github.com/heydaytime/jumpfinch/releases/tag/v\(version)")!
                if !NSWorkspace.shared.open(page) { result = "Couldn’t open GitHub in your browser." }
            }
        } catch {
            if !Task.isCancelled { result = error.localizedDescription }
        }
    }
}

struct UpdateSettings: View {
    @Bindable private var updates = UpdateChecker.shared

    var body: some View {
        DetailRow("Check for updates weekly", "Ask GitHub about new releases. Downloads are always manual.") {
            Toggle("Check for updates weekly", isOn: $updates.automatic)
        }
        Divider()
        DetailRow("Software update", updates.result ?? "Check GitHub for the latest stable release.") {
            Button(updates.checking ? "Checking…" : "Check now") {
                Task { await updates.check() }
            }
            .disabled(updates.checking)
        }
    }
}
