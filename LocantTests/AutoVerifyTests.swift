import AppKit
import XCTest
@testable import Locant

final class AutoVerifyTests: XCTestCase {
    private func capture(mode: CaptureMode = .fix, bundleId: String = "com.inspireocean.app", createdAt: String = "2026-09-14T18:00:00+08:00",
                         element: ResolvedElement? = ResolvedElement(role: "button", rawRole: "AXButton", label: "Save", identifier: "save", identifierSource: .declared, value: nil, frame: Frame(x: 1, y: 2, w: 3, h: 4), path: []),
                         iterations: [Iteration] = []) -> Capture {
        var c = Capture(
            id: "20260914-180000-ab12", createdAt: createdAt, mode: mode,
            image: ImageInfo(path: "/tmp/locant-oryne-20260914-180000-ab12.png", widthPt: 10, heightPt: 10, scale: 2, crop: nil),
            source: SourceInfo(app: AppInfo(bundleId: bundleId, name: "Oryne"), window: nil, url: nil, simulator: nil, projectRoot: "/tmp/x", gitCommit: "abc123"),
            element: element, note: "round it"
        )
        c.iterations = iterations
        return c
    }

    private let now = ISO8601DateFormatter().date(from: "2026-09-14T20:00:00+08:00")!

    // 1
    func testOwnAppWithinADay() {
        XCTAssertTrue(AutoVerify.wants(capture(), activated: "com.inspireocean.app", now: now))
    }

    // 2
    func testOtherAppsAreIgnored() {
        XCTAssertFalse(AutoVerify.wants(capture(), activated: "com.apple.Safari", now: now))
        XCTAssertFalse(AutoVerify.wants(capture(mode: .reference), activated: "com.inspireocean.app", now: now))
    }

    // 3
    func testDrawnFrameAndNoElementAreIgnored() {
        XCTAssertFalse(AutoVerify.wants(capture(element: nil), activated: "com.inspireocean.app", now: now))
        let cluster = ResolvedElement(role: ElementResolver.clusterRole, rawRole: "", label: nil, identifier: nil, identifierSource: .unknown, value: nil, frame: Frame(x: 0, y: 0, w: 9, h: 9), path: [])
        XCTAssertFalse(AutoVerify.wants(capture(element: cluster), activated: "com.inspireocean.app", now: now))
        // specs/capture-shapes.md R135: a line of text read from the screen has no accessibility element to find again.
        let line = ResolvedElement(role: "staticText", rawRole: ElementResolver.textRawRole, label: "Weeknight noodles", identifier: nil,
                                   identifierSource: .unknown, value: nil, frame: Frame(x: 375, y: 558, w: 124, h: 16), path: [])
        XCTAssertFalse(AutoVerify.wants(capture(element: line), activated: "com.inspireocean.app", now: now))
        var text = line
        text.rawRole = "AXStaticText"
        XCTAssertTrue(AutoVerify.wants(capture(element: text), activated: "com.inspireocean.app", now: now))
    }

    // 4
    func testWatchEndsAfterADay() {
        XCTAssertTrue(AutoVerify.wants(capture(createdAt: "2026-09-13T20:00:01+08:00"), activated: "com.inspireocean.app", now: now))
        XCTAssertFalse(AutoVerify.wants(capture(createdAt: "2026-09-13T19:59:59+08:00"), activated: "com.inspireocean.app", now: now))
        XCTAssertFalse(AutoVerify.wants(capture(createdAt: "not a date"), activated: "com.inspireocean.app", now: now))
    }

    // 5: specs/library.md R206, R208: a new picture is compared with the latest version that was found by a handle, else
    // with the capture. An iteration without `match` came from the old rule, which let the nearest element stand in.
    func testComparesWithTheLatestVersionFoundByAHandle() {
        var c = capture()
        c.image.crop = Frame(x: -39, y: -38, w: 83, h: 84)
        XCTAssertEqual(AutoVerify.previousVersion(of: c), .init(path: "/tmp/locant-oryne-20260914-180000-ab12.png", crop: Frame(x: -39, y: -38, w: 83, h: 84), frame: Frame(x: 1, y: 2, w: 3, h: 4)))
        let old = Iteration(capturedAt: "2026-09-14T18:05:00+08:00", imagePath: "/tmp/after-1.png", gitBefore: "abc123", gitAfter: nil, diffStat: nil, files: [])
        XCTAssertEqual(AutoVerify.previousVersion(of: capture(iterations: [old])).path, "/tmp/locant-oryne-20260914-180000-ab12.png", "an old after is not a version")
        var found = old
        found.imagePath = "/tmp/after-2.png"
        found.match = .identifier
        found.frame = Frame(x: 5, y: 6, w: 7, h: 8)
        found.crop = Frame(x: -35, y: -34, w: 87, h: 88)
        XCTAssertEqual(AutoVerify.previousVersion(of: capture(iterations: [found, old])), .init(path: "/tmp/after-2.png", crop: Frame(x: -35, y: -34, w: 87, h: 88), frame: Frame(x: 5, y: 6, w: 7, h: 8)))
    }

    // MARK: The captures to look for (specs/library.md R203)

    private func entry(_ names: [String], minutesOld: Double) -> LifecycleEntry {
        LifecycleEntry(urls: names.map { URL(filePath: "/tmp/\($0)") }, modified: now.addingTimeInterval(-minutesOld * 60), pinned: false, resolved: false)
    }

    // 6: every capture of the last day is looked for, not only the newest. A set's extra crops ride in its entry.
    func testEverySidecarOfTheLastDayIsRead() {
        let single = entry(["locant-oryne-20260914-180000-ab12.png", "locant-oryne-20260914-180000-ab12.json"], minutesOld: 30)
        let set = entry(["locant-oryne-20260914-183000-cd34.png", "locant-oryne-20260914-183000-cd34.json", "locant-oryne-20260914-183000-cd34-2.png"], minutesOld: 10)
        let old = entry(["locant-oryne-20260912-180000-ef56.png", "locant-oryne-20260912-180000-ef56.json"], minutesOld: 25 * 60)
        XCTAssertEqual(AutoVerify.recentSidecars(among: [single, old, set], now: now).map(\.lastPathComponent),
                       ["locant-oryne-20260914-183000-cd34.json", "locant-oryne-20260914-180000-ab12.json"], "newest first; a day old is out")
    }

    // 7: an image with no sidecar is a Snap or an after-image, never a Point capture.
    func testImagesWithoutASidecarAreNotCaptures() {
        let snap = entry(["locant-snap-figma-20260914-190000-ef56.png"], minutesOld: 1)
        let after = entry(["locant-oryne-20260914-180000-ab12-after-1.png"], minutesOld: 2)
        XCTAssertEqual(AutoVerify.recentSidecars(among: [snap, after], now: now), [])
    }

    // 8: specs/library.md R203: a Shift set was one picture of several elements, so it is not looked for.
    func testASetIsNotLookedFor() {
        func target(_ id: String, imagePath: String? = nil) -> CaptureTarget {
            CaptureTarget(
                element: ResolvedElement(role: "button", rawRole: "AXButton", label: nil, identifier: id, identifierSource: .declared, value: nil, frame: Frame(x: 0, y: 0, w: 10, h: 10), path: []),
                app: AppInfo(bundleId: "com.inspireocean.app", name: "Oryne"), window: nil, url: nil, imagePath: imagePath
            )
        }
        var set = capture()
        set.targets = [target("save"), target("b")]
        XCTAssertFalse(AutoVerify.wants(set, activated: "com.inspireocean.app", now: now))
        set.targets = [target("save"), target("b", imagePath: "/tmp/x-2.png")]
        XCTAssertFalse(AutoVerify.wants(set, activated: "com.inspireocean.app", now: now), "with crops of their own too")
    }

    // 9: specs/capture-shapes.md R134: in Device Hub a capture commits the card as drawn, inside the padded frame
    // accessibility reports; the element found again is tightened by the same rule, so the two images show one outline.
    func testAnIterationOfATightenedCaptureTightensTheElementFoundAgain() {
        let screen = CGRect(x: 347.9, y: 137.5, width: 359.7, height: 780.9)
        let padded = CGRect(x: 362.2, y: 543.2, width: 331.1, height: 75.9)
        let drawn = CGRect(x: 363.4, y: 549.0, width: 329.5, height: 64.0)
        let tight = drawn.intersection(padded)
        func card(_ frame: CGRect) -> ResolvedElement {
            ResolvedElement(role: "button", rawRole: "AXButton", label: "Weeknight noodles, yesterday", identifier: nil,
                            identifierSource: .unknown, value: nil, frame: Frame(frame), path: [])
        }
        func inHub(_ element: ResolvedElement) -> Capture {
            var c = capture(element: element)
            c.source.simulator = SimulatorInfo(device: "iPhone 17", appBundleId: "com.inspireocean.app")
            return c
        }
        var asked: [CGRect] = []
        func ink(_ rect: CGRect) -> CGRect? {
            asked.append(rect)
            return drawn.offsetBy(dx: 0, dy: rect.minY - padded.minY)
        }
        XCTAssertEqual(AutoVerify.afterFrame(of: inHub(card(tight)), found: padded, screen: screen, ink: ink), tight)
        XCTAssertEqual(asked, [padded], "what is drawn is read inside the frame found again")
        let moved = padded.offsetBy(dx: 0, dy: 100)
        XCTAssertEqual(AutoVerify.afterFrame(of: inHub(card(tight)), found: moved, screen: screen, ink: ink), tight.offsetBy(dx: 0, dy: 100),
                       "moved: tightened where it is now")

        asked = []
        XCTAssertEqual(AutoVerify.afterFrame(of: inHub(card(padded)), found: padded, screen: screen, ink: ink), padded,
                       "a capture that committed the padded frame (clicked before the sample landed) is cropped around it")
        XCTAssertEqual(AutoVerify.afterFrame(of: inHub(card(tight)), found: padded, screen: nil, ink: ink), padded, "no simulated screen in the tree")
        XCTAssertEqual(AutoVerify.afterFrame(of: capture(element: card(tight)), found: padded, screen: screen, ink: ink), padded, "not a simulator")
        let small = CGRect(x: 606.5, y: 220.0, width: 39.4, height: 39.3)
        XCTAssertEqual(AutoVerify.afterFrame(of: inHub(card(small.insetBy(dx: 10, dy: 10))), found: small, screen: screen, ink: ink), small, "under 44 pt")
        XCTAssertEqual(asked, [], "none of these reads a pixel")
    }

    // 10: the after-image is cut from the crop just taken, pixel for pixel, and what is drawn is read from that crop.
    func testTheAfterImageIsCutFromTheCropJustTaken() throws {
        // 100×60 pt at 2x, at (500, 300) on screen: dark gray, with a light mark at 530,320 10×5 pt.
        let (width, height) = (200, 120)
        var bytes = [UInt8](repeating: 255, count: width * height * 4)
        for y in 0..<height {
            for x in 0..<width {
                let level: UInt8 = (60..<80).contains(x) && (40..<50).contains(y) ? 220 : 30
                bytes[(y * width + x) * 4] = level
                bytes[(y * width + x) * 4 + 1] = level
                bytes[(y * width + x) * 4 + 2] = level
            }
        }
        let provider = try XCTUnwrap(CGDataProvider(data: Data(bytes) as CFData))
        let image = try XCTUnwrap(CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                                          space: try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB)),
                                          bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                                          provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent))
        let rep = NSBitmapImageRep(cgImage: image)
        rep.size = NSSize(width: 100, height: 60)
        let taken = CroppedImage(png: try XCTUnwrap(rep.representation(using: .png, properties: [:])), widthPt: 100, heightPt: 60, scale: 2,
                                 crop: CGRect(x: 500, y: 300, width: 100, height: 60))

        let grid = try XCTUnwrap(taken.grid())
        XCTAssertEqual(grid.frame, taken.crop)
        XCTAssertEqual(grid.scale, 2)
        XCTAssertEqual(grid.edgeBounds(inside: taken.crop), CGRect(x: 529.5, y: 319.5, width: 11, height: 6), "the mark, one sample past it")

        let cut = try XCTUnwrap(taken.cut(to: CGRect(x: 520, y: 310, width: 40, height: 30)))
        XCTAssertEqual(cut.crop, CGRect(x: 520, y: 310, width: 40, height: 30))
        XCTAssertEqual(cut.widthPt, 40)
        XCTAssertEqual(cut.heightPt, 30)
        XCTAssertEqual(cut.scale, 2)
        let back = try XCTUnwrap(PixelGrid(image: try XCTUnwrap(ImageDiff.image(fromPNG: cut.png)), frame: cut.crop, scale: 2, generation: 0))
        XCTAssertEqual(back.width, 80)
        XCTAssertEqual(back.height, 60)
        for (x, y) in [(0, 0), (20, 20), (39, 29), (40, 30), (79, 59)] {
            XCTAssertEqual(back.color(x: x, y: y), grid.color(x: x + 40, y: y + 20), "sample \(x), \(y)")
        }
        XCTAssertEqual(back.color(x: 20, y: 20).r, 220, "inside the mark")

        XCTAssertEqual(taken.cut(to: CGRect(x: 580, y: 340, width: 50, height: 50))?.crop, CGRect(x: 580, y: 340, width: 20, height: 20), "cut to the crop")
        XCTAssertNil(taken.cut(to: CGRect(x: 0, y: 0, width: 10, height: 10)), "outside it")
    }

    // specs/first-run.md R143: the first iteration Locant ever keeps says what happened; the rest are counted.
    func testTheFirstIterationEverSaysWhatHappened() {
        let summary = "1 file changed, 2 insertions(+)"
        XCTAssertEqual(AutoVerify.iterationToast(index: 1, summary: summary, first: true),
                       "Your app changed; Locant captured it again · Show before & after in the menu bar")
        XCTAssertEqual(AutoVerify.iterationToast(index: 1, summary: summary, first: false), "After #1 · 1 file changed, 2 insertions(+)",
                       "another capture's first iteration, once the hint has been shown")
        XCTAssertEqual(AutoVerify.iterationToast(index: 2, summary: summary, first: false), "After #2 · 1 file changed, 2 insertions(+)")
    }

    // specs/library.md R203: one walk shows at most one toast, however many afters it saved.
    func testOneToastPerWalk() {
        let summary = "1 file changed, 2 insertions(+)"
        XCTAssertNil(AutoVerify.walkToast(saved: [], first: false))
        XCTAssertEqual(AutoVerify.walkToast(saved: [(2, summary)], first: false), "After #2 · 1 file changed, 2 insertions(+)")
        XCTAssertEqual(AutoVerify.walkToast(saved: [(1, summary), (3, "no changes")], first: false), "2 afters saved")
        XCTAssertEqual(AutoVerify.walkToast(saved: [(1, summary), (1, summary)], first: true),
                       "Your app changed; Locant captured it again · Show before & after in the menu bar")
    }
}
