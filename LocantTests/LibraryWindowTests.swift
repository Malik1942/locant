import SwiftUI
import XCTest
@testable import Locant

/// specs/library.md R199, R254: how the Library window comes forward. R255: what sets its size. R257: how its pictures decode.
final class LibraryWindowTests: XCTestCase {
    /// R263: a picture hears of the pointer only when it comes onto that picture or leaves it. When one value for the whole
    /// list said where it was, every picture was redrawn each time, and scrolling fell to 30 frames a second (Dec 27, 2026).
    @MainActor
    func testThePointerTellsOnlyThePictureItComesOntoAndTheOneItLeaves() {
        let pointer = ListPointer()
        func watch() -> Told {
            let told = Told()
            for version in ["a", "b", "c"] {
                withObservationTracking { _ = pointer.isOn(version) } onChange: { told.versions.insert(version) }
            }
            return told
        }
        var told = watch()
        pointer.enter("a")
        XCTAssertEqual(told.versions, ["a"])
        XCTAssertTrue(pointer.isOn("a"))
        // Onto the next one: SwiftUI may tell it before the one left behind.
        told = watch()
        pointer.enter("b")
        pointer.leave("a")
        XCTAssertEqual(told.versions, ["a", "b"])
        XCTAssertFalse(pointer.isOn("a"))
        XCTAssertTrue(pointer.isOn("b"))
        told = watch()
        pointer.leave("b")
        XCTAssertEqual(told.versions, ["b"])
        XCTAssertFalse(pointer.isOn("b"))
    }

    private final class Told: @unchecked Sendable { var versions: Set<String> = [] }

    /// R257: the first screen's pictures decode together, up to four at once and no more. One at a time, its 31 pictures
    /// took about 0.3 s (Dec 22, 2026).
    func testPicturesDecodeFourAtOnceAndNoMore() async {
        let gauge = Gauge()
        let pictures = LibraryPictures { _ in gauge.decode() }
        await withTaskGroup(of: Void.self) { group in
            for i in 0..<12 { group.addTask { _ = await pictures.thumbnail("/pictures/\(i).png") } }
        }
        XCTAssertEqual(gauge.decoded, 12)
        XCTAssertEqual(gauge.most, LibraryPictures.together)
    }

    /// R257: a picture asked for twice at once decodes once, and asking again once it is kept opens no file.
    func testAPictureAskedForTwiceDecodesOnce() async {
        let gauge = Gauge()
        let pictures = LibraryPictures { _ in gauge.decode() }
        async let first = pictures.thumbnail("/pictures/a.png")
        async let second = pictures.thumbnail("/pictures/a.png")
        let both = await (first, second)
        XCTAssertNotNil(both.0)
        XCTAssertNotNil(both.1)
        let kept = await pictures.thumbnail("/pictures/a.png")
        XCTAssertNotNil(kept)
        XCTAssertEqual(gauge.decoded, 1)
    }

    /// R257: the decode keeps the file's full size and makes the picture at most 720 pixels on its longer side.
    func testTheDecodeKeepsTheFullSizeAndMakesThePictureSmall() throws {
        let file = FileManager.default.temporaryDirectory.appending(path: "LocantPicture-\(UUID().uuidString).png")
        defer { try? FileManager.default.removeItem(at: file) }
        let context = try XCTUnwrap(CGContext(data: nil, width: 1000, height: 500, bitsPerComponent: 8, bytesPerRow: 0,
                                              space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        let destination = try XCTUnwrap(CGImageDestinationCreateWithURL(file as CFURL, "public.png" as CFString, 1, nil))
        CGImageDestinationAddImage(destination, try XCTUnwrap(context.makeImage()), nil)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
        let small = try XCTUnwrap(LibraryPictures.decode(file.path))
        XCTAssertEqual(small.pixels, CGSize(width: 1000, height: 500))
        XCTAssertEqual(small.picture.image.width, 720)
        XCTAssertEqual(small.picture.image.height, 360)
    }

    func testAClickInTheMenuActivatesLocantAtOnceAndOnlyAnActiveLocantTakesTheDockStep() {
        // A click in the menu bar menu: Locant is an accessory app and not active.
        XCTAssertEqual(LibraryWindow.activation(regular: false, active: false), .now)
        // A reopen, or a click in Help or Settings: Locant is active as the policy changes, and the menus need the Dock step.
        XCTAssertEqual(LibraryWindow.activation(regular: false, active: true), .dockFirst)
        // The window is open already, or the policy is regular for another reason: no change of policy, no Dock step.
        XCTAssertEqual(LibraryWindow.activation(regular: true, active: false), .now)
        XCTAssertEqual(LibraryWindow.activation(regular: true, active: true), .now)
    }

    /// R255: the hosting view measures nothing for the window's size; two fixed constraints below the title bar row keep the
    /// minimum. (With no sizing options the hosting view sets the window's contentMinSize to zero once shown, so that cannot.)
    @MainActor
    func testTheHostingViewMeasuresNothingAndFixedConstraintsKeepTheMinimum() throws {
        let model = LibraryModel(folder: { FileManager.default.temporaryDirectory.appending(path: UUID().uuidString) })
        let window = LibraryWindow.makeWindow(LibraryRoot(model: model, point: {}))
        let hosting = try XCTUnwrap(window.contentView as? NSHostingView<LibraryRoot>)
        XCTAssertEqual(hosting.sizingOptions, [])
        let minimum = hosting.constraints.filter {
            ($0.firstItem as? NSLayoutGuide) === hosting.safeAreaLayoutGuide && $0.relation == .greaterThanOrEqual && $0.isActive
        }
        XCTAssertEqual(minimum.first { $0.firstAttribute == .width }?.constant, LibraryTokens.windowMinimum.width)
        XCTAssertEqual(minimum.first { $0.firstAttribute == .height }?.constant, LibraryTokens.windowMinimum.height)
    }

    /// R192: the element page opens in the mode it was left in, also after Locant quits.
    @MainActor
    func testTheModeIsKept() throws {
        let name = "library-mode-\(UUID().uuidString)", defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        func model() -> LibraryModel { LibraryModel(folder: { URL(filePath: "/nowhere") }, defaults: defaults) }
        XCTAssertEqual(model().mode, .sideBySide)
        model().mode = .slide
        XCTAssertEqual(model().mode, .slide)
        defaults.set("Overlay", forKey: LibraryModel.modeKey)
        XCTAssertEqual(model().mode, .sideBySide, "a mode this version does not have")
    }

    /// R196.4: the two controls that hold a choice stand out from the ground, and the choice from the control. As glass
    /// they were 1.03 to 1 on the light ground: three loose words.
    @MainActor
    func testAControlWithAChoiceStandsOutFromTheGround() throws {
        func luminance(_ color: Color, _ look: NSAppearance.Name) throws -> Double {
            var found: NSColor?
            NSAppearance(named: look)?.performAsCurrentDrawingAppearance { found = NSColor(color).usingColorSpace(.sRGB) }
            let c = try XCTUnwrap(found)
            func part(_ v: CGFloat) -> Double { v <= 0.03928 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
            return 0.2126 * part(c.redComponent) + 0.7152 * part(c.greenComponent) + 0.0722 * part(c.blueComponent)
        }
        for look in [NSAppearance.Name.aqua, .darkAqua] {
            let (ground, track) = (try luminance(LibraryTokens.ground, look), try luminance(LibraryTokens.track, look))
            let (chosen, ink) = (try luminance(LibraryTokens.chosen, look), try luminance(LibraryTokens.ink, look))
            func ratio(_ a: Double, _ b: Double) -> Double { (max(a, b) + 0.05) / (min(a, b) + 0.05) }
            XCTAssertGreaterThan(ratio(track, ground), 1.15, "\(look.rawValue)")
            XCTAssertGreaterThan(ratio(chosen, track), 1.25, "\(look.rawValue)")
            XCTAssertGreaterThan(ratio(ink, track), 4.5, "\(look.rawValue)")
            XCTAssertGreaterThan(ratio(ink, chosen), 4.5, "\(look.rawValue)")
        }
    }

    /// R192: in Slide the two pictures meet at the line, whichever is the narrower, and each shows on its own side only.
    @MainActor
    func testSlideShowsEachPictureOnItsOwnSideOfTheLine() throws {
        func colors(left: CGFloat, right: CGFloat, split: CGFloat) throws -> [String] {
            let pair = SlidePair(left: Color(.sRGB, red: 1, green: 0, blue: 0).frame(width: left, height: 20),
                                 right: Color(.sRGB, red: 0, green: 0, blue: 1).frame(width: right, height: 20),
                                 cell: CGSize(width: 100, height: 20), line: SlideLine(at: split))
            let drawn = ImageRenderer(content: pair).cgImage
            let image = NSBitmapImageRep(cgImage: try XCTUnwrap(drawn))
            XCTAssertEqual(image.pixelsWide, 100)
            return try [10, 45, 55, 90].map { x in
                let color = try XCTUnwrap(image.colorAt(x: x, y: 10)?.usingColorSpace(.sRGB))
                return color.alphaComponent < 0.5 ? "none" : color.redComponent > 0.5 ? "left" : "right"
            }
        }
        XCTAssertEqual(try colors(left: 100, right: 100, split: 0.5), ["left", "left", "right", "right"])
        XCTAssertEqual(try colors(left: 100, right: 60, split: 0.5), ["left", "left", "right", "none"])
        XCTAssertEqual(try colors(left: 60, right: 100, split: 0.5), ["left", "left", "right", "right"])
        XCTAssertEqual(try colors(left: 100, right: 60, split: 0), ["right", "right", "right", "none"])
        XCTAssertEqual(try colors(left: 100, right: 60, split: 1), ["left", "left", "left", "left"])
    }

    /// R192: a press sends Slide's line to the pointer from where it is drawn, also while it is on its way, and a drag
    /// moves it by as much as the pointer, on its way or not.
    func testSlidesLineGoesToThePointerFromWhereItIs() {
        var line = SlideLine(at: 0.5)
        line.press(at: 0.9)
        XCTAssertEqual(line.drawn(gone: 0), 0.5, accuracy: 0.0001, "a press does not jump")
        XCTAssertEqual(line.drawn(gone: 0.1), 0.6, accuracy: 0.0001)
        XCTAssertEqual(line.drawn(gone: line.way), 0.9, accuracy: 0.0001)

        line.move(to: 0.8)
        XCTAssertEqual(line.drawn(gone: 0.1), 0.5, accuracy: 0.0001, "a drag on the way moves it by as much as the pointer")
        XCTAssertEqual(line.drawn(gone: line.way), 0.8, accuracy: 0.0001)

        line.press(at: 0.2)
        XCTAssertEqual(line.drawn(gone: 0.1), 0.5, accuracy: 0.0001, "a second press goes on from where the first had come")
        XCTAssertEqual(line.drawn(gone: line.way), 0.2, accuracy: 0.0001)

        line.move(to: 1.4)
        XCTAssertEqual(line.drawn(gone: line.way), 1, "it stays on the pictures")
        line.press(at: -3)
        XCTAssertEqual(line.drawn(gone: line.way), 0)
    }

    /// R192: Slide's line lies on pictures of any color, so it shows on dark, gray, and white ones in both appearances:
    /// WCAG's 3 to 1 for a control, wherever between two pixels it is dragged. Measured beside the grip, on the line alone.
    @MainActor
    func testSlidesLineShowsOnAnyPicture() throws {
        func luminance(_ color: NSColor) -> Double {
            func part(_ v: CGFloat) -> Double { v <= 0.03928 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
            return 0.2126 * part(color.redComponent) + 0.7152 * part(color.greenComponent) + 0.0722 * part(color.blueComponent)
        }
        for scheme in [ColorScheme.light, .dark] {
            for gray in [0, 0.1, 0.3, 0.5, 0.6, 0.7, 0.96, 1] {
                for split in [0.5, 0.503, 0.507] {
                    let picture = Color(.sRGB, red: gray, green: gray, blue: gray).frame(width: 100, height: 200)
                    let renderer = ImageRenderer(content: SlidePair(left: picture, right: picture, cell: CGSize(width: 100, height: 200), line: SlideLine(at: split))
                        .environment(\.colorScheme, scheme))
                    renderer.scale = 2
                    let drawn = renderer.cgImage
                    let image = NSBitmapImageRep(cgImage: try XCTUnwrap(drawn))
                    func at(_ x: Int) throws -> Double { luminance(try XCTUnwrap(image.colorAt(x: x, y: 100)?.usingColorSpace(.sRGB))) }
                    let ground = try at(20)
                    let best = try (92...110).map { x in
                        let line = try at(x)
                        return (max(line, ground) + 0.05) / (min(line, ground) + 0.05)
                    }.max() ?? 1
                    XCTAssertGreaterThanOrEqual(best, 3, "\(scheme), a picture of gray \(gray), split \(split)")
                }
            }
        }
    }

    // MARK: The two pages (R189, R192)

    /// R189: an element opens over the list, which stays where it was. Built anew each time, it was back at the top: 1155 pt
    /// of scrolling lost for every element looked at (Dec 28, 2026).
    @MainActor
    func testTheListIsWhereItWasAfterAnElement() async throws {
        let folder = try captures((1...28).map { day in capture("Card \(day)", at: String(format: "2026-11-%02dT09:00:00-08:00", day)) })
        defer { try? FileManager.default.removeItem(at: folder) }
        let (model, window) = try await library(folder)
        let list = try XCTUnwrap(scrollers(window).first { overflow($0).height > 400 })
        list.contentView.scroll(to: NSPoint(x: 0, y: 380))
        list.reflectScrolledClipView(list.contentView)
        await settle(window)
        model.open(model.index.elements[12])
        await settle(window)
        model.back()
        await settle(window)
        let back = try XCTUnwrap(scrollers(window).first { overflow($0).height > 400 })
        XCTAssertEqual(back.contentView.bounds.minY, 380, accuracy: 1)
    }

    /// R189: after paging far down, the list shows the element seen last; while that one is in view, the list stays.
    @MainActor
    func testTheListFollowsTheElementSeenLast() async throws {
        let folder = try captures((1...28).map { day in capture("Card \(day)", at: String(format: "2026-11-%02dT09:00:00-08:00", day)) })
        defer { try? FileManager.default.removeItem(at: folder) }
        let (model, window) = try await library(folder)
        let list = try XCTUnwrap(scrollers(window).first { overflow($0).height > 400 })
        // One element a day, so the days are all as high: 16 pt above them, 40 below, 36 between.
        let day = (try XCTUnwrap(list.documentView).frame.height - 56 - 27 * 36) / 28
        func span(_ index: Int) -> ClosedRange<CGFloat> { let top = 16 + CGFloat(index) * (day + 36); return top...(top + day) }

        model.open(model.index.elements[0])
        await settle(window)
        model.open(id: model.place?.next)
        await settle(window)
        model.back()
        await settle(window)
        XCTAssertEqual(list.contentView.bounds.minY, 0, accuracy: 1, "the second is in view already")

        model.open(model.index.elements[1])
        for _ in 2...20 {
            await settle(window, times: 3)
            model.open(id: model.place?.next)
        }
        await settle(window)
        model.back()
        await settle(window)
        XCTAssertLessThanOrEqual(list.contentView.bounds.minY, span(20).lowerBound)
        XCTAssertGreaterThanOrEqual(list.contentView.bounds.maxY, span(20).upperBound + 20, "not on the window's edge")

        // From one end of the list to the other at once, as when a new capture moves the open element to today.
        model.open(id: model.index.elements[20].id)
        await settle(window)
        model.open(id: model.index.elements[0].id)
        await settle(window)
        model.back()
        await settle(window)
        XCTAssertLessThanOrEqual(list.contentView.bounds.minY, span(0).lowerBound)
    }

    /// R192: ← and → take one step at a time, through an element's versions and on to the element beside it, and one undoes the
    /// other. A and D go straight to the element beside it.
    @MainActor
    func testTheArrowsGoOneByOneAndAAndDByElement() async throws {
        let folder = try captures([capture("Top", at: "2026-11-03T09:00:00-08:00"), capture("Card", at: "2026-11-01T09:00:00-08:00"),
                                   capture("Card", at: "2026-11-02T09:00:00-08:00"), capture("Last", at: "2026-10-31T09:00:00-07:00")])
        defer { try? FileManager.default.removeItem(at: folder) }
        let (model, window) = try await library(folder)
        XCTAssertEqual(model.index.ordered(project: nil, query: "").map(\.versions.count), [1, 2, 1])
        model.open(model.index.elements[0])
        await settle(window)
        /// Presses it, and says what is open then; nil when the key does nothing here.
        func press(_ characters: String, _ code: UInt16, _ flags: NSEvent.ModifierFlags = []) async throws -> String? {
            let event = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: window.windowNumber,
                                                       context: nil, characters: characters, charactersIgnoringModifiers: characters.lowercased(), isARepeat: false, keyCode: code))
            guard window.performKeyEquivalent(with: event) else { return nil }
            await settle(window, times: 5)
            return "\(model.element?.name ?? "the list") \(model.pick?.picked ?? 0)"
        }
        func arrow(_ key: Int, _ code: UInt16) async throws -> String? {
            try await press(String(try XCTUnwrap(UnicodeScalar(key))), code, [.numericPad, .function])
        }
        for expected in ["Card 1", "Card 2", "Last 1", "Last 1"] {
            let now = try await arrow(NSRightArrowFunctionKey, 124)
            XCTAssertEqual(now, expected)
        }
        for expected in ["Card 2", "Card 1", "Top 1", "Top 1"] {
            let now = try await arrow(NSLeftArrowFunctionKey, 123)
            XCTAssertEqual(now, expected)
        }
        // With Caps Lock, "D" is still a d without its modifiers.
        for (key, code, flags, expected) in [("d", UInt16(2), NSEvent.ModifierFlags(), "Card 2"), ("D", 2, .capsLock, "Last 1"), ("a", 0, [], "Card 2"), ("a", 0, [], "Top 1")] {
            let now = try await press(key, code, flags)
            XCTAssertEqual(now, expected)
        }
        let up = try await arrow(NSUpArrowFunctionKey, 126), down = try await arrow(NSDownArrowFunctionKey, 125)
        XCTAssertNil(up)
        XCTAssertNil(down)
    }

    /// R192: a click on a side of the stage gives it the arrows, also zoomed in, where one scroll lies over both. The left one
    /// stops at the ends: it never leaves the element.
    @MainActor
    func testAClickOnASideGivesItTheArrows() async throws {
        let folder = try captures([capture("Card", at: "2026-11-01T09:00:00-08:00"), capture("Card", at: "2026-11-02T09:00:00-08:00"),
                                   capture("Card", at: "2026-11-03T09:00:00-08:00"), capture("Last", at: "2026-10-31T09:00:00-07:00")])
        defer { try? FileManager.default.removeItem(at: folder) }
        let (model, window) = try await library(folder)
        showClear(window)
        defer { window.orderOut(nil) }
        func click(_ side: Int) async throws {
            let stage = LibraryTokens.windowSize.width - LibraryTokens.infoColumn
            let place = NSPoint(x: stage * (side == 0 ? 0.3 : 0.7), y: LibraryTokens.windowSize.height - 300)
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                window.sendEvent(try XCTUnwrap(NSEvent.mouseEvent(with: type, location: place, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                                                  windowNumber: window.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: 1)))
                await settle(window, times: 3)
            }
            await settle(window)
        }
        for zoom in [1.0, 3.0] {
            model.open(try XCTUnwrap(model.index.elements.first { $0.name == "Card" }))
            model.zoom = zoom
            await settle(window)
            XCTAssertEqual(model.pick?.sides, [2, 3])
            try await click(0)
            XCTAssertEqual(model.pick?.selected, 2, "zoom \(zoom)")
            model.step(by: -1)
            model.step(by: -1)
            XCTAssertEqual(model.pick?.sides, [1, 3], "zoom \(zoom)")
            XCTAssertEqual(model.element?.name, "Card")
            await settle(window)
            try await click(1)
            XCTAssertEqual(model.pick?.selected, 3, "zoom \(zoom)")
            model.step(by: 1)
            XCTAssertEqual(model.element?.name, "Last", "the right one goes on to the next element")
        }
    }

    /// R192: the comparison you set up is of versions, not of numbers: it stays when the Library reads the folder again, with a
    /// version more or less, and so does the side you clicked. By number, a version that left put another picture under the blue.
    @MainActor
    func testTheComparisonStaysWhenTheLibraryReadsAgain() async throws {
        func card(_ day: Int) -> Capture { capture("Card", at: "2026-11-0\(day)T09:00:00-08:00") }
        let folder = try captures([1, 2, 3, 4, 5].map(card))
        defer { try? FileManager.default.removeItem(at: folder) }
        let (model, window) = try await library(folder)
        func days() -> [Int] {
            guard let element = model.element, let pick = model.pick else { return [] }
            return pick.sides.map { Calendar.current.component(.day, from: element.versions[$0 - 1].date) }
        }
        func reads(versions count: Int) async throws {
            model.reload()
            for _ in 0..<100 where model.element?.versions.count != count { try await Task.sleep(for: .milliseconds(20)) }
            XCTAssertEqual(model.element?.versions.count, count)
        }
        func leaves(_ day: Int) throws {
            for file in ["png", "json"] { try FileManager.default.removeItem(at: folder.appending(path: "locant-2026-11-0\(day).\(file)")) }
        }
        model.open(try XCTUnwrap(model.index.elements.first), version: 4)
        model.updatePick { $0.select(3); $0.move(by: -1) }
        XCTAssertEqual(days(), [2, 4])

        _ = try captures([card(6)], in: folder)
        try await reads(versions: 6)
        XCTAssertEqual(days(), [2, 4], "a new version changes nothing you look at")
        XCTAssertEqual(model.pick?.movesCompared, true)

        try leaves(1)
        try await reads(versions: 5)
        XCTAssertEqual(days(), [2, 4], "the numbers close up and the pictures stay")
        XCTAssertEqual(model.pick?.movesCompared, true)

        // The gray one goes: the blue one stays, and the one before it stands in, as when the element opened.
        try leaves(2)
        try await reads(versions: 4)
        XCTAssertEqual(days(), [3, 4])
        XCTAssertEqual(model.pick?.movesCompared, true)

        // The blue one goes: the one after it comes into its place.
        try leaves(4)
        try await reads(versions: 3)
        XCTAssertEqual(days(), [3, 5])
        await settle(window, times: 1)
    }

    /// R192: the stage keeps its picture until the next one is read. Paging Malik's elements it was empty after 8 steps of 24,
    /// for 19 to 69 ms (Dec 28, 2026). A picture that cannot be read leaves it empty, not with another element's.
    @MainActor
    func testTheStageKeepsItsPictureUntilTheNextIsRead() async throws {
        let sizes = [CGSize(width: 400, height: 200), CGSize(width: 200, height: 400), CGSize(width: 300, height: 300)]
        // A day each, and an element between any two of them, so that none is one step from another.
        let folder = try captures((1...5).map { day in capture("Card \(day)", at: "2026-11-0\(day)T09:00:00-08:00", size: day.isMultiple(of: 2) ? CGSize(width: 90, height: 90) : sizes[day / 2]) })
        defer { try? FileManager.default.removeItem(at: folder) }
        let (model, window) = try await library(folder)
        showClear(window)
        defer { window.orderOut(nil) }
        func element(_ day: Int) throws -> LibraryIndex.Element { try XCTUnwrap(model.index.elements.first { $0.name == "Card \(day)" }) }
        /// What is on the stage at each of the next moments.
        func stages() async -> [[CGSize]] {
            var seen: [[CGSize]] = []
            for _ in 0..<60 {
                window.contentView?.layoutSubtreeIfNeeded()
                seen.append(pictures(window))
                try? await Task.sleep(for: .milliseconds(5))
            }
            return seen
        }
        model.open(try element(1))
        await settle(window)
        XCTAssertEqual(pictures(window), [sizes[0]])
        model.open(try element(3))
        let paged = await stages()
        XCTAssertEqual(paged.filter { $0 != [sizes[0]] && $0 != [sizes[1]] }.count, 0, "one of the two at every moment")
        XCTAssertEqual(paged.last, [sizes[1]])

        try FileManager.default.removeItem(at: folder.appending(path: "locant-2026-11-05.png"))
        model.open(try element(5))
        _ = await stages()
        await settle(window)
        XCTAssertEqual(pictures(window), [])
    }

    /// R192: another element opens at its own size, not at the zoom left by the one before it.
    @MainActor
    func testTheZoomIsForOneElement() throws {
        let element = try XCTUnwrap(LibraryIndex.build([
            LibraryIndex.Source(capture: capture("Card", at: "2026-11-01T09:00:00-08:00"), sidecar: URL(filePath: "/c/a.json")),
            LibraryIndex.Source(capture: capture("Card", at: "2026-11-02T09:00:00-08:00"), sidecar: URL(filePath: "/c/b.json")),
        ], identical: { _, _ in false }).elements.first)
        let model = LibraryModel(folder: { URL(filePath: "/nowhere") })
        model.open(element)
        model.zoom = 2
        model.updatePick { $0.move(by: -1) }
        XCTAssertEqual(model.zoom, 2, "the next version of one element is compared at the same zoom")
        model.open(element)
        XCTAssertEqual(model.zoom, 1)
    }

    /// R192: zoomed in Side by side, one scroll moves both pictures, and they keep the margins they have at first. Each had
    /// a scroll of its own, and they ran to the window's edge.
    @MainActor
    func testZoomedTheTwoSidesScrollAsOneInsideTheMargins() async throws {
        let folder = try captures([capture("Card", at: "2026-11-01T09:00:00-08:00"), capture("Card", at: "2026-11-02T09:00:00-08:00")])
        defer { try? FileManager.default.removeItem(at: folder) }
        let (model, window) = try await library(folder)
        model.open(try XCTUnwrap(model.index.elements.first))
        XCTAssertEqual(model.pick?.sides, [1, 2])
        model.zoom = 3
        await settle(window)
        let zoomed = scrollers(window).filter { overflow($0).width > 20 && overflow($0).height > 20 }
        XCTAssertEqual(zoomed.count, 1)
        let frame = try XCTUnwrap(zoomed.first.map { $0.convert($0.bounds, to: nil) })
        XCTAssertGreaterThanOrEqual(frame.minX, LibraryTokens.stageMargin)
        XCTAssertLessThanOrEqual(frame.maxX, LibraryTokens.windowSize.width - LibraryTokens.infoColumn - LibraryTokens.stageMargin)
    }

    /// R192: a zoom grows the pictures from the middle of what shows, with one version and in every way to compare two. They grew
    /// from the top left: after four steps the middle of 31 of Malik's 75 single pictures was out of sight (Dec 28, 2026).
    @MainActor
    func testAZoomKeepsTheMiddle() async throws {
        let folder = try captures([capture("Card", at: "2026-11-01T09:00:00-08:00"), capture("Card", at: "2026-11-02T09:00:00-08:00"),
                                   capture("Last", at: "2026-10-31T09:00:00-07:00")])
        defer { try? FileManager.default.removeItem(at: folder) }
        let (model, window) = try await library(folder)
        func zoom(_ by: Double) async {
            model.zoom *= by
            await settle(window, times: 3)
        }
        for (name, mode) in [("Last", LibraryModel.Mode.sideBySide), ("Card", .sideBySide), ("Card", .slide), ("Card", .flip)] {
            model.mode = mode
            model.open(try XCTUnwrap(model.index.elements.first { $0.name == name }))
            await settle(window)
            for _ in 0..<4 { await zoom(1.25) }
            let scroll = try XCTUnwrap(scrollers(window).first { overflow($0).width > 20 && overflow($0).height > 20 })
            XCTAssertEqual(scroll.contentView.bounds.minX / overflow(scroll).width, 0.5, accuracy: 0.01, "\(name) \(mode)")
            XCTAssertEqual(scroll.contentView.bounds.minY / overflow(scroll).height, 0.5, accuracy: 0.01, "\(name) \(mode)")
            // Scrolled elsewhere, it is the middle of that place, and a step out undoes a step in.
            let place = NSPoint(x: (overflow(scroll).width * 0.3).rounded(), y: (overflow(scroll).height * 0.6).rounded())
            scroll.contentView.scroll(to: place)
            scroll.reflectScrolledClipView(scroll.contentView)
            await settle(window, times: 3)
            await zoom(1.25)
            XCTAssertGreaterThan(scroll.contentView.bounds.minX, place.x + 20, "\(name) \(mode)")
            XCTAssertGreaterThan(scroll.contentView.bounds.minY, place.y + 20, "\(name) \(mode)")
            await zoom(1 / 1.25)
            XCTAssertEqual(scroll.contentView.bounds.minX, place.x, accuracy: 1.5, "\(name) \(mode)")
            XCTAssertEqual(scroll.contentView.bounds.minY, place.y, accuracy: 1.5, "\(name) \(mode)")
        }
    }

    /// R192: in Slide the picture stays in the middle under two headings that are wider than it. It hung on the left one, 20 to 62 pt
    /// off the middle in 7 of Malik's 11 pairs (Dec 28, 2026).
    @MainActor
    func testASmallPictureIsInTheMiddleOfSlide() async throws {
        let small = CGSize(width: 120, height: 110)
        let folder = try captures([capture("Icon", at: "2026-11-01T09:00:00-08:00", size: small), capture("Icon", at: "2026-11-02T09:00:00-08:00", size: small)])
        defer { try? FileManager.default.removeItem(at: folder) }
        let (model, window) = try await library(folder)
        model.mode = .slide
        model.open(try XCTUnwrap(model.index.elements.first))
        await settle(window)
        let stage = LibraryTokens.windowSize.width - LibraryTokens.infoColumn
        let picture = try XCTUnwrap(scrollers(window).map { $0.convert($0.bounds, to: nil) }.first { $0.minX > 1 && $0.maxX < stage })
        XCTAssertLessThan(picture.width, 200)
        XCTAssertEqual(picture.midX, stage / 2, accuracy: 1)
    }

    /// R192: in Slide the corners stand around what shows of the selected side, from its picture's edge to the line, and the line
    /// takes them along. Only the ink of a date said which side the arrows were for (Dec 28, 2026).
    @MainActor
    func testInSlideTheCornersAreAroundWhatShowsOfTheSelectedSide() async throws {
        let (model, window) = try await threeCards(last: CGSize(width: 300, height: 200))
        try await show(model, window, .slide)
        let cell = try slide(window), point = cell.width / 400
        func check(_ x: CGFloat, _ width: CGFloat, _ height: CGFloat, blue: Bool, _ what: String, line: UInt = #line) async throws {
            await still(window) { stageCorners(window).map(\.blue) == [blue] }
            let drawn = stageCorners(window)
            XCTAssertEqual(drawn.count, 1, what, line: line)
            let one = try XCTUnwrap(drawn.first, what, line: line)
            XCTAssertEqual(one.blue, blue, what, line: line)
            XCTAssertEqual(one.strength, 1, accuracy: 0.01, what, line: line)
            for (found, wanted) in [(one.around.minX, cell.minX + x * point), (one.around.width, width * point),
                                    (one.around.minY, cell.minY), (one.around.height, height * point)] {
                XCTAssertEqual(found, wanted, accuracy: 1, what, line: line)
            }
        }
        /// A press sends the line there.
        func send(to x: CGFloat) async throws {
            try await press(window, at: NSPoint(x: x, y: cell.minY + 60), settling: 0)
            await still(window) { abs((grip(window)?.midX ?? 0) - x) < 1 }
        }
        // The right picture is 300 of the 400 points wide, and lower.
        try await check(200, 100, 200, blue: true, "the right one from the line to its own edge")
        model.updatePick { $0.select(2) }
        try await check(0, 200, 300, blue: false, "the left one up to the line")

        try await send(to: cell.minX + cell.width * 0.875)
        try await check(0, 350, 300, blue: false, "the line went on and took them along")
        model.updatePick { $0.select(3) }
        try await check(349.5, 1, 200, blue: true, "nothing of the right one shows: they are around the line")
        // To the very end: SwiftUI draws nothing around something with no width.
        try await send(to: cell.maxX - 1)
        XCTAssertEqual(try XCTUnwrap(stageCorners(window).first).around.maxX, cell.maxX, accuracy: 2)
    }

    /// R192: the corners and the line are one thing that moves: also while a press has the line on its way.
    @MainActor
    func testSlidesCornersStayAtTheLineOnItsWay() async throws {
        let (model, window) = try await threeCards()
        try await show(model, window, .slide)
        let cell = try slide(window)
        try await press(window, at: NSPoint(x: cell.minX + cell.width * 0.9, y: cell.minY + 60), settling: 0)
        var places: [CGFloat] = []
        for _ in 0..<150 where abs((places.last ?? 0) - 0.9) > 0.001 {
            await settle(window, times: 1)
            let line = try XCTUnwrap(grip(window)).midX, corners = try XCTUnwrap(stageCorners(window).first).around.minX
            XCTAssertEqual(corners, line, accuracy: 1)
            places.append((line - cell.minX) / cell.width)
        }
        let onItsWay = places.filter { $0 > 0.52 && $0 < 0.88 }.count
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            XCTAssertEqual(onItsWay, 0, "with Reduce Motion it is there at once: \(places)")
        } else {
            XCTAssertGreaterThan(onItsWay, 2, "seen on its way: \(places)")
        }
        XCTAssertEqual(try XCTUnwrap(places.last), 0.9, accuracy: 0.01)
    }

    /// R192: what a click would select shows under the pointer: corners as pale as a promise, in the color the click gives. The two
    /// sides and the strip answered nothing, so a click on them was a guess (Dec 28, 2026).
    @MainActor
    func testUnderThePointerTheCornersAClickGivesArePale() async throws {
        let (model, window) = try await threeCards()
        // In the list, the version under the pointer has them whole, as it always had.
        await still(window) { !pictureFrames(window).isEmpty }
        let row = try XCTUnwrap(pictureFrames(window).first)
        try point(window, at: NSPoint(x: row.midX, y: row.midY))
        await still(window) { corners(window).map(\.strength) == [1] }
        XCTAssertEqual(corners(window).map(\.strength), [1])

        let stage = LibraryTokens.windowSize.width - LibraryTokens.infoColumn
        for (mode, zoom) in [(LibraryModel.Mode.sideBySide, 1.0), (.sideBySide, 3), (.slide, 1)] {
            try await show(model, window, mode, zoom: zoom)
            let what = "\(mode) \(zoom)"
            var sides = [NSPoint(x: stage * 0.3, y: 300), NSPoint(x: stage * 0.7, y: 300)]
            // In Slide a press on the pictures moves the line: a side is selected by its number and date.
            if mode == .slide {
                let cell = try slide(window)
                sides = [NSPoint(x: cell.minX + 8, y: cell.minY - 22), NSPoint(x: cell.maxX - 8, y: cell.minY - 22)]
                try point(window, at: NSPoint(x: cell.midX - 60, y: cell.midY))
                await assertPale(window, [], what)
            }
            try point(window, at: sides[1])
            await assertPale(window, [], "\(what): it is the selected one")
            try point(window, at: sides[0])
            await assertPale(window, [false], "\(what): the left one would be the gray one")
            let promised = try XCTUnwrap(stageCorners(window).first { $0.strength < 0.9 }).around
            try await press(window, at: sides[0], settling: 0)
            await assertPale(window, [], "\(what): selected")
            XCTAssertEqual(try XCTUnwrap(stageCorners(window).first).around.midX, promised.midX, accuracy: 1, "\(what): where it was promised")
            try point(window, at: sides[1])
            await assertPale(window, [true], what)

            // The strip, the same in all three: the version not on the stage comes to the selected side, now the left one.
            guard zoom == 1, mode == .sideBySide else { continue }
            let first = try XCTUnwrap(pictureFrames(window).first { $0.minY > 600 })
            try point(window, at: NSPoint(x: first.midX, y: first.midY))
            await assertPale(window, [false], "\(what): in the strip")
            model.updatePick { $0.select(3) }
            await assertPale(window, [true], "\(what): in the strip, the right one selected")
            try point(window, at: NSPoint(x: stage + 40, y: 500))
            await assertPale(window, [], "\(what): the pointer is off")
        }
    }

    /// R192: they say where the pointer is, not where it was: what it was on can go, by a key, with no word that it left.
    @MainActor
    func testTheCornersUnderThePointerGoWithWhatItWasOn() async throws {
        let (model, window) = try await threeCards(and: [capture("Alone", at: "2026-10-01T09:00:00-08:00")])
        let stage = LibraryTokens.windowSize.width - LibraryTokens.infoColumn, left = NSPoint(x: stage * 0.3, y: 300)
        try await show(model, window, .slide)
        let cell = try slide(window), thumbnail = try XCTUnwrap(pictureFrames(window).first { $0.minY > 600 })
        for (mode, place, pale) in [(LibraryModel.Mode.slide, NSPoint(x: cell.minX + 8, y: cell.minY - 22), false), (.sideBySide, left, false),
                                    (.sideBySide, NSPoint(x: thumbnail.midX, y: thumbnail.midY), true)] {
            // An element with one version has no sides, and none to pick from. Flip shows one side at a time.
            for (what, away, back) in [("one version", { model.step(by: 1) }, { model.step(by: -1) }),
                                       ("Flip", { model.mode = .flip }, { model.mode = mode })] as [(String, () -> Void, () -> Void)] {
                try await show(model, window, mode)
                try point(window, at: place)
                await assertPale(window, [pale], "\(mode) \(place)")
                away()
                await settle(window)
                XCTAssertTrue(model.element?.versions.count == 1 || model.mode == .flip, what)
                try point(window, at: NSPoint(x: stage + 40, y: 500))
                back()
                await still(window) { !stageCorners(window).isEmpty }
                XCTAssertEqual(stageCorners(window).filter { $0.strength > 0.9 }.count, 1, "\(mode), back from \(what)")
                await assertPale(window, [], "\(mode) \(place), back from \(what): the pointer is beside the stage")
            }
        }

        try point(window, at: left)
        await assertPale(window, [false], "back")
        for (change, pale) in [({ model.zoom = 3 }, [false]), ({ model.zoom = 1 }, [false]), ({ model.mode = .slide }, [])] as [(() -> Void, [Bool])] {
            change()
            await settle(window, times: 5)
            await assertPale(window, pale, "\(model.mode) \(model.zoom)")
            try point(window, at: NSPoint(x: left.x + 1, y: left.y))
            await assertPale(window, pale, "\(model.mode) \(model.zoom), the pointer moved")
        }
    }

    /// R192: zoomed in, a small picture can be scrolled out whole. Then it has no corners, not some whose place is no number, and those
    /// of the other side come and go as always.
    @MainActor
    func testAPictureScrolledOutHasNoCorners() async throws {
        let (model, window) = try await threeCards(last: CGSize(width: 100, height: 60))
        for mode in [LibraryModel.Mode.sideBySide, .slide] {
            try await show(model, window, mode)
            model.zoom = 4
            func large(_ scroll: NSScrollView) -> Bool { overflow(scroll).width > 20 && overflow(scroll).height > 20 }
            await still(window) { scrollers(window).contains(where: large) }
            let scroll = try XCTUnwrap(scrollers(window).first(where: large))
            scroll.contentView.scroll(to: NSPoint(x: overflow(scroll).width, y: overflow(scroll).height))
            scroll.reflectScrolledClipView(scroll.contentView)
            // The small one is the last, the one selected at first.
            for (number, count) in [(3, 0), (2, 1), (3, 0)] {
                model.updatePick { $0.select(number) }
                await still(window) { stageCorners(window).count == count }
                XCTAssertEqual(stageCorners(window).count, count, "\(mode) \(number)")
            }
        }
    }

    /// R196.1: around something narrower than an arm, as the last of a side in Slide, the corners stay in its width.
    @MainActor
    func testTheCornersAreNoWiderThanWhatTheyAreAround() {
        for width in [0, 3, 8, 30, 400] as [CGFloat] {
            let around = CGRect(x: 50, y: 50, width: width, height: 200), out = LibraryTokens.cornerOutset
            let box = SelectionCorners().path(in: around).boundingRect
            XCTAssertEqual(box.minX, around.minX - out, accuracy: 0.01, "\(width)")
            XCTAssertEqual(box.maxX, around.maxX + out, accuracy: 0.01, "\(width)")
        }
    }

    /// R262: with a search, a line with one picture says its note at once. Of 65 results of 15 words from Malik's notes, 54 were a picture
    /// and no word (Dec 28, 2026).
    @MainActor
    func testWithASearchALineWithOnePictureSaysItsNote() async throws {
        let folder = try captures([capture("Card", at: "2026-11-01T09:00:00-08:00"), capture("Bar", at: "2026-11-02T09:00:00-08:00"),
                                   capture("Chip", at: "2026-11-02T10:00:00-08:00", id: "chip")])
        defer { try? FileManager.default.removeItem(at: folder) }
        let (model, window) = try await library(folder)
        let note = NSHostingView(rootView: Text("rounder").font(LibraryTokens.body)).fittingSize.width
        /// The words beside the pictures, by how wide they are.
        func said() -> [CGFloat] { words(window).filter { $0.minX > LibraryTokens.listLeading + 20 && $0.minY > 120 }.map(\.width) }
        XCTAssertEqual(said(), [], "they are pointed at")
        model.query = "round"
        await settle(window)
        XCTAssertEqual(said().count, 1, "the day with two pictures says nothing more")
        XCTAssertEqual(said().first ?? 0, note, accuracy: 1)
        model.query = "  "
        await settle(window)
        XCTAssertEqual(said(), [], "no word is no search")
    }

    /// R189: Today, Yesterday, and a date without its year are said from the day it is, also in a Library left open past midnight, and in
    /// one opened again the next day with nothing new. It went on saying Today of the day before (Dec 28, 2026).
    @MainActor
    func testTheDatesFollowTheDay() async throws {
        let folder = try captures([capture("Card", at: "2026-12-29T12:00:00-08:00"), capture("Card", at: "2026-12-30T12:00:00-08:00"),
                                   capture("Bar", at: "2026-12-31T12:00:00-08:00")])
        defer { try? FileManager.default.removeItem(at: folder) }
        let newYearsEve = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-12-31T12:30:00-08:00"))
        var now = newYearsEve
        func opened(on element: Bool) async throws -> (LibraryModel, NSWindow) {
            let (model, window) = try await library(folder, now: { now })
            if element { model.open(try XCTUnwrap(model.index.elements.first { $0.versions.count == 2 })) }
            await settle(window)
            return (model, window)
        }
        func said(_ window: NSWindow) -> [String] { words(window).map { "\($0.integral)" }.sorted() }
        for (what, element) in [("opened again the next day", false), ("left open", false), ("left open on an element", true)] {
            now = newYearsEve
            let (model, window) = try await opened(on: element)
            now = newYearsEve.addingTimeInterval(24 * 60 * 60)
            let fresh = said(try await opened(on: element).1)
            XCTAssertNotEqual(said(window), fresh, "\(what): the year is another one")
            if what == "opened again the next day" {
                model.reload()
            } else {
                // macOS tells of a new day on a thread of its own.
                await Task.detached { NotificationCenter.default.post(name: .NSCalendarDayChanged, object: nil) }.value
            }
            await settle(window)
            XCTAssertEqual(said(window), fresh, what)
        }
    }

    /// R192: zoomed in with a mouse, scroll bars lay on the pictures: 16 pt of them out of sight (Dec 28, 2026).
    @MainActor
    func testNoScrollBarLiesOnAPicture() async throws {
        let folder = try captures([capture("Card", at: "2026-11-01T09:00:00-08:00"), capture("Card", at: "2026-11-02T09:00:00-08:00"),
                                   capture("Last", at: "2026-10-31T09:00:00-07:00")])
        defer { try? FileManager.default.removeItem(at: folder) }
        let (model, window) = try await library(folder)
        for (name, mode) in [("Last", LibraryModel.Mode.sideBySide), ("Card", .sideBySide), ("Card", .slide), ("Card", .flip)] {
            model.mode = mode
            model.open(try XCTUnwrap(model.index.elements.first { $0.name == name }))
            model.zoom = 3
            await settle(window)
            let scroll = try XCTUnwrap(scrollers(window).first { overflow($0).width > 20 && overflow($0).height > 20 })
            XCTAssertFalse(scroll.hasVerticalScroller || scroll.hasHorizontalScroller, "\(name) \(mode)")
        }
    }

    /// R192: the info column's values start in one place. It depended on the labels an element has: paging through Malik's 79, they moved
    /// at 30 steps of 78, by up to 27 pt (Dec 28, 2026).
    @MainActor
    func testTheInfoColumnsValuesStayInPlace() async throws {
        func quiet(_ label: String, at time: String, _ change: (inout Capture) -> Void = { _ in }) -> Capture {
            var made = capture(label, at: time)
            made.note = ""
            change(&made)
            return made
        }
        let folder = try captures([
            quiet("One", at: "2026-11-01T09:00:00-08:00"),
            quiet("Two", at: "2026-11-02T09:00:00-08:00"), quiet("Two", at: "2026-11-03T09:00:00-08:00"),
            quiet("Phone", at: "2026-11-04T09:00:00-08:00") { $0.source.simulator = SimulatorInfo(device: "iPhone 17 Pro", appBundleId: nil) },
            quiet("Source", at: "2026-11-05T09:00:00-08:00") {
                $0.element?.sourceHint = SourceHint(kind: .only, strings: ["Source"], places: [SourcePlace(file: "Card.swift", lines: [12])], fileCount: 1)
            },
        ])
        defer { try? FileManager.default.removeItem(at: folder) }
        let (model, window) = try await library(folder)
        let text = LibraryTokens.windowSize.width - LibraryTokens.infoColumn + 22
        var starts: [String: Set<CGFloat>] = [:]
        for element in model.index.elements {
            model.open(element)
            await settle(window)
            let words = words(window)
            let labels = words.filter { abs($0.minX - text) < 1 && $0.minY > LibraryTokens.titleBar }
            if element.name == "Phone" {
                let whole = NSHostingView(rootView: Text("Simulator").font(LibraryTokens.body)).fittingSize.width
                XCTAssertTrue(labels.contains { abs($0.width - whole) <= 1 }, "\(labels)")
            }
            // A value stands beside its label.
            starts[element.name] = Set(labels.compactMap { label in words.first { $0.minX > label.maxX && abs($0.midY - label.midY) < 3 }?.minX })
        }
        XCTAssertEqual(starts.count, 4)
        XCTAssertEqual(Set(starts.values.map(\.count)), [1], "\(starts)")
        XCTAssertEqual(Set(starts.values.flatMap { $0 }).count, 1, "\(starts)")
    }

    /// R192: a source file that is gone is no link, and says so. Of Malik's 16, 3 were gone: they were underlined, and a click did nothing
    /// (Dec 28, 2026). One that goes while its page is open is found out by the click.
    @MainActor
    func testASourceFileThatIsGoneSaysSo() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "gone-\(UUID().uuidString)"), file = folder.appending(path: "Card.swift")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try Data("x".utf8).write(to: file)
        var linked = capture("Linked", at: "2026-10-01T09:00:00-07:00")
        linked.element?.sourceHint = SourceHint(kind: .only, strings: ["Linked"], places: [SourcePlace(file: file.path(percentEncoded: false), lines: [12])],
                                                fileCount: 1)
        let (model, window) = try await threeCards(and: [linked])
        func find(_ text: String, _ font: Font) -> CGRect? {
            let size = NSHostingView(rootView: Text(text).font(font)).fittingSize, column = LibraryTokens.windowSize.width - LibraryTokens.infoColumn
            return words(window).first { $0.minX > column && abs($0.width - size.width) <= 1 && abs($0.height - size.height) <= 1 }
        }
        model.open(try XCTUnwrap(model.index.elements.first { $0.name == "Linked" }))
        await settle(window)
        XCTAssertNil(find("File not found", LibraryTokens.small))
        let link = try XCTUnwrap(find("Card.swift:12", LibraryTokens.mono), "\(words(window))")
        try FileManager.default.removeItem(at: file)
        try await press(window, at: NSPoint(x: link.midX, y: link.midY), settling: 1)
        await still(window) { find("File not found", LibraryTokens.small) != nil }
        XCTAssertNotNil(find("File not found", LibraryTokens.small), "\(words(window))")
        XCTAssertEqual(try XCTUnwrap(find("Card.swift:12", LibraryTokens.mono)).minY, link.minY, accuracy: 0.5, "the line stays where it was")
    }

    /// R192: Slide's line is one element's. Dragged to 93% on one, it opened the next with 15 pt of its right picture (Dec 28, 2026).
    @MainActor
    func testSlidesLineIsInTheMiddleOfEachElement() async throws {
        let small = CGSize(width: 300, height: 200)
        let (model, window) = try await threeCards(and: [capture("Bar", at: "2026-10-01T09:00:00-07:00", size: small),
                                                         capture("Bar", at: "2026-10-02T09:00:00-07:00", size: small)])
        try await show(model, window, .slide)
        let cell = try slide(window)
        try await press(window, at: NSPoint(x: cell.minX + cell.width * 0.9, y: cell.minY + 60), settling: 0)
        await still(window) { abs((grip(window)?.midX ?? 0) - cell.minX - cell.width * 0.9) < 1 }
        model.updatePick { $0.move(by: -1) }
        await settle(window)
        XCTAssertEqual(try XCTUnwrap(grip(window)).midX, cell.minX + cell.width * 0.9, accuracy: 1, "another version of the same element is seen as this one was")
        // The other one, from its first sight on, and then the first again.
        for (name, wide) in [("Bar", small.width), ("Card", cell.width)] {
            model.open(try XCTUnwrap(model.index.elements.first { $0.name == name }))
            var places: [CGFloat] = []
            for _ in 0..<30 {
                await settle(window, times: 1)
                if let now = try? slide(window), abs(now.width - wide) < 1, let grip = grip(window) { places.append(grip.midX - now.midX) }
            }
            XCTAssertGreaterThan(places.count, 15, name)
            XCTAssertTrue(places.allSatisfy { abs($0) < 1 }, "\(name): \(places)")
        }
    }

    /// R194: with a project chosen, a search that finds nothing there says where it looked, and leads to what the others have. "No
    /// matches" stood there while All had 3 (Dec 28, 2026).
    @MainActor
    func testASearchThatFindsNothingInAProjectLeadsToAll() async throws {
        var other = capture("Chip", at: "2026-10-01T09:00:00-07:00")
        other.source.app = AppInfo(bundleId: "com.example.chips", name: "Chips")
        let (model, window) = try await threeCards(and: [other])
        /// Presses down the middle of the window, where the words are, until the project changes.
        func pressed() async throws -> Bool {
            for y in stride(from: 140, to: window.frame.height - 20, by: 12) {
                try await press(window, at: NSPoint(x: window.frame.width / 2, y: y), settling: 1)
                if model.project == nil { return true }
            }
            return false
        }
        model.project = "Cards"
        model.query = "nowhere"
        await settle(window)
        let none = try XCTUnwrap(words(window).first { $0.minY > 200 })
        let led = try await pressed()
        XCTAssertFalse(led, "All has none either: there is nothing to lead to")
        model.query = "Chip"
        await settle(window)
        let here = try XCTUnwrap(words(window).first { $0.minY > 200 })
        XCTAssertGreaterThan(here.width, none.width + 40, "it names the project")
        let leads = try await pressed()
        XCTAssertTrue(leads)
        XCTAssertEqual(model.query, "Chip")
        XCTAssertEqual(model.days.flatMap(\.singles).map(\.name), ["Chip"])
    }

    /// R192: the ways to compare stand still while one of them is chosen, as the projects do. The chosen one was bolder, so the words moved
    /// by up to 2 pt (Dec 28, 2026).
    @MainActor
    func testTheWaysToCompareStayInPlace() {
        let widths = LibraryModel.Mode.allCases.map { NSHostingView(rootView: ModePicker(mode: .constant($0)).fixedSize()).fittingSize.width }
        XCTAssertEqual(Set(widths).count, 1, "\(widths)")
    }

    /// R196.4: a click counts on the whole glass of a button. Library's is 74 by 34 pt and took one on 42 by 16, where its word is, and
    /// the empty Library's Point was the same (Dec 28, 2026).
    @MainActor
    func testAGlassButtonTakesAClickOnAllOfItsGlass() async throws {
        /// Beside a button's word, above it, and under it, 3 pt inside the glass.
        func places(_ word: CGRect, side: CGFloat) -> [NSPoint] {
            let across = word.width / 2 + side - 3, down = LibraryTokens.control / 2 - 3
            return [(-across, 0), (across, 0), (0, -down), (0, down)].map { NSPoint(x: word.midX + $0.0, y: word.midY + $0.1) }
        }
        let cards = try captures([capture("Card", at: "2026-11-01T09:00:00-08:00")]), none = try captures([])
        var points = 0
        // The Library's own window, whose title bar lies over the top row.
        let (model, window) = try await library(cards), (_, empty) = try await library(none) { points += 1 }
        for window in [window, empty] { showClear(window) }
        defer {
            for window in [window, empty] { window.orderOut(nil) }
            for folder in [cards, none] { try? FileManager.default.removeItem(at: folder) }
        }
        model.open(model.index.elements[0])
        await settle(window)
        let word = try XCTUnwrap(words(window).filter { $0.midY < LibraryTokens.titleBar }.min { $0.minX < $1.minX })
        for place in places(word, side: 16) {
            model.open(model.index.elements[0])
            await settle(window, times: 3)
            try await press(window, at: place, settling: 3)
            XCTAssertEqual(model.page, .list, "Library, at \(place)")
        }
        let point = try XCTUnwrap(words(empty).max { $0.minY < $1.minY })
        for (n, place) in places(point, side: 18).enumerated() {
            try await press(empty, at: place, settling: 3)
            XCTAssertEqual(points, n + 1, "Point, at \(place)")
        }
    }

    /// R196.4: a click counts on the whole glass of the search field too. It is 34 pt high, and the field in it takes one on 16, not on the
    /// magnifier, nor above, under, or beside the words (Dec 28, 2026). This window is not in front: as on the words, the click that brings
    /// it forward counts.
    @MainActor
    func testTheSearchFieldTakesAClickOnAllOfItsGlass() async throws {
        func field(_ view: NSView) -> NSTextField? { view as? NSTextField ?? view.subviews.lazy.compactMap(field).first }
        let folder = try captures([capture("Card", at: "2026-11-01T09:00:00-08:00")])
        let (model, window) = try await library(folder)
        showClear(window)
        defer {
            window.orderOut(nil)
            try? FileManager.default.removeItem(at: folder)
        }
        for words in ["", "card"] {
            model.query = words
            await settle(window)
            let search = try XCTUnwrap(field(try XCTUnwrap(window.contentView))), place = search.convert(search.bounds, to: nil)
            let y = window.frame.height - place.midY, down = LibraryTokens.control / 2 - 3
            let under = NSPoint(x: place.midX, y: y + down)
            for (what, at) in [("the magnifier", NSPoint(x: place.minX - 12, y: y)), ("the left end", NSPoint(x: place.minX - 29, y: y)),
                               ("above", NSPoint(x: place.midX, y: y - down)), ("under", under),
                               ("the right end", NSPoint(x: place.maxX + (words.isEmpty ? 11 : 33), y: y))] {
                window.makeFirstResponder(nil)
                try await press(window, at: at, settling: 3)
                XCTAssertTrue(window.firstResponder is NSText, "\(what), with \"\(words)\" in it")
                XCTAssertEqual(model.query, words)
            }
            guard !words.isEmpty else { continue }
            // While you type, one beside the words leaves the cursor where it is.
            (window.firstResponder as? NSText)?.selectedRange = NSRange(location: 2, length: 0)
            try await press(window, at: under, settling: 3)
            XCTAssertEqual((window.firstResponder as? NSText)?.selectedRange, NSRange(location: 2, length: 0))
            // The clear button is no part of the field.
            window.makeFirstResponder(nil)
            try await press(window, at: NSPoint(x: place.maxX + 14, y: y), settling: 3)
            XCTAssertEqual(model.query, "")
            XCTAssertFalse(window.firstResponder is NSText)
        }
    }

    // MARK: The menu bar (R199)

    /// R199: the menu bar that comes with the Library is true for it. It read "Hide Settings" though it put the Library away, Help
    /// looked for a file that is not there, and ⌘F and the zoom were in no menu (Dec 28, 2026).
    @MainActor
    func testTheMenuBarIsTrueForTheLibrary() throws {
        /// The item that shows a key, and the menu it is in.
        func item(_ key: String) throws -> (menu: String, item: NSMenuItem)? {
            for menu in try XCTUnwrap(NSApp.mainMenu).items.compactMap(\.submenu) {
                menu.update()
                if let item = menu.items.first(where: { $0.keyEquivalent == key && $0.keyEquivalentModifierMask == .command && !$0.isHidden }) {
                    return (menu.title, item)
                }
            }
            return nil
        }
        for (key, menu, title) in [("h", "Locant", "Hide Window"), ("f", "Edit", "Find"), ("+", "View", "Zoom In"), ("-", "View", "Zoom Out"),
                                   ("0", "View", "Actual Size"), ("w", "Window", "Close"), ("?", "Help", "Locant Help")] {
            let found = try item(key)
            XCTAssertEqual(found?.item.title, title, "⌘\(key)")
            XCTAssertEqual(found?.menu, menu, "⌘\(key)")
        }
        XCTAssertNotEqual(try item("?")?.item.action, #selector(NSApplication.showHelp(_:)), "macOS looks for a help file")
        XCTAssertEqual(try item("w")?.item.action, #selector(NSWindow.performClose(_:)), "beside any other, macOS puts a second Close")
        for key in ["f", "+", "-", "0"] { XCTAssertEqual(try item(key)?.item.isEnabled, false, "⌘\(key): the Library is not in front") }
    }

    /// R199: ⌘W closes the window in front. macOS puts Close in the Window menu itself, but not before a menu was opened, and until then the
    /// key did nothing (Dec 28, 2026).
    @MainActor
    func testCommandWClosesTheWindowInFront() async throws {
        let (_, window) = try await threeCards()
        // The test's Locant is never in front, so none of its windows is.
        let inFront = try XCTUnwrap(class_getInstanceMethod(NSApplication.self, #selector(getter: NSApplication.keyWindow)))
        let answer: @convention(block) (NSApplication) -> NSWindow? = { _ in window }
        let real = method_setImplementation(inFront, imp_implementationWithBlock(answer))
        defer { method_setImplementation(inFront, real) }
        let key = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command, timestamp: 0, windowNumber: 0, context: nil,
                                                 characters: "w", charactersIgnoringModifiers: "w", isARepeat: false, keyCode: 13))
        XCTAssertTrue(window.isVisible)
        XCTAssertTrue(try XCTUnwrap(NSApp.mainMenu).performKeyEquivalent(with: key), "a menu has the key")
        await settle(window)
        XCTAssertFalse(window.isVisible)
    }

    /// R199: its items for the Library are on when they do something.
    @MainActor
    func testTheMenuBarsItemsAreOnWhenTheyDoSomething() async throws {
        let (model, window) = try await threeCards()
        let menu = NSHostingMenu(rootView: Group { LibraryFindItem(model: model); LibraryZoomItems(model: model) })
        func on() async -> [String] {
            await settle(window, times: 3)
            menu.update()
            return menu.items.filter(\.isEnabled).map(\.title)
        }
        func choose(_ title: String, times: Int = 1) async throws {
            for _ in 0..<times {
                _ = await on()
                let index = menu.indexOfItem(withTitle: title)
                if try XCTUnwrap(menu.item(at: index)).isEnabled { menu.performActionForItem(at: index) }
            }
        }
        var items = await on()
        XCTAssertEqual(items, [], "another window is in front")
        // As the Library does when it opens: in an active app macOS puts the cursor in the first field.
        window.makeFirstResponder(nil)
        model.isKey = true
        items = await on()
        XCTAssertEqual(items, ["Find"])
        XCTAssertFalse(window.firstResponder is NSText)
        try await choose("Find")
        await settle(window)
        XCTAssertTrue(window.firstResponder is NSText, "the cursor is in the search field")

        model.open(model.index.elements[0])
        items = await on()
        XCTAssertEqual(items, ["Zoom In", "Zoom Out"])
        try await choose("Zoom In")
        XCTAssertEqual(model.zoom, 1.25)
        items = await on()
        XCTAssertEqual(items, ["Zoom In", "Zoom Out", "Actual Size"])
        try await choose("Zoom In", times: 8)
        XCTAssertEqual(model.zoom, 4)
        items = await on()
        XCTAssertEqual(items, ["Zoom Out", "Actual Size"])
        try await choose("Zoom Out", times: 12)
        XCTAssertEqual(model.zoom, 0.5)
        items = await on()
        XCTAssertEqual(items, ["Zoom In", "Actual Size"])
        try await choose("Actual Size")
        XCTAssertEqual(model.zoom, 1)
        model.isKey = false
        items = await on()
        XCTAssertEqual(items, [])

        let library = LibraryWindow(folder: { URL(filePath: "/nowhere") }, point: {})
        library.windowDidBecomeKey(Notification(name: NSWindow.didBecomeKeyNotification))
        XCTAssertTrue(library.model.isKey)
        library.windowDidResignKey(Notification(name: NSWindow.didResignKeyNotification))
        XCTAssertFalse(library.model.isKey)
    }

    /// R191: with no captures there is nothing to search, as there is nothing to filter.
    @MainActor
    func testAnEmptyLibraryHasNoSearch() async throws {
        func fields(_ view: NSView) -> Int { (view is NSTextField ? 1 : 0) + view.subviews.map(fields).reduce(0, +) }
        for (shown, count) in [([], 0), ([capture("Card", at: "2026-11-01T09:00:00-08:00")], 1)] {
            let folder = try captures(shown)
            defer { try? FileManager.default.removeItem(at: folder) }
            let (_, window) = try await library(folder)
            XCTAssertEqual(fields(try XCTUnwrap(window.contentView)), count)
        }
    }

    /// A window that was never on screen gets none of a test's clicks. This one is there, but clear and behind the others, and a real
    /// click on the desktop goes past it.
    @MainActor
    private func showClear(_ window: NSWindow) {
        window.alphaValue = 0
        window.ignoresMouseEvents = true
        window.orderBack(nil)
    }

    /// Three versions of one element, 400 by 300 points or the last as large as `last`, in a window that takes a test's clicks and
    /// its pointer.
    @MainActor
    private func threeCards(last: CGSize = CGSize(width: 400, height: 300), and more: [Capture] = []) async throws -> (LibraryModel, NSWindow) {
        let folder = try captures([capture("Card", at: "2026-11-01T09:00:00-08:00"), capture("Card", at: "2026-11-02T09:00:00-08:00"),
                                   capture("Card", at: "2026-11-03T09:00:00-08:00", size: last)] + more)
        let (model, made) = try await library(folder)
        let window = PointedWindow(contentRect: made.frame, styleMask: made.styleMask, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        // Buttons hear a click in a window that is not active. For Slide's line that has to be asked for.
        let hosting = PointedView(rootView: LibraryRoot(model: model, point: {}).allowsWindowActivationEvents(true))
        hosting.sizingOptions = []
        window.contentView = hosting
        showClear(window)
        addTeardownBlock { @MainActor in
            window.orderOut(nil)
            try? FileManager.default.removeItem(at: folder)
        }
        return (model, window)
    }

    /// Opens the element with three versions and waits until its selected side has its corners.
    @MainActor
    private func show(_ model: LibraryModel, _ window: NSWindow, _ mode: LibraryModel.Mode, zoom: Double = 1) async throws {
        model.back()
        model.mode = mode
        model.open(try XCTUnwrap(model.index.elements.first { $0.versions.count == 3 }))
        model.zoom = zoom
        await still(window) { !stageCorners(window).isEmpty }
    }

    /// Presses and lets go at a place given from the window's top left corner.
    @MainActor
    private func press(_ window: NSWindow, at place: NSPoint, settling: Int = 15) async throws {
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            window.sendEvent(try XCTUnwrap(NSEvent.mouseEvent(with: type, location: NSPoint(x: place.x, y: window.frame.height - place.y), modifierFlags: [],
                                                              timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil,
                                                              eventNumber: 1, clickCount: 1, pressure: 1)))
            await settle(window, times: min(settling, 3))
        }
        await settle(window, times: settling)
    }

    /// Moves the pointer to a place given from the window's top left corner, for this window alone: the Mac's own stays where it is.
    @MainActor
    private func point(_ window: NSWindow, at place: NSPoint) throws {
        try XCTUnwrap(window.contentView as? any Pointed).point(at: NSPoint(x: place.x, y: window.frame.height - place.y))
    }

    /// Waits until it is so and the corners stand still, or for some seconds.
    @MainActor
    private func still(_ window: NSWindow, when so: () -> Bool) async {
        var last: [String] = [], same = 0
        for _ in 0..<150 where same < 4 {
            await settle(window, times: 1)
            // Not to the last trace of one that goes out.
            let now = corners(window).filter { $0.strength > 0.01 }.map { "\($0.around.integral) \($0.blue) \(($0.strength * 50).rounded())" }
            same = so() && now == last ? same + 1 : 0
            last = now
        }
    }

    /// The pale corners in the window, blue or gray, are these.
    @MainActor
    private func assertPale(_ window: NSWindow, _ expected: [Bool], _ what: String, line: UInt = #line) async {
        func pale() -> [Bool] { corners(window).filter { abs($0.strength - Float(LibraryTokens.cornerPointed)) < 0.01 }.map(\.blue) }
        await still(window) { pale() == expected }
        XCTAssertEqual(pale(), expected, what, line: line)
    }

    /// The layers in the window that are seen, of the ones `wanted`, each with its place from the window's top left corner and how
    /// strong it is drawn.
    @MainActor
    private func layers(_ window: NSWindow, _ wanted: (CALayer) -> Bool) -> [(layer: CALayer, frame: CGRect, strength: Float)] {
        guard let root = window.contentView?.layer else { return [] }
        var found: [(CALayer, CGRect, Float)] = []
        func look(_ layer: CALayer, _ strength: Float) {
            let strength = strength * layer.opacity
            guard strength > 0, !layer.isHidden else { return }
            if wanted(layer) { found.append((layer, layer.convert(layer.bounds, to: root), strength)) }
            layer.sublayers?.forEach { look($0, strength) }
        }
        look(root, 1)
        return found
    }

    /// The selection corners in the window: what they stand around, blue or gray, and how strong.
    @MainActor
    private func corners(_ window: NSWindow) -> [(around: CGRect, blue: Bool, strength: Float)] {
        layers(window) { ($0 as? CAShapeLayer)?.lineWidth == LibraryTokens.cornerStroke }.compactMap { layer, frame, strength in
            guard let color = (layer as? CAShapeLayer)?.strokeColor?.components, color.count == 4 else { return nil }
            return (frame, color[2] > color[0] + 0.2, strength * Float(color[3]))
        }
    }

    /// The ones on the stage, above the strip.
    @MainActor
    private func stageCorners(_ window: NSWindow) -> [(around: CGRect, blue: Bool, strength: Float)] {
        corners(window).filter { $0.around.maxY < window.frame.height - 180 }
    }

    /// Where the captures' pictures are drawn, small ones and the stage's. A symbol is a picture too, but smaller than any of them.
    @MainActor
    private func pictureFrames(_ window: NSWindow) -> [CGRect] {
        layers(window) { $0.bounds.height > 30 && String(describing: type(of: $0)) == "ImageLayer" }.map(\.frame)
    }

    /// Where words are drawn.
    @MainActor
    private func words(_ window: NSWindow) -> [CGRect] {
        layers(window) { String(describing: type(of: $0)) == "CGDrawingLayer" }.map(\.frame)
    }

    /// Slide's pictures in the window, and its grip.
    @MainActor
    private func slide(_ window: NSWindow) throws -> CGRect {
        let stage = LibraryTokens.windowSize.width - LibraryTokens.infoColumn
        let place = try XCTUnwrap(scrollers(window).map { $0.convert($0.bounds, to: nil) }.first { $0.minX > 1 && $0.maxX < stage })
        return CGRect(x: place.minX, y: window.frame.height - place.maxY, width: place.width, height: place.height)
    }

    @MainActor
    private func grip(_ window: NSWindow) -> CGRect? {
        layers(window) { (5...7).contains($0.bounds.width) && (40...48).contains($0.bounds.height) }.first?.frame
    }

    /// The Library over `folder`, read and laid out, in a window that is never shown.
    @MainActor
    private func library(_ folder: URL, point: @escaping () -> Void = {}, now: @escaping () -> Date = { .now }) async throws -> (LibraryModel, NSWindow) {
        let model = LibraryModel(folder: { folder }, now: now)
        let window = LibraryWindow.makeWindow(LibraryRoot(model: model, point: point))
        model.reload()
        for _ in 0..<100 where !model.loaded { try await Task.sleep(for: .milliseconds(20)) }
        XCTAssertTrue(model.loaded)
        await settle(window)
        return (model, window)
    }

    @MainActor
    private func settle(_ window: NSWindow, times: Int = 15) async {
        for _ in 0..<times {
            window.contentView?.layoutSubtreeIfNeeded()
            try? await Task.sleep(for: .milliseconds(20))
        }
    }

    @MainActor
    private func scrollers(_ window: NSWindow) -> [NSScrollView] {
        func inside(_ view: NSView) -> [NSScrollView] { ((view as? NSScrollView).map { [$0] } ?? []) + view.subviews.flatMap(inside) }
        return window.contentView.map(inside) ?? []
    }

    /// The sizes of the pictures drawn larger than a small one, in points: the stage's.
    @MainActor
    private func pictures(_ window: NSWindow) -> [CGSize] {
        func inside(_ layer: CALayer) -> [CGSize] {
            (layer.contents != nil && min(layer.bounds.width, layer.bounds.height) > 150 ? [layer.bounds.size] : []) + (layer.sublayers ?? []).flatMap(inside)
        }
        return window.contentView?.layer.map(inside) ?? []
    }

    /// How much more there is than fits.
    @MainActor
    private func overflow(_ scroller: NSScrollView) -> CGSize {
        let content = scroller.documentView?.frame.size ?? .zero, view = scroller.contentView.bounds.size
        return CGSize(width: content.width - view.width, height: content.height - view.height)
    }

    /// The display's own, so that a picture is as large on it as its element was: 2 on a Retina display, 1 on GitHub's Macs.
    private var scale: CGFloat { NSScreen.main?.backingScaleFactor ?? 2 }

    /// A capture of an element of an app, named by its label.
    private func capture(_ label: String, at time: String, id: String? = nil, size: CGSize = CGSize(width: 400, height: 300)) -> Capture {
        let id = id ?? String(time.prefix(10)), area = Frame(x: 0, y: 0, w: size.width, h: size.height)
        return Capture(
            id: id, createdAt: time, mode: .fix, image: ImageInfo(path: "locant-\(id).png", widthPt: size.width, heightPt: size.height, scale: scale, crop: area),
            source: SourceInfo(app: AppInfo(bundleId: "com.example.cards", name: "Cards"), window: nil, url: nil, simulator: nil, projectRoot: nil),
            element: ResolvedElement(role: "button", rawRole: "AXButton", label: label, identifier: label, identifierSource: .declared, value: nil,
                                     frame: Frame(x: 40, y: 40, w: size.width - 80, h: size.height - 80), path: []),
            note: "rounder"
        )
    }

    /// A folder with these captures, each with a picture of its own gray; or `folder` with these more.
    private func captures(_ captures: [Capture], in folder: URL? = nil) throws -> URL {
        let folder = folder ?? FileManager.default.temporaryDirectory.appending(path: "LocantLibrary-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let there = try FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false)).count / 2
        for (index, item) in captures.enumerated() {
            var item = item
            let picture = folder.appending(path: item.image.path)
            item.image.path = picture.path(percentEncoded: false)
            let pixels = CGSize(width: item.image.widthPt * scale, height: item.image.heightPt * scale)
            let context = try XCTUnwrap(CGContext(data: nil, width: Int(pixels.width), height: Int(pixels.height), bitsPerComponent: 8, bytesPerRow: 0,
                                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.setFillColor(CGColor(gray: 0.1 + 0.2 * Double((there + index) % 5), alpha: 1))
            context.fill(CGRect(origin: .zero, size: pixels))
            let destination = try XCTUnwrap(CGImageDestinationCreateWithURL(picture as CFURL, "public.png" as CFString, 1, nil))
            CGImageDestinationAddImage(destination, try XCTUnwrap(context.makeImage()), nil)
            XCTAssertTrue(CGImageDestinationFinalize(destination))
            try JSONEncoder().encode(item).write(to: picture.deletingPathExtension().appendingPathExtension("json"))
        }
        return folder
    }
}

/// R257: how many pictures a test decoder is decoding at once, and the most there were. Each decode takes 50 ms.
private final class Gauge: @unchecked Sendable {
    private let lock = NSLock()
    private var now = 0
    private(set) var most = 0
    private(set) var decoded = 0

    func decode() -> LibraryPictures.Decoded? {
        lock.withLock { now += 1; decoded += 1; most = max(most, now) }
        Thread.sleep(forTimeInterval: 0.05)
        lock.withLock { now -= 1 }
        let context = CGContext(data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        return context?.makeImage().map { (LibraryPictures.Picture(image: $0), CGSize(width: 1, height: 1)) }
    }
}

/// A window with a pointer of its own, which SwiftUI asks for when something else comes under it.
private final class PointedWindow: NSWindow {
    var pointer = NSPoint(x: -1, y: -1)
    override var mouseLocationOutsideOfEventStream: NSPoint { pointer }
    /// As large as the Library opens, on a smaller screen too: the tests know its places by that size.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

@MainActor
private protocol Pointed {
    func point(at place: NSPoint) throws
}

/// The Library in that window. It does not hear the Mac's own pointer, which can cross the window while the tests run.
private final class PointedView<Content: View>: NSHostingView<Content>, Pointed {
    private var inside = false
    private var ours = false

    func point(at place: NSPoint) throws {
        (window as? PointedWindow)?.pointer = place
        ours = true
        defer { ours = false; inside = true }
        let now = ProcessInfo.processInfo.systemUptime, number = window?.windowNumber ?? 0
        for area in trackingAreas where area.options.contains(.mouseMoved) {
            // As on the Mac it comes in once: SwiftUI hears no move before that, and told again it no longer says what was left.
            if !inside {
                mouseEntered(with: try XCTUnwrap(NSEvent.enterExitEvent(with: .mouseEntered, location: place, modifierFlags: [], timestamp: now,
                                                                        windowNumber: number, context: nil, eventNumber: 0,
                                                                        trackingNumber: unsafeBitCast(area, to: Int.self), userData: nil)))
            }
            mouseMoved(with: try XCTUnwrap(NSEvent.mouseEvent(with: .mouseMoved, location: place, modifierFlags: [], timestamp: now, windowNumber: number,
                                                              context: nil, eventNumber: 0, clickCount: 0, pressure: 0)))
        }
    }

    override func mouseEntered(with event: NSEvent) { if ours { super.mouseEntered(with: event) } }
    override func mouseMoved(with event: NSEvent) { if ours { super.mouseMoved(with: event) } }
    override func mouseExited(with event: NSEvent) { if ours { super.mouseExited(with: event) } }
}
