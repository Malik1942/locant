import AppKit
import XCTest
@testable import Locant

/// specs/claude-simulator.md: a simulator that reaches the Mac as a picture, in Claude's simulator pane. The
/// accessibility tree is the one read there on Dec 27, 2026; the pictures are drawn.
final class StreamedScreenTests: XCTestCase {
    // MARK: Claude's three groups

    private static let phone = Frame(x: 1037, y: 242, w: 289, h: 629)

    private static func group(_ classes: [String], subrole: String = "AXEmptyGroup", title: String? = nil, frame: Frame = phone,
                              childCount: Int = 0) -> AttributeSet {
        AttributeSet(role: "AXGroup", subrole: subrole, title: title, frame: frame, childCount: childCount, domId: "", domClasses: classes)
    }

    private static let picture = group(["absolute", "z-0"])
    private static let surface = group(["absolute", "z-20"], subrole: "AXWebApplication", title: "iPhone 17 Pro touch surface. Type to send keystrokes")
    private static let overlay = group(["pointer-events-none", "absolute"])
    private let groups = [picture, surface, overlay]

    private func recognized(_ hit: AttributeSet, among siblings: [AttributeSet]? = nil, booted: [String] = ["iPhone 17 Pro"]) -> Frame? {
        HitRefiner.streamedScreen(for: hit, siblings: { siblings ?? self.groups }, booted: { booted })
    }

    // MARK: R270, recognizing it

    func testAnyOfTheThreeGroupsIsTheSimulatorsPicture() {
        for hit in groups { XCTAssertEqual(recognized(hit), Self.phone, "\(hit.domClasses ?? [])") }
    }

    func testTheNameOfABootedSimulatorIsWhatTells() {
        XCTAssertNil(recognized(Self.picture, booted: ["iPad Air"]), "no booted simulator has the name")
        XCTAssertNil(recognized(Self.picture, booted: []))
        XCTAssertNil(recognized(Self.picture, booted: [""]), "a name that is empty names nothing")
        var translated = Self.surface
        translated.title = "iPhone 17 Pro 触控区域。输入即可发送按键"
        XCTAssertEqual(recognized(Self.picture, among: [Self.picture, translated]), Self.phone, "the rest of the title is translated")
        var described = Self.surface
        described.title = nil
        described.description = "iPhone 17 Pro touch surface"
        XCTAssertEqual(recognized(described, among: [described]), Self.phone)
    }

    func testAnotherGroupIsNoSimulator() {
        XCTAssertNil(recognized(Self.picture, among: [Self.picture, Self.overlay]), "no web application among them")
        var moved = Self.surface
        moved.frame = Frame(x: 1037, y: 242, w: 289, h: 700)
        XCTAssertNil(recognized(Self.picture, among: [Self.picture, moved]), "the web application is somewhere else")
        XCTAssertNil(recognized(Self.group([], childCount: 3)), "a group that lists what it holds answers for itself")
        var native = Self.picture
        native.domId = nil
        native.domClasses = nil
        XCTAssertNil(recognized(native), "not in a web page")
        var small = Self.surface
        small.frame = Frame(x: 0, y: 0, w: 99, h: 200)
        XCTAssertNil(recognized(small, among: [small]), "too small to point into")
        var button = Self.surface
        button.role = "AXButton"
        XCTAssertNil(recognized(button, among: [button]))
    }

    /// Every hover over a web page passes here, so nothing more is read unless the hit could be the picture.
    func testNothingMoreIsReadForAnOrdinaryHit() {
        let listing = Self.group([], childCount: 3)
        XCTAssertNil(HitRefiner.streamedScreen(for: listing, siblings: { XCTFail("siblings read"); return [] }, booted: { XCTFail("simulators read"); return [] }))
        XCTAssertNil(HitRefiner.streamedScreen(for: Self.picture, siblings: { [Self.picture] }, booted: { XCTFail("simulators read"); return [] }))
        XCTAssertEqual(HitRefiner.streamedScreen(for: Self.surface, siblings: { XCTFail("siblings read"); return [] }, booted: { ["iPhone 17 Pro"] }), Self.phone)
    }

    private actor Reads: ElementProvider {
        let snapshot: ElementSnapshot
        private(set) var count = 0
        init(_ snapshot: ElementSnapshot) { self.snapshot = snapshot }
        func snapshot(at point: CGPoint) async -> ElementSnapshot? {
            count += 1
            return snapshot
        }
    }

    /// R3 reads an empty group again and again, waiting for its tree. The picture has none to wait for.
    func testThePictureIsNotReadAgainAsATreeStillToBeBuilt() async {
        let reads = Reads(ElementSnapshot(element: Self.picture, ancestors: [], streamedScreen: Self.phone))
        let found = await ElementResolver.snapshotWithRetry(at: .zero, using: reads, retries: 3, delay: .zero)
        XCTAssertEqual(found?.streamedScreen, Self.phone)
        let count = await reads.count
        XCTAssertEqual(count, 1)
    }

    // MARK: Drawn pictures

    /// A 300 by 640 pt phone at 2x whose top left corner is at 100, 50. Everything is drawn in global points.
    @MainActor
    private final class Phone {
        static let frame = CGRect(x: 100, y: 50, width: 300, height: 640)
        private let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 600, pixelsHigh: 1280, bitsPerSample: 8, samplesPerPixel: 4,
                                           hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        private(set) var lines: [TextLine] = []
        private var sample: PixelGrid?

        init(background: NSColor = NSColor(white: 0.95, alpha: 1)) {
            rep.size = Phone.frame.size
            draw {
                background.setFill()
                Phone.frame.fill()
            }
        }

        private func draw(_ body: () -> Void) {
            sample = nil
            NSGraphicsContext.saveGraphicsState()
            defer { NSGraphicsContext.restoreGraphicsState() }
            let context = NSGraphicsContext(bitmapImageRep: rep)!.cgContext
            context.translateBy(x: 0, y: Phone.frame.height)
            context.scaleBy(x: 1, y: -1)
            context.translateBy(x: -Phone.frame.minX, y: -Phone.frame.minY)
            NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
            body()
        }

        func box(_ rect: CGRect, radius: CGFloat = 0, _ color: NSColor) {
            draw {
                color.setFill()
                NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
            }
        }

        func gradient(_ rect: CGRect, radius: CGFloat, from top: NSColor, to bottom: NSColor) {
            draw { NSGradient(starting: top, ending: bottom)!.draw(in: NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius), angle: 90) }
        }

        /// A line of text, and the line as it is read: its box is the one drawn.
        @discardableResult
        func text(_ text: String, at origin: CGPoint, size: CGFloat = 12, _ color: NSColor = .black) -> TextLine {
            let drawn = NSAttributedString(string: text, attributes: [.font: NSFont.systemFont(ofSize: size), .foregroundColor: color])
            draw { drawn.draw(at: origin) }
            let line = TextLine(text: text, frame: Frame(CGRect(origin: origin, size: drawn.size())))
            lines.append(line)
            return line
        }

        /// An icon thinner than any shape: three bars of 2 pt, 2 pt apart, 14 pt wide and tall.
        @discardableResult
        func icon(at origin: CGPoint, _ color: NSColor = .black) -> CGRect {
            for (index, height) in [CGFloat(8), 14, 10].enumerated() {
                box(CGRect(x: origin.x + CGFloat(index) * 4, y: origin.y + (14 - height) / 2, width: 2, height: height), color)
            }
            return CGRect(x: origin.x, y: origin.y, width: 10, height: 14)
        }

        func grid() -> PixelGrid {
            let grid = sample ?? PixelGrid(image: rep.cgImage!, frame: Phone.frame, scale: 2, generation: 1)!
            sample = grid
            return grid
        }

        /// The snapshot there: Claude's picture, in a page as large as the window.
        var snapshot: ElementSnapshot {
            ElementSnapshot(element: StreamedScreenTests.group(["absolute", "z-0"], frame: Frame(Phone.frame)),
                            ancestors: [StreamedScreenTests.group(["bezel"], frame: Frame(Phone.frame.insetBy(dx: -12, dy: -12)), childCount: 3),
                                        AttributeSet(role: "AXWindow", title: "Claude", frame: Frame(x: 0, y: 0, w: 1500, h: 850), childCount: 1)],
                            streamedScreen: Frame(Phone.frame))
        }

        /// Hover's ladder at a point, with the lines drawn, or with `lines`.
        func ladder(_ x: CGFloat, _ y: CGFloat, lines: [TextLine]? = nil) async -> [ResolvedElement?] {
            await ShapeLookup.levels(for: snapshot, at: CGPoint(x: x, y: y), in: grid(), bound: Phone.frame, memo: ShapeLookup.Memo(),
                                     holding: nil, lines: lines ?? self.lines).levels
        }
    }

    private func assertFrame(_ found: ResolvedElement??, _ expected: CGRect, within slack: CGFloat = 1.5, _ message: String = "",
                             file: StaticString = #filePath, line: UInt = #line) {
        guard let element = found ?? nil else { return XCTFail("nothing there; expected \(expected) \(message)", file: file, line: line) }
        let rect = element.frame.cgRect
        for (a, b) in [(rect.minX, expected.minX), (rect.minY, expected.minY), (rect.maxX, expected.maxX), (rect.maxY, expected.maxY)] {
            XCTAssertEqual(a, b, accuracy: slack, "\(rect) vs \(expected) \(message)", file: file, line: line)
        }
    }

    private let card = CGRect(x: 120, y: 100, width: 260, height: 160)

    // MARK: R273, drawings

    @MainActor
    func testAnIconsStrokesAreOneDrawingAndTwoIconsAreTwo() {
        let phone = Phone()
        let first = phone.icon(at: CGPoint(x: 150, y: 200)), second = phone.icon(at: CGPoint(x: 170, y: 200))
        let drawings = phone.grid().drawings(in: Phone.frame).sorted { $0.minX < $1.minX }
        XCTAssertEqual(drawings.count, 2, "\(drawings)")
        for (found, icon) in zip(drawings, [first, second]) {
            XCTAssertTrue(found.contains(icon) && found.insetBy(dx: 1, dy: 1).width <= icon.width, "\(found) vs \(icon)")
        }
    }

    @MainActor
    func testSpecksDividersAndWhatSpansTheScreenAreNoDrawings() {
        let phone = Phone()
        phone.box(CGRect(x: 150, y: 200, width: 3, height: 3), .black)       // a speck
        phone.box(CGRect(x: 150, y: 300, width: 200, height: 0.5), .black)   // a divider
        phone.box(CGRect(x: 100, y: 400, width: 300, height: 60), .black)    // a bar from side to side
        XCTAssertEqual(phone.grid().drawings(in: Phone.frame), [])
        phone.box(CGRect(x: 150, y: 500, width: 8, height: 8), .black)
        XCTAssertEqual(phone.grid().drawings(in: Phone.frame).count, 1)
        XCTAssertEqual(phone.grid().drawings(in: CGRect(x: 100, y: 50, width: 300, height: 400)), [], "looked for in the bound only")
    }

    // MARK: R272, what the pointer lands on

    /// What was reported: from the text on a card the smallest thing was the card.
    @MainActor
    func testALineOfTextOnACardIsItselfAndTheCardIsNext() async throws {
        let phone = Phone()
        phone.box(card, radius: 16, .white)
        let title = phone.text("Oven timer", at: CGPoint(x: 140, y: 120))
        phone.text("Ten minutes", at: CGPoint(x: 140, y: 170))
        let ladder = await phone.ladder(160, 128)
        let first = try XCTUnwrap(ladder.first ?? nil)
        XCTAssertEqual(first.role, "staticText")
        XCTAssertEqual(first.rawRole, ElementResolver.textRawRole)
        XCTAssertEqual(first.label, "Oven timer")
        XCTAssertEqual(first.path.map(\.role), ["staticText"], "the groups above it are Claude's page, not the app's")
        assertFrame(first, title.frame.cgRect.insetBy(dx: -2, dy: -2), within: 0.01)
        assertFrame(ladder[1], card)
        XCTAssertEqual(ladder[1]?.rawRole, ElementResolver.shapeRawRole)
        XCTAssertEqual(ladder[1]?.path.map(\.role), ["cluster"])
        XCTAssertEqual(ladder[1]?.members, [ElementMember(role: "staticText", label: "Oven timer", identifier: nil),
                                            ElementMember(role: "staticText", label: "Ten minutes", identifier: nil)])
        assertFrame(ladder[2], Phone.frame, within: 0.01, "then the phone, and Claude's page as before")
        XCTAssertEqual(ladder.last??.role, "window")
    }

    @MainActor
    func testAButtonIsOneThingFromItsWordsItsIconAndItsPadding() async {
        let phone = Phone()
        phone.box(card, radius: 16, .white)
        phone.text("Cook with a friend", at: CGPoint(x: 140, y: 115))
        phone.text("and share the list", at: CGPoint(x: 140, y: 135))
        let button = CGRect(x: 140, y: 190, width: 220, height: 32)
        phone.box(button, radius: 16, .systemYellow)
        phone.icon(at: CGPoint(x: 170, y: 199))
        phone.text("Invite by message", at: CGPoint(x: 196, y: 198))
        for (x, y, what) in [(230.0, 206.0, "words"), (171, 206, "a stroke of the icon"), (177, 206, "between two strokes"), (340, 206, "padding")] {
            let ladder = await phone.ladder(x, y)
            assertFrame(ladder.first, button, what)
            XCTAssertEqual(ladder.first??.members?.map(\.label), ["Invite by message"], what)
            assertFrame(ladder[1], card, what)
        }
    }

    @MainActor
    func testARoundButtonWithAnIconIsOneThingFromTheIcon() async {
        let phone = Phone()
        phone.box(card, radius: 16, .white)
        let button = CGRect(x: 200, y: 140, width: 60, height: 60)
        phone.box(button, radius: 30, .systemYellow)
        phone.icon(at: CGPoint(x: 225, y: 163))
        for (x, y, what) in [(226.0, 170.0, "a stroke"), (228, 170, "between two strokes"), (210, 170, "the fill")] {
            let ladder = await phone.ladder(x, y)
            assertFrame(ladder.first, button, what)
            XCTAssertEqual(ladder.first??.members, [], what)
            assertFrame(ladder[1], card, what)
        }
    }

    /// The lines are read a moment after the pointer arrives, and an icon needs none.
    @MainActor
    func testAnIconIsFoundBeforeTheLinesLand() async {
        let phone = Phone()
        phone.box(card, radius: 16, .white)
        phone.text("Oven timer", at: CGPoint(x: 140, y: 120))
        let icon = phone.icon(at: CGPoint(x: 340, y: 120))
        let ladder = await phone.ladder(344, 127, lines: [])
        assertFrame(ladder.first, icon)
        assertFrame(ladder[1], card)
    }

    @MainActor
    func testALargeCardWithOneLineIsNoButton() async {
        let phone = Phone()
        phone.box(card, radius: 16, .white)
        phone.text("Oven timer", at: CGPoint(x: 140, y: 120))
        let ladder = await phone.ladder(160, 128)
        XCTAssertEqual(ladder.first??.label, "Oven timer")
        assertFrame(ladder[1], card)
    }

    @MainActor
    func testEachIconOfACapsuleStaysOnItsOwn() async {
        let phone = Phone()
        let capsule = CGRect(x: 180, y: 300, width: 140, height: 40)
        phone.box(capsule, radius: 20, .white)
        let icons = [205.0, 245, 285].map { phone.icon(at: CGPoint(x: $0, y: 313)) }
        for icon in icons {
            let ladder = await phone.ladder(icon.midX, icon.midY)
            assertFrame(ladder.first, icon)
            assertFrame(ladder[1], capsule)
        }
    }

    /// A message field, a small player, a list row: one line of text, and controls of their own beside it. ⌥ only
    /// goes outward, so an icon the bar swallowed could not be pointed at.
    @MainActor
    func testAnIconOfABarWithOneLineAndMoreOnItStaysOnItsOwn() async {
        let phone = Phone()
        let bar = CGRect(x: 120, y: 300, width: 260, height: 40)
        phone.box(bar, radius: 20, .white)
        let plus = phone.icon(at: CGPoint(x: 134, y: 313)), microphone = phone.icon(at: CGPoint(x: 354, y: 313))
        phone.text("Message", at: CGPoint(x: 154, y: 312))
        for icon in [plus, microphone] {
            let ladder = await phone.ladder(icon.midX, icon.midY)
            assertFrame(ladder.first, icon)
            assertFrame(ladder[1], bar)
        }
        assertFrame(await phone.ladder(170, 320).first, bar, "its words")
        assertFrame(await phone.ladder(280, 320).first, bar, "its fill")
    }

    /// The same with nothing but the words and an icon after them: a list row and its chevron.
    @MainActor
    func testAnIconAfterTheWordsStaysOnItsOwn() async {
        let phone = Phone()
        let row = CGRect(x: 120, y: 300, width: 260, height: 40)
        phone.box(row, radius: 12, .white)
        phone.text("Notifications", at: CGPoint(x: 134, y: 312))
        let chevron = phone.icon(at: CGPoint(x: 354, y: 313))
        let ladder = await phone.ladder(chevron.midX, chevron.midY)
        assertFrame(ladder.first, chevron)
        assertFrame(ladder[1], row)
        assertFrame(await phone.ladder(160, 320).first, row, "its words")
    }

    /// The most common color under the pointer decides the shape, so a card's own blank area is the card.
    @MainActor
    func testACardFromItsBlankAreaIsTheCard() async {
        let phone = Phone()
        phone.box(card, radius: 16, .white)
        phone.text("Oven timer", at: CGPoint(x: 140, y: 120))
        assertFrame(await phone.ladder(300, 220).first, card)
    }

    @MainActor
    func testABlankBackgroundIsThePhone() async {
        let phone = Phone()
        phone.box(card, radius: 16, .white)
        let ladder = await phone.ladder(250, 500)
        XCTAssertEqual(ladder, HitRefiner.selectionLevels(for: phone.snapshot, at: CGPoint(x: 250, y: 500)))
        assertFrame(ladder.first, Phone.frame, within: 0.01)
    }

    /// The strokes of a line are drawn too, a word or two at a time. Just past the box Vision gives, which can start
    /// 2 pt below the strokes (measured), the pointer is on the card, not on half a line.
    @MainActor
    func testNoPieceOfALineIsEverLandedOn() async throws {
        let phone = Phone()
        phone.box(card, radius: 16, .white)
        let line = phone.text("Move the list to next weekend.", at: CGPoint(x: 140, y: 150))
        let strokes = try XCTUnwrap(phone.grid().edgeBounds(inside: line.frame.cgRect))
        let read = TextLine(text: line.text, frame: Frame(strokes.offsetBy(dx: 0, dy: 2)))
        for y in stride(from: strokes.minY - 3, through: strokes.maxY + 5, by: 0.5) {
            let first = await phone.ladder(160, y, lines: [read]).first ?? nil
            guard first?.role != "staticText" else { continue }
            assertFrame(first, card, "\(y - strokes.minY) pt below the strokes' top")
        }
    }

    // MARK: R274, an outline

    /// An app icon: its gradient has no color of its own, so a fill in it is a band that ends where the color has
    /// drifted. The icon is found by what is drawn, its edge.
    @MainActor
    func testAGradientIsFoundByItsEdgeAndNotInBands() async {
        let phone = Phone(background: NSColor(white: 0.1, alpha: 1))
        let icon = CGRect(x: 210, y: 200, width: 80, height: 80)
        phone.gradient(icon, radius: 18, from: NSColor(srgbRed: 0.75, green: 0.4, blue: 1, alpha: 1), to: NSColor(srgbRed: 0.1, green: 0, blue: 0.5, alpha: 1))
        for y in [212.0, 240, 268] { assertFrame(await phone.ladder(250, y).first, icon, "\(y)") }
    }

    // MARK: R275, ⌥

    @MainActor
    func testASliderIsNextFromItsKnobAndFirstFromItsTrack() async {
        let phone = Phone()
        phone.box(card, radius: 16, .white)
        phone.text("Oven timer", at: CGPoint(x: 140, y: 120))
        phone.box(CGRect(x: 140, y: 178, width: 220, height: 4), radius: 2, .systemIndigo)
        let knob = CGRect(x: 235, y: 170, width: 26, height: 20)
        phone.box(knob, radius: 10, NSColor(white: 0.8, alpha: 1))
        let slider = CGRect(x: 140, y: 170, width: 220, height: 20)
        let fromKnob = await phone.ladder(248, 180)
        assertFrame(fromKnob[0], knob)
        assertFrame(fromKnob[1], slider)
        assertFrame(fromKnob[2], card)
        let fromTrack = await phone.ladder(160, 180)
        assertFrame(fromTrack[0], slider)
        assertFrame(fromTrack[1], card)
    }

    /// Each rung holds the one before and none repeats: ⌥ always moves the outline.
    @MainActor
    func testEachLevelHoldsTheOneBeforeIt() async {
        let phone = Phone()
        phone.box(card, radius: 16, .white)
        phone.text("Oven timer", at: CGPoint(x: 140, y: 120))
        phone.box(CGRect(x: 140, y: 160, width: 220, height: 40), radius: 20, NSColor(white: 0.88, alpha: 1))
        phone.box(CGRect(x: 142, y: 162, width: 70, height: 36), radius: 18, .white)
        phone.text("Off", at: CGPoint(x: 165, y: 172))
        phone.text("High", at: CGPoint(x: 300, y: 172))
        for (x, y) in [(172.0, 180.0), (310, 180), (250, 180), (160, 128), (300, 230)] {
            let frames = await phone.ladder(x, y).compactMap { $0?.frame }
            XCTAssertGreaterThan(frames.count, 2)
            for (inner, outer) in zip(frames, frames.dropFirst()) {
                XCTAssertTrue(HitRefiner.holds(outer.cgRect, inner.cgRect), "\(outer) holds \(inner)")
                XCTAssertFalse(HitRefiner.matches(outer, inner, within: HitRefiner.shapeMerge), "\(outer) and \(inner) are one")
            }
        }
    }

    /// Annotate reads a live screen again and again, and a line's box can move by a fraction.
    @MainActor
    func testALineReadAgainKeepsTheLevel() async {
        let phone = Phone()
        phone.box(card, radius: 16, .white)
        let title = phone.text("Oven timer", at: CGPoint(x: 140, y: 120))
        let old = await phone.ladder(160, 128)
        var moved = title
        moved.frame.x += 0.4
        let new = await phone.ladder(160, 128, lines: [moved])
        XCTAssertNotEqual(old.first??.frame, new.first??.frame)
        XCTAssertEqual(HitRefiner.nextLevel(1, from: old, in: phone.snapshot, to: new, in: phone.snapshot), 1)
    }

    // MARK: Everything else

    /// Snap and Text hand over no lines, and keep the ladder of shapes.
    @MainActor
    func testWithoutLinesTheLadderIsTheOneOfShapes() async {
        let phone = Phone()
        phone.box(card, radius: 16, .white)
        phone.text("Oven timer", at: CGPoint(x: 140, y: 120))
        let point = CGPoint(x: 160, y: 128)
        let ladder = await ShapeLookup.levels(for: phone.snapshot, at: point, in: phone.grid(), bound: Phone.frame, memo: ShapeLookup.Memo(), holding: nil).levels
        var shapes = ShapeLookup(grid: phone.grid(), bound: Phone.frame, memo: ShapeLookup.Memo())
        XCTAssertEqual(ladder, HitRefiner.selectionLevels(for: phone.snapshot, at: point, shapes: &shapes, holding: nil))
        assertFrame(ladder.first, card)
    }
}
