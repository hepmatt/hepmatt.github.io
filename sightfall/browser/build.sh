#!/bin/bash
# Builds the demo that people play on the website, from the game as it is now.
#   bash browser/build.sh [GODOT] [OUT]
# GODOT is the Godot 4.8 program (its web export templates must be installed),
# OUT the folder it goes to, sightfall/play unless you say otherwise.
#
# The demo is the game itself, cut down to a small download: the bedroom, one
# performer, the starter songs, and two of the five touches of the piano. What
# is different in a browser hangs on App.in_browser in the scripts.
set -e
here=$(cd "$(dirname "$0")/.." && pwd)
godot=${1:-godot}
out=${2:-$here/play}
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
cd "$here"
tar -c --exclude=./build --exclude=./dev --exclude=./docs --exclude=./play --exclude=./.godot --exclude=./tests --exclude=./.git . | tar -x -C "$work"
cd "$work"

# --- What it leaves out
keep() { # folder, pattern of the names to keep
  find "$1" -type f | grep -vE "/($2)(\.import)?$" | xargs -r -d '\n' rm
}
keep art/places 'bedroom.*'
keep art/play '(plastio|bench).*'
keep art/look 'woman\.scn|woman_(skin|tee|jeans|sneakers)(_.*)?\.(res|png)|(woman_)?hair_ponytail01\.(res|png)'
keep sounds/crowd 'chat_.*'
keep sounds/piano "($(seq -s'|' 36 3 87))_(1|3|r)\.res"

# --- Pictures as small files instead of small in memory
find art -name '*.import' | xargs sed -i 's|^compress/mode=2|compress/mode=1|; s|^compress/lossy_quality=.*|compress/lossy_quality=0.88|'

"$godot" --headless --path . --import > import.log 2>&1 || true
mkdir -p "$work/site" browser_shell
cp "$here/browser/shell.html" browser_shell/
sed -i 's|^html/custom_html_shell=.*|html/custom_html_shell="res://browser_shell/shell.html"|' export_presets.cfg
"$godot" --headless --path . --export-release "Web demo" "$work/site/index.html" > export.log 2>&1 || { cat export.log; exit 1; }
grep -E "SCRIPT ERROR|Parse Error" import.log export.log && exit 1
version=$(grep -m1 -oE '^## [0-9.]+' "$here/CHANGELOG.md" | cut -c4-)
size=$(( $(cat site/index.pck site/index.wasm | gzip -c | wc -c) / 1000000 ))
sed -i "s/\$VERSION/$version/; s/\$SIZE/$size/" site/index.html
mkdir -p "$out"
rm -f "$out"/index.*
cp "$work"/site/* "$out"/
cp "$here"/browser/{manifest.webmanifest,icon-*.png} "$out"/
touch "$out/.gdignore"
du -ch "$out"/* | tail -20
