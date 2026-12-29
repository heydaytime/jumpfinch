# Contributing to Jumpfinch

A useful bug report describes the window you expected to reach, what happened instead and the smallest set of steps that reproduces it. Include your macOS and Jumpfinch versions. Use the [issue forms](https://github.com/heydaytime/jumpfinch/issues/new/choose) for bugs and ideas, and [report security issues privately](SECURITY.md#reporting).

## Build on a Mac

Use Swift 6.2 or later with the macOS 15 SDK or newer. There are no third-party Swift packages. From the repository root, run the tests or create the full app bundle.

```sh
swift test
./build.sh
```

The build script runs the tests, builds the app and creates `.release/Jumpfinch.dmg`. It leaves installed apps, services and login items alone. The default local build uses an ad hoc signature and omits the privileged keyboard helper.

| Directory | What belongs here |
| --- | --- |
| [JumpfinchCore](Sources/JumpfinchCore) | Window ownership, geometry, shortcuts, Accessibility, keyboard behavior and helper communication |
| [Jumpfinch](Sources/Jumpfinch) | Menu bar app, settings, permissions guide, updates and profile management |
| [jumpfinch-keyboardd](Sources/jumpfinch-keyboardd) | Entry point for the experimental keyboard service |
| [Tests](Tests) | Swift Testing suites and screenshot fixtures |
| [Website](Website) | Static HTML, CSS, JavaScript and artwork |

## Interface and website

Render the settings screens using sample data, without registering shortcuts or requesting Accessibility.

```sh
JUMPFINCH_PREVIEW_DIR="$PWD/.review/screens" swift test --filter previewImages
```

Open `Website/index.html` directly to try the demo. To include the film, supply a local copy and open `.review/site/index.html`.

```sh
Scripts/site.sh /path/to/Jumpfinch.mp4
```

The site needs no server. The download and source links point to GitHub. Check the demo at phone and desktop sizes, with and without Reduce Motion. Test changing keys, duplicate shortcuts, the pause controls, the settings gallery and keyboard navigation.

[Scripts/icon.sh](Scripts/icon.sh) regenerates the app icon from the finch artwork using librsvg, ImageMagick and iconutil. Ordinary builds use the committed assets.

## Before opening a pull request

- Keep new profiles empty. Window actions should work independently of keyboard remapping.
- Cover changed behavior with deterministic tests. Use fictional profiles and offline fixtures. Run `swift test`.
- Include screenshots for visible changes in light and dark appearances. Remove account names, paths and personal data from screenshots and logs.
- Explain what you tested and what still needs a real Mac. Use temporary windows and dedicated shortcuts for integration checks.

## Signing and the experimental helper

Read [Permissions and security](SECURITY.md#experimental-keyboard-helper) before evaluating the helper. For a local signed build that bundles it, set `JUMPFINCH_IDENTITY` to your Apple signing identity when running `./build.sh`. The helper and app must use the same certificate. Keep signing material outside the repository.

Maintainers use [Scripts/release.sh](Scripts/release.sh) for Developer ID signing, notarization, stapling, verification and checksums. The standard distribution build excludes the helper. Verify installation, Accessibility setup, upgrades and removal on a clean Mac before publishing a release.
