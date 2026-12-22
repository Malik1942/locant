import AppKit
import XCTest
@testable import Locant

/// specs/annotate.md R217: one PNG with every mark's picture, each with its number at its top left, outside the picture,
/// in order, on the light ground; pictures keep their captured size until the sheet passes the limit.
final class MarkSheetTests: XCTestCase {
    private let button = CGSize(width: 120, height: 32)
    private let card = CGSize(width: 360, height: 220)
    private let panel = CGSize(width: 900, height: 600)

    func testEachNumberSitsLeftOfItsPictureOutsideItAtItsTop() {
        let layout = MarkSheet.layout(sizes: [button, card, panel])
        for cell in layout.cells {
            XCTAssertLessThan(cell.number.maxX, cell.picture.minX)
            XCTAssertEqual(cell.number.minY, cell.picture.minY)
            XCTAssertFalse(cell.number.intersects(cell.picture))
        }
    }

    func testPicturesKeepTheirSizeInPoints() {
        let sizes = [button, card, panel, button]
        let layout = MarkSheet.layout(sizes: sizes)
        XCTAssertEqual(layout.cells.map(\.picture.size), sizes)
    }

    func testTheCellsReadInOrderLeftToRightThenDown() {
        let layout = MarkSheet.layout(sizes: Array(repeating: card, count: 7))
        for (a, b) in zip(layout.cells, layout.cells.dropFirst()) {
            let sameRow = a.picture.minY == b.picture.minY
            XCTAssertTrue(sameRow ? b.picture.minX > a.picture.maxX : b.picture.minY >= a.picture.maxY)
        }
    }

    func testNoCellsOverlapAndAllAreInsideTheSheet() {
        let layout = MarkSheet.layout(sizes: [panel, button, card, card, button, panel, card, button])
        let sheet = CGRect(origin: .zero, size: layout.size)
        let boxes = layout.cells.map { $0.number.union($0.picture) }
        for (i, a) in boxes.enumerated() {
            XCTAssertTrue(sheet.contains(a))
            for b in boxes[(i + 1)...] { XCTAssertFalse(a.intersects(b)) }
        }
    }

    func testTwelveMarksMakeASheetNearSquareNotOneLongColumn() {
        let layout = MarkSheet.layout(sizes: Array(repeating: card, count: 12))
        let ratio = layout.size.width / layout.size.height
        XCTAssertGreaterThan(ratio, 0.5)
        XCTAssertLessThan(ratio, 2)
    }

    func testAPictureWiderThanTheRowGetsARowOfItsOwn() {
        let wide = CGSize(width: 2400, height: 40)
        let layout = MarkSheet.layout(sizes: [button, wide, button])
        XCTAssertGreaterThanOrEqual(layout.cells[1].picture.minY, layout.cells[0].picture.maxY)
        XCTAssertGreaterThanOrEqual(layout.cells[2].picture.minY, layout.cells[1].picture.maxY)
        XCTAssertGreaterThanOrEqual(layout.size.width, wide.width)
    }

    func testUnderTheLimitPicturesKeepTheirCapturedPixels() {
        XCTAssertEqual(MarkSheet.scale(sheet: CGSize(width: 800, height: 600), captured: 2, limit: 4000), 2)
    }

    func testPastTheLimitEverythingShrinksTogether() {
        let scale = MarkSheet.scale(sheet: CGSize(width: 3000, height: 1000), captured: 2, limit: 4000)
        XCTAssertEqual(scale * 3000, 4000, accuracy: 0.001)
    }

    func testTheSheetIsAPNGOnTheLightGroundAtTheCapturedScale() throws {
        let pictures = [solid(.systemRed, button), solid(.systemGreen, card)].enumerated().map { i, image in
            MarkSheet.Picture(number: i + 1, image: image, size: i == 0 ? button : card)
        }
        let png = try XCTUnwrap(MarkSheet.png(pictures, limit: 4000))
        let rep = try XCTUnwrap(NSBitmapImageRep(data: png))
        let layout = MarkSheet.layout(sizes: [button, card])
        XCTAssertEqual(rep.pixelsWide, Int((layout.size.width * 2).rounded()))
        XCTAssertEqual(rep.pixelsHigh, Int((layout.size.height * 2).rounded()))
        XCTAssertEqual(rep.colorSpace.colorSpaceModel, .rgb)
        XCTAssertEqual(pixel(rep, x: 1, y: 1), [0xF5, 0xF5, 0xF7])
        let inRed = layout.cells[0].picture
        let red = pixel(rep, x: Int(inRed.midX * 2), y: Int(inRed.midY * 2))
        XCTAssertGreaterThan(red[0], 200)
        XCTAssertLessThan(red[1], 100)
    }

    func testEachPictureHasAHairlineEdgeSoALightPictureDoesNotMeltIntoTheGround() throws {
        let white = solid(.white, card)
        let pictures = (1...3).map { MarkSheet.Picture(number: $0, image: white, size: card) }
        let png = try XCTUnwrap(MarkSheet.png(pictures, limit: 4000))
        let rep = try XCTUnwrap(NSBitmapImageRep(data: png))
        for cell in MarkSheet.layout(sizes: [card, card, card]).cells {
            let picture = cell.picture
            XCTAssertEqual(pixel(rep, x: Int(picture.midX * 2), y: Int(picture.minY * 2) - 1), [0xD2, 0xD2, 0xD7])
            XCTAssertEqual(pixel(rep, x: Int(picture.midX * 2), y: Int(picture.midY * 2)), [0xFF, 0xFF, 0xFF])
        }
    }

    func testNoPicturesMakeNoSheet() {
        XCTAssertNil(MarkSheet.png([], limit: 4000))
    }

    /// The stored red, green, and blue: `colorAt` hands back a converted color.
    private func pixel(_ rep: NSBitmapImageRep, x: Int, y: Int) -> [Int] {
        var values = [Int](repeating: 0, count: rep.samplesPerPixel)
        rep.getPixel(&values, atX: x, y: y)
        return Array(values.prefix(3))
    }

    private func solid(_ color: NSColor, _ size: CGSize) -> CGImage {
        let context = CGContext(data: nil, width: Int(size.width * 2), height: Int(size.height * 2), bitsPerComponent: 8,
                                bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.setFillColor(color.usingColorSpace(.sRGB)!.cgColor)
        context.fill(CGRect(x: 0, y: 0, width: size.width * 2, height: size.height * 2))
        return context.makeImage()!
    }
}
