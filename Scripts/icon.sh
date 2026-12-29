#!/bin/bash
# Regenerate the committed icon set with librsvg, ImageMagick and iconutil.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
art=$(mktemp -d .build/icon.XXXXXXXX)
trap 'rm -rf "$art"' EXIT
mkdir "$art/AppIcon.iconset"
rsvg-convert -w 1024 -h 1024 Website/finch.svg -o resources/Finch.png
cat >"$art/tile.svg" <<'SVG'
<svg width="1024" height="1024" xmlns="http://www.w3.org/2000/svg">
 <defs>
  <linearGradient id="ivory" x2="0" y2="1">
   <stop stop-color="#fffef9"/><stop offset="1" stop-color="#ffe8c6"/>
  </linearGradient>
  <linearGradient id="rim" x2="0" y2="1">
   <stop stop-color="#fff6db"/><stop offset="1" stop-color="#d1ad86"/>
  </linearGradient>
 </defs>
 <rect x="101" y="101" width="822" height="822" rx="185" fill="url(#rim)"/>
 <rect x="110" y="102" width="804" height="777" rx="178" fill="url(#ivory)" stroke="#fffbf2" stroke-width="7"/>
 <path d="M237 259h55l84 114h65m-74-114h74" stroke="#ad8052" stroke-width="27" stroke-linejoin="round" fill="none"/>
 <ellipse cx="562" cy="767" rx="160" ry="12" fill="#d4a472" opacity=".35"/>
</svg>
SVG
rsvg-convert "$art/tile.svg" -o "$art/tile.png"
magick "$art/tile.png" \( +clone -background '#312317' -shadow 28x17+0+12 \) +swap -background none -layers merge +repage -gravity center -extent 1024x1024 \( resources/Finch.png -resize 620x620 \) -geometry +16+18 -composite "$art/master.png"
for size in 16 32 128 256 512; do
    for scale in 1 2; do
        suffix=""
        if [ "$scale" = 2 ]; then suffix="@2x"; fi
        magick "$art/master.png" -resize "$((size * scale))x$((size * scale))" "$art/AppIcon.iconset/icon_${size}x${size}$suffix.png"
    done
done
iconutil -c icns "$art/AppIcon.iconset" -o resources/AppIcon.icns
