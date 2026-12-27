# Locant icon

The shipped icon is `Locant/AppIcon.icon` (Icon Composer package). macOS 26 and later draw it live, and Xcode renders the
macOS 15 images from it too: the `AppIcon.appiconset` PNGs are not in the built app (checked in 1.5.0, Dec 27, 2026).
This folder holds the tools that regenerate it.

- `layers.swift` draws the flat 1024 pt layers: the disc shape and the two brackets.
  Args: output dir, then `disc,rect,stroke,arm` fractions. Shipped values: `0.616,1.10,0.016,0.17`.
- `disc.sh` turns the disc shape, `disc-light.png`, into the three layers the package shows: `disc-flat-light.png`,
  `disc-flat-dark.png`, and `disc-flat-tinted.png` for the tinted and clear looks. It renders the disc as macOS 26 glass
  and keeps what the glass adds, through `disc.swift`. Run it after a change to the disc, the glow or the background.
- `glow.swift` draws the soft center light. `tint.swift` recolors the disc.
- `sheet.swift`, `compare.swift`, `icns.swift` build contact sheets for review.
- Render any package through Apple's engine (same one macOS 26 uses):
  `"/Applications/Xcode.app/Contents/Applications/Icon Composer.app/Contents/Executables/ictool" Locant/AppIcon.icon --export-image --output-file out.png --platform macOS --rendition Default --width 1024 --height 1024 --scale 1`
  Renditions: `Default`, `Dark`, `TintedLight`, `TintedDark`, `ClearLight`, `ClearDark`.
- `export.sh` writes every flat copy of the icon: `renders/`, the site's, and the plugin's logo.
  It joins two renders through `compose.swift`: the disc from `--design-generation 26`, and the outer rim with
  generation 27's thin line, lit from the top left like the disc. The icon inside `site/assets/og.jpg` and
  `design/social/github-preview.png` is placed by hand.
- `renders/` holds the current icon at 1024 and 512, light and dark, for the site and the README.

Decisions (Sep 13, 2026): glass disc at 18 percent opacity, glow at 10, brackets at 55 percent label color with a
10 percent gap to the disc. No dot, no element, no overlap, no color: every added element read as noise.

Decision (Dec 27, 2026): the flat copies keep the macOS 26 disc; the wide, soft rim of that generation goes, because at
the corners it read as rough. Tried and set aside: generation 27 whole (its disc has a dark hairline), and generation 27's
rim lit from straight above (it does not match the disc's light). On the site the shadow is a `drop-shadow` filter, which
follows the icon's shape: a `box-shadow` on a rounded rectangle left white slivers at the corners.

Decision (Dec 27, 2026): the app icon's disc is a picture of the macOS 26 glass, not a glass layer. macOS 27 lights glass
in its own way and put a dark hairline around the disc. The cost, accepted: the disc no longer follows a new macOS, or the
light of the one it runs on. The outer rim is still the system's, on every version.
