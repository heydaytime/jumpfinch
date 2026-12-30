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

Jumpfinch registers your chosen global combinations with macOS. The shortcut recorder listens to events sent to Jumpfinch while recording.

Settings live on your Mac. The profile at `~/Library/Application Support/Jumpfinch/Profile.json` and exported copies contain application identifiers, destination names, shortcuts and key assignments. Check them for personal information before sharing. Importing a profile pauses shortcuts and turns off keymaps so you can review both before using them.

## Keymaps

**Use keymaps** is off by default. When you turn it on, Jumpfinch uses the same Accessibility grant as window shortcuts. Jumpfinch processes keymaps in the app. It installs no privileged helper and needs neither Input Monitoring nor Screen Recording.

Jumpfinch uses a macOS session event tap to process keyboard events across apps. It checks key codes and modifiers on your Mac and changes events that match your mappings. It does not save your typing or send it over the network.

- **Built-in only** is the default. Before changing an event, Jumpfinch checks that macOS identifies its originating device as a built-in keyboard. The sender lookup uses two undocumented system functions, `CGEventCopyIOHIDEvent` and `IOHIDEventGetSenderID`. If they are unavailable, this mode cannot start. Missing sender information or an unverified device leaves that event unchanged. This can include repeat events and input from other remappers.
- **All keyboards** applies keymaps to the whole session, including external keyboards, virtual devices and events without a device ID. Choose it explicitly on each Mac. The preference is excluded from exports and resets to **Built-in only** on import. The choice does not limit global window shortcuts.
- **Key positions.** The diagram labels physical positions using a US keyboard layout. A media key can be mapped as an F-key only when macOS sends it as one.
- **Secure Input.** When an app enables Secure Input, macOS can bypass remapping. A key may produce its usual result in a password field.
- **Stop remapping.** Choose **Turn off keymaps** in the bird menu. **Pause shortcuts** affects window shortcuts only. Quitting Jumpfinch also stops remapping. When you reopen the app, it remembers the **Use keymaps** setting.
