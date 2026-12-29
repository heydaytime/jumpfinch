#!/bin/bash
# Package only. No installation, helper registration or permission changes.
set -euo pipefail
cd "$(dirname "$0")"
identity=${JUMPFINCH_IDENTITY:--}
root=.release
timestamp=--timestamp=none
helper=false
if [[ ${1:-} == --distribution ]]; then
    shift
    if [[ "$identity" == - ]]; then
        echo 'Set JUMPFINCH_IDENTITY to a Developer ID Application signing identity.' >&2
        exit 2
    fi
    root=.release/distribution
    timestamp=--timestamp
    if [[ ${1:-} == --with-helper ]]; then helper=true; shift; fi
elif [[ "$identity" != - ]]; then
    helper=true
fi
if (( $# )); then echo 'Usage: ./build.sh [--distribution [--with-helper]]' >&2; exit 2; fi

swift test
swift build -c release -Xswiftc -gnone -Xswiftc -file-prefix-map -Xswiftc "$PWD=."
bin=$(swift build -c release --show-bin-path)
output="$root/Jumpfinch"
app="$output/Jumpfinch.app"
contents="$app/Contents"
image="$root/Jumpfinch.dmg"
rm -rf "$output"
mkdir -p "$contents"/{MacOS,Resources}
cp resources/Info.plist "$contents/"
cp resources/AppIcon.icns resources/Finch.png LICENSE THIRD_PARTY_NOTICES.md "$contents/Resources/"
cp "$bin/Jumpfinch" "$contents/MacOS/"
sign=(--force --options runtime "$timestamp" --sign "$identity")
if $helper; then
    mkdir -p "$contents/Library/LaunchDaemons"
    cp resources/dev.heydaytime.jumpfinch-keyboardd.plist "$contents/Library/LaunchDaemons/"
    cp "$bin/jumpfinch-keyboardd" "$contents/MacOS/"
    codesign "${sign[@]}" --identifier dev.heydaytime.jumpfinch-keyboardd "$contents/MacOS/jumpfinch-keyboardd"
else
    echo 'Building without the optional privileged keyboard helper.'
fi
codesign "${sign[@]}" --entitlements resources/Jumpfinch.entitlements "$app"
codesign --verify --deep --strict "$app"
if [[ $timestamp == --timestamp ]]; then
    info=$(codesign --display --verbose=4 "$app" 2>&1)
    if ! grep -q '^Authority=Developer ID Application:' <<<"$info" || ! grep -q '^Timestamp=' <<<"$info"; then
        echo 'Expected a timestamped Developer ID Application signature.' >&2
        exit 1
    fi
    lipo -verify_arch arm64 "$contents/MacOS/Jumpfinch"
fi
ln -s /Applications "$output/Applications"
hdiutil create -quiet -ov -format UDZO -volname Jumpfinch -srcfolder "$output" "$image"
if [[ "$identity" != - ]]; then
    codesign --force "$timestamp" --sign "$identity" "$image"
    codesign --verify --strict "$image"
fi
hdiutil verify "$image" -quiet
echo "Built $app and $image"
