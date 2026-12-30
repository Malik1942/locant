#!/bin/zsh
# Renders Locant/AppIcon.icon and writes the flat copies of it the site, the README and the plugin show. The app itself
# uses the package, not these. Needs Xcode 27's Icon Composer.
# The disc is design generation 26 (macOS 26); the outer rim is generation 27's thin line, lit from the top left like the
# disc. compose.swift says how.
# Not covered: the icon inside site/assets/og.jpg and design/social/github-preview.png.
set -euo pipefail
cd ${0:a:h}/../..
ictool="/Applications/Xcode.app/Contents/Applications/Icon Composer.app/Contents/Executables/ictool"
work=$(mktemp -d)
trap 'rm -rf $work' EXIT

for rendition in Default Dark; do
  for generation in 26 27; do
    $ictool Locant/AppIcon.icon --export-image --output-file $work/$rendition-$generation.png --platform macOS \
      --rendition $rendition --width 1024 --height 1024 --scale 1 --design-generation $generation >/dev/null
  done
done

swiftc -O design/icon/compose.swift -o $work/compose

renders=design/icon/renders
site=site/assets
$work/compose $work/Default-26.png $work/Default-27.png \
  1024=$renders/icon-light-1024.png 512=$renders/icon-light-512.png 256=$site/icon-light-256.png \
  180=$site/apple-touch-icon.png 64=$site/favicon-64.png 32=$site/favicon-32.png
$work/compose $work/Dark-26.png $work/Dark-27.png \
  1024=$renders/icon-dark-1024.png 512=$renders/icon-dark-512.png 256=$site/icon-dark-256.png

cp $renders/icon-light-512.png $site/icon-light.png
cp $renders/icon-dark-512.png $site/icon-dark.png
cp $renders/icon-dark-512.png plugins/locant/assets/logo.png
