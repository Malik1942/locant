#!/bin/zsh
# Draws the Library in every state, light and dark, from real captures, without opening Locant or changing a capture.
# The pictures show what is in the captures: keep them out of the repo.
#   scripts/draw-library.sh <out folder> [captures folder, ~/Pictures/Locant by default]
set -euo pipefail
cd "$(dirname "$0")/.."
OUT=${1:?usage: scripts/draw-library.sh <out folder> [captures folder]}
CAPTURES=${2:-$HOME/Pictures/Locant}
mkdir -p "$OUT"
OUT=$(cd "$OUT" && pwd)
# macOS clears its own temporary folder.
WORK=$(mktemp -d)
mkdir "$WORK/none"
# The app's own code, with the drawing as the entry point instead of the app's.
sed 's/^@main$//' Locant/App/LocantApp.swift > "$WORK/App.swift"
find Locant -name '*.swift' ! -name LocantApp.swift -print0 | xargs -0 swiftc -swift-version 6 -Onone -wmo -suppress-warnings \
  -module-name Locant -target "$(uname -m)-apple-macos15.0" -o "$WORK/draw" "$WORK/App.swift" scripts/draw-library.swift
"$WORK/draw" light "$OUT" "$CAPTURES" "$WORK/none" &
"$WORK/draw" dark "$OUT" "$CAPTURES" "$WORK/none" &
wait
print "$(ls "$OUT" | grep -c '\.png$') pictures in $OUT"
