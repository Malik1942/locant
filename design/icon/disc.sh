#!/bin/zsh
# Writes the disc's three flat layers into Locant/AppIcon.icon: light, dark, and one for the tinted and clear looks.
# Run it after a change to the disc, the glow or the background. Needs Xcode 27's Icon Composer.
#
# The disc was a glass layer, which each macOS lights in its own way, and macOS 27 puts a dark hairline around it.
# So this puts the glass back in a copy of the package, renders it as macOS 26 does, and keeps the picture.
set -euo pipefail
cd ${0:a:h}/../..
ictool="/Applications/Xcode.app/Contents/Applications/Icon Composer.app/Contents/Executables/ictool"
icon=Locant/AppIcon.icon
work=$(mktemp -d)
trap 'rm -rf $work' EXIT

cp -R $icon $work/glass.icon
cp -R $icon $work/bare.icon
python3 - $work <<'PY'
import json, sys

GLASS = {
    "name": "Disc",
    "layers": [{"glass": True, "image-name": "disc-light.png", "name": "disc", "opacity": 0.18}],
    "shadow": {"kind": "neutral", "opacity": 0.35},
    "translucency": {"enabled": True, "value": 0.9},
}
for package, disc in (("glass", [GLASS]), ("bare", [])):
    path = f"{sys.argv[1]}/{package}.icon/icon.json"
    icon = json.load(open(path))
    icon["groups"] = disc + [group for group in icon["groups"] if group["name"] != "Disc"]
    json.dump(icon, open(path, "w"))
PY

for package in glass bare; do
  for rendition in Default Dark ClearLight; do
    $ictool $work/$package.icon --export-image --output-file $work/$package-$rendition.png --platform macOS \
      --rendition $rendition --width 1024 --height 1024 --scale 1 --design-generation 26 >/dev/null
  done
done

swiftc -O design/icon/disc.swift -o $work/disc
$work/disc color $work/glass-Default.png $work/bare-Default.png $icon/Assets/disc-flat-light.png
$work/disc color $work/glass-Dark.png $work/bare-Dark.png $icon/Assets/disc-flat-dark.png
$work/disc white $work/glass-ClearLight.png $work/bare-ClearLight.png $icon/Assets/disc-flat-tinted.png
