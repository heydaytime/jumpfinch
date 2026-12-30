<h1 align="center">Jumpfinch</h1>
<p align="center">Give Mac windows their own shortcuts and remap keys across apps.</p>

<p align="center">
  <a href="https://github.com/heydaytime/jumpfinch/releases/latest/download/Jumpfinch.dmg"><strong>Download for Mac</strong></a>
  &nbsp; · &nbsp; <a href="https://jumpfinch.heydaytime.dev/#demo">Try the demo</a>
  &nbsp; · &nbsp; <a href="https://jumpfinch.heydaytime.dev/Jumpfinch.mp4">Watch the 32-second film</a>
  &nbsp; · &nbsp; <a href="https://github.com/heydaytime/jumpfinch/releases">Releases</a>
</p>

<a href="https://jumpfinch.heydaytime.dev/">
  <picture>
    <source media="(prefers-reduced-motion: reduce)" srcset="Website/social.png">
    <img width="1200" src="Website/screens/demo.webp" alt="Jumpfinch brings Notes and two different Safari windows forward as their shortcut keys light up.">
  </picture>
</a>

<p align="center">Apple silicon &nbsp; · &nbsp; macOS 15 or later &nbsp; · &nbsp; Free and open source under the <a href="LICENSE">MIT license</a></p>

Got one Safari window for a project, another for a trip and six more in the background? Give the first two different shortcuts. Jumpfinch brings the one you picked to the front and leaves the rest of your desktop alone.

**Nothing is assigned by default.** Choose your own shortcuts and [keymaps](#keymaps). You decide which apps can launch, whether windows resize and whether Jumpfinch opens at login. All the shortcuts pictured here are examples.

## Make your first jump

1. [Download the disk image](https://github.com/heydaytime/jumpfinch/releases/latest/download/Jumpfinch.dmg), open it and drag **Jumpfinch** to **Applications**. Launch the copy in Applications.
2. Choose **Add my first shortcut**. Pick a running app, browse Applications or drop an app in from Finder.
3. Under **Jump to window**, record a shortcut or click the keyboard icon to choose keys visually. Click **Save**.
4. Choose **Set up**. In **System Settings → Privacy & Security → Accessibility**, turn on Jumpfinch. If it's missing, drag the app from the floating guide into the list or click **+** to add it.
5. With your chosen app open, switch away and press your shortcut. The window comes forward at its current size.

Click the bird in the menu bar to return to **Settings**, jump without a keyboard shortcut or **Pause shortcuts**. Pausing releases the key combinations for other apps.

![Shortcuts settings with four example destinations and separate Jump back and Fill or restore controls](Website/screens/shortcuts.png)

## Two windows, one app

Add the same app twice under **Shortcuts**. Name the destinations **Project** and **Trip**, then give each a different shortcut.

1. Bring your project window forward. In the bird menu, choose **Assign Current Window → Project**.
2. Focus your travel window and choose **Assign Current Window → Trip**.
3. Try both shortcuts. You can also set a separate **Assign current window** shortcut for either destination to change the pin without opening the menu.

Each window can belong to one destination at a time. A pin lasts while the window and Jumpfinch stay open. Your app choices and shortcuts survive restarts. If a pinned window closes, Jumpfinch looks for another unassigned window of that app on the next jump.

| When you want to… | Use |
| --- | --- |
| Return to the last destination | **Shortcuts → Jump back** |
| Use the available space on the current display, then restore the previous size | **Shortcuts → Fill or restore** |
| Always expand one particular window on arrival | Enable **Fill screen** for that destination |
| Let a shortcut start a closed app | Enable **Open if closed** for that destination |
| Move settings to a second Mac | **General → Profile → Export**, then import the JSON on the other Mac. Imports start paused. |

## Keymaps

Remap keys across apps with the same [Mac download](https://github.com/heydaytime/jumpfinch/releases/latest/download/Jumpfinch.dmg). You can use keymaps even if you haven't set up a window shortcut.

1. Open **Settings → Keymaps** from the bird menu. Click the key you want to change on the diagram.
2. Choose a replacement, swap two keys or assign a custom combination. Click **Save**.
3. Turn on **Use keymaps**. If macOS asks for Accessibility, allow **Jumpfinch**. It's the same permission used for window shortcuts.

Keymaps start off. Jumpfinch remembers your choice when it reopens and applies edits as you save them. To go back to normal typing, choose **Turn off keymaps** from the bird menu or quit Jumpfinch.

**Apply to** defaults to **Built-in only**, including when upgrading from 0.1.1. Jumpfinch leaves external and unidentified input unchanged. To include USB, Bluetooth and other keyboards, choose **All keyboards**. On a desktop Mac, choose that option to use keymaps. This choice stays on this Mac. Importing a profile resets it to **Built-in only**.

This setting applies to keymaps. Window shortcuts still work from any keyboard. The diagram uses US key positions. [See how Secure Input and media keys work](SECURITY.md#keymaps).

<details>
<summary>See the visual keymap editor</summary>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="Website/screens/keyboard-dark.png">
  <img src="Website/screens/keyboard.png" alt="Keymaps set to Built-in only with two sample replacements">
</picture>

</details>

## Privacy and updates

Window shortcuts and keymaps share one Accessibility grant for Jumpfinch. Neither needs a separate helper, Input Monitoring or Screen Recording. Settings stay on your Mac. The app has no accounts, analytics or subscriptions. The [website](https://jumpfinch.heydaytime.dev/#privacy) uses cookieless Cloudflare Web Analytics for traffic and page performance.

Choose **General → Check now** for updates or opt in to weekly checks. When a new version is available, **View release** opens its GitHub page. You decide when to download and install it.

## Troubleshooting

- **A shortcut does nothing.** Check that shortcuts are active, Accessibility is enabled for the installed app and the destination app is open. If macOS reports a conflict, try a different key combination.
- **A window won't move.** Try a regular document window. Some apps limit Accessibility support. Native full-screen windows keep their size. Jumpfinch works with browser windows and leaves individual tabs alone.
- **You want to uninstall.** Turn off **Open at login**, quit Jumpfinch and move it to the Trash. Remove its Accessibility grant in System Settings. To erase saved destinations and keymaps too, delete `~/Library/Application Support/Jumpfinch`.

## Build and contribute

Use a Mac with Swift 6.2 or later and the macOS 15 SDK or newer.

```sh
git clone https://github.com/heydaytime/jumpfinch.git
cd jumpfinch
./build.sh
```

The script runs the tests and creates a local app and disk image in `.release/`. It leaves installed applications and login items alone. See [Contributing](CONTRIBUTING.md) for development and screenshot instructions.

[Report a bug](https://github.com/heydaytime/jumpfinch/issues/new/choose) · [Report a security issue privately](SECURITY.md#reporting) · [Changelog](CHANGELOG.md)

## License and origins

Jumpfinch began as a fork of [Nikita Bobko’s AeroSpace](https://github.com/nikitabobko/AeroSpace). It runs on its own.

[MIT license](LICENSE) · [Upstream notice](THIRD_PARTY_NOTICES.md)
