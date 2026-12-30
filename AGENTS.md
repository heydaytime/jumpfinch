# Jumpfinch

- For work the maintainer assigns, merge and deploy without asking again, unless they ask you to stop earlier.
- Work on a branch and open a pull request. `swift test` must pass on macOS. Squash-merge it yourself.
- App release, from clean `main`: bump the version and build in `resources/Info.plist`, update `CHANGELOG.md`, run
  `Scripts/release.sh`, tag `v<version>`, and publish `Jumpfinch.dmg` and `SHA256SUMS` as the latest GitHub release.
- Website: `Scripts/site.sh`, then deploy with Wrangler to https://jumpfinch.heydaytime.dev.
- Keep credentials and machine-specific settings outside the repository.
