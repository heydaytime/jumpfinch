# Jumpfinch

## Merge and deployment

For work the maintainer assigns to an agent, carry the change through merge and
production deployment without asking for separate approval. Honor any explicit
request to stop at a plan, preview or review. This authorization applies to the
assigned work only.

- Work on a branch and open a pull request. Run `swift test` locally on macOS.
  Verify the changed behavior and resolve any failing checks. Squash-merge the
  tested revision, then delete the branch. Do not wait for additional review.
- Release from clean, up-to-date `main`. For app changes, increment the version
  and build number in `resources/Info.plist` and update `CHANGELOG.md`. Use
  `Scripts/release.sh` for Developer ID signing, notarization and verification.
  Tag the release as `v<version>` and publish `Jumpfinch.dmg` and `SHA256SUMS`
  as the latest GitHub release. Verify the public download against the checksum.
- For website changes, stage the approved film with `Scripts/site.sh`, verify
  the static site locally and deploy with Wrangler using `wrangler.jsonc`.
  Verify the changed assets and download link on https://jumpfinch.heydaytime.dev.
- Keep credentials and machine-specific settings outside the repository.
  Report the merge, deployed version, verification results and any untested cases.
