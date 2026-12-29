#!/bin/bash
# Sign and notarize a disk image. Resuming reuses Apple's original submission.
# JUMPFINCH_IDENTITY='Developer ID Application: …' ./Scripts/release.sh --keychain-profile NAME
# ./Scripts/release.sh --resume --keychain-profile NAME
set -euo pipefail
cd "$(dirname "$0")/.."
stage=.release/distribution
image="$stage/Jumpfinch.dmg"
app="$stage/Jumpfinch/Jumpfinch.app"
mode=${1:-}
case "$mode" in
    --resume|--with-helper) shift ;;
esac
if (( $# == 0 )); then
    echo 'Usage: Scripts/release.sh [--with-helper | --resume] <notarytool credentials>' >&2
    echo 'Use --keychain-profile NAME or --key PATH --key-id ID [--issuer UUID].' >&2
    exit 2
fi

if [[ $mode == --resume ]]; then
    shasum -a 256 -c "$stage/submitted.sha256"
else
    if [[ $mode == --with-helper ]]; then
        ./build.sh --distribution --with-helper
    else
        ./build.sh --distribution
    fi
    shasum -a 256 "$image" > "$stage/submitted.sha256"
    xcrun notarytool submit "$image" "$@" --no-wait --output-format json > "$stage/submission.json"
fi
id=$(plutil -extract id raw "$stage/submission.json")
echo "Apple submission $id. To resume, run Scripts/release.sh --resume with the same credentials."
if ! xcrun notarytool wait "$id" "$@" --output-format json > "$stage/result.json" ||
   [[ $(plutil -extract status raw "$stage/result.json") != Accepted ]]; then
    cat "$stage/result.json" >&2
    echo "Check xcrun notarytool log $id with the same credentials." >&2
    exit 1
fi
# Keep the original submission intact so a failed validation can be retried.
cp "$image" "$stage/stapled.dmg"
xcrun stapler staple "$stage/stapled.dmg"
xcrun stapler validate "$stage/stapled.dmg"
hdiutil verify "$stage/stapled.dmg" -quiet
codesign --verify --strict "$stage/stapled.dmg"
spctl --assess --type open --context context:primary-signature --verbose "$stage/stapled.dmg"
codesign --verify --deep --strict "$app"
spctl --assess --type execute --verbose "$app"
mv "$stage/stapled.dmg" .release/Jumpfinch.dmg
(cd .release && shasum -a 256 Jumpfinch.dmg > SHA256SUMS && shasum -a 256 -c SHA256SUMS)
echo "Ready for distribution at .release/Jumpfinch.dmg and .release/SHA256SUMS"
