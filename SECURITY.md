# Permissions and security

## Reporting

[Report a vulnerability privately on GitHub](https://github.com/heydaytime/jumpfinch/security/advisories/new). Include your Jumpfinch version, macOS version, whether you built from source, the impact and steps to reproduce with fictional app names. Keep vulnerabilities out of public issues. Never share passwords, keyboard traces, personal profiles, signing credentials or unredacted logs.

## Download and updates

Download the disk image from [Jumpfinch releases](https://github.com/heydaytime/jumpfinch/releases). Each release includes a SHA-256 checksum. If you save both files in the same directory, you can check that the disk image matches it.

```sh
shasum -a 256 -c SHA256SUMS
```

Update checks are off by default. **General → Check now** and optional weekly checks request the latest public release metadata from GitHub. GitHub receives the network request, including your IP address. Jumpfinch compares version numbers locally and offers to open the release page in your browser. It never installs an update on its own.

## Window control and local data

macOS Accessibility grants broad control over other apps. Jumpfinch uses it to observe window creation and focus, bring a window forward and change its frame when requested. To revoke access, turn off Jumpfinch in **System Settings → Privacy & Security → Accessibility**.

The Mac download registers your chosen global combinations with macOS. The shortcut recorder listens to events sent to Jumpfinch while recording. Window shortcuts require neither Screen Recording nor Input Monitoring.

Settings live on your Mac. The profile at `~/Library/Application Support/Jumpfinch/Profile.json` and exported copies contain application identifiers, destination names, shortcuts and key assignments. Check them for personal information before sharing. Importing a profile pauses shortcuts so you can review them before resuming.

## Experimental keyboard helper

**The standard disk image omits the privileged helper.** The Keymaps editor can design and export mappings without activating them.

A separate source build can bundle a privileged LaunchDaemon. Enabling it requires Accessibility, administrator approval and Input Monitoring for the helper. During an active session it takes exclusive control of the built-in keyboard and sends raw key events over a local Unix socket to the app, including typing in password fields. The app posts transformed events. The helper checks the connecting process's audit token, signing certificate, bundle identifier and active console user.

Evaluate this feature on a dedicated test Mac with an external keyboard available. Use synthetic data and avoid real passwords. Check consent, disconnects, alternate layouts, secure input, user switching, lock and unlock, sleep, crash recovery, upgrades and removal before relying on it.

- **Stop remapping.** Choose **Turn off keymaps** in the menu bar or quit the app. Pausing window shortcuts is a separate control.
- **Recover from a stalled session.** The helper releases the keyboard on disconnect or after missed heartbeats. A separate watchdog handles a stalled helper. Use an external keyboard or pointer if typing fails.
- **Remove the service.** In the build with the helper, choose **Keymaps → Remove helper** before moving or deleting Jumpfinch. Revoke the helper’s Input Monitoring permission in System Settings. Turning off keymaps alone can leave the service registered.
