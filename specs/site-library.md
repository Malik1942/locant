# Locant site: 1.6.0 and the Library

**Status:** Written and built Dec 29, 2026, for 1.6.0. `specs/site-annotate.md` R244 and R248 left the ribbon and See what changed to
this release.
**Scope:** `site/index.html` and the date in `site/sitemap.xml`. No new picture.
**Out of scope:** the Try it demo, the film, the share image, the other pages.

**R286. The ribbon** names this version's news and links to `#library`:

> New in 1.6.0: the Library. Every version of what you point at. **See how ›**

**R287. The Library section,** `id="library"`, in the place of See what changed, since the Library replaced the window it showed. Laid
out as Annotate: the picture on one side, the words on the other; on a phone the heading and its line, the picture, then the three lines.

- **Heading:** The Library.
- **Lede:** Every version of what you point at in the apps you build.
- **Three short lines:** Point at it again after a change, and it joins the earlier versions. Compare any two, side by side, with a
  slider, or flipped. Export a comparison, or every version, as one PNG.
- **Quiet,** under Private by design, says "No Dock icon, except while the Library is open" (`specs/library.md` R199).

**R288. The picture.** Drawn in CSS with the page's tokens, light and dark, `role="img"` with a label that says what it shows. Not a
screenshot: the author's own captures stay out of the repo.

- An element's page in a window too narrow for the info column (`specs/library.md` R192): the Library and Export buttons, versions 1
  and 3 of a card side by side, the three ways to compare, and the strip with all three versions and their dates.
- Version 3 is the one chosen: its number and the two corners are in Locant Blue, `--locant` (`docs/brand.md`), and nothing else in
  the picture is blue. Version 1 is the one beside it: gray.
- The card is one drawing at two sizes, measured in parts of the picture's width. On a phone narrower than about 380 px the strip's
  dates leave out the clock.
- It does not move.

**Checked** Dec 29, 2026, in headless Chrome: 1440, 500, 390, and 320 px wide, light and dark. Nothing is cut off or wider than the page.
