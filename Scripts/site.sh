#!/bin/bash
# Publish only the site files and the approved, self-hosted film.
set -euo pipefail
if [[ $# != 1 || ! -s "$1" ]]; then echo 'Expected the web MP4 path.' >&2; exit 2; fi
film=$(cd "$(dirname "$1")" && pwd)/$(basename "$1")
cd "$(dirname "$0")/.."
mkdir -p .review
stage=$(mktemp -d .review/site.XXXXXXXX)
trap 'rm -rf "$stage"' EXIT
mkdir "$stage/screens"
cp Website/{_headers,index.html,style.css,demo.js,llms.txt,robots.txt,sitemap.xml,*.svg,social.png} "$stage/"
cp Website/screens/*.png "$stage/screens/"
for guide in mac-window-shortcuts remap-mac-keys; do
  mkdir "$stage/$guide"
  cp "Website/$guide/index.html" "$stage/$guide/"
done
cp "$film" "$stage/Jumpfinch.mp4"
rm -rf .review/site
mv "$stage" .review/site
echo "Website ready in .review/site/"
