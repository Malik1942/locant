import XCTest
@testable import Locant

/// specs/library.md R193: Export is a PNG of the comparison or of every version, with numbers and dates, at twice the size.
@MainActor
final class LibraryExportTests: XCTestCase {
    private func version(_ number: Int, crop: Frame, frame: Frame) -> LibraryIndex.Version {
        LibraryIndex.Version(id: "v\(number)", number: number, date: ISO8601DateFormatter().date(from: "2026-12-11T02:1\(number):00-08:00")!,
                             imagePath: "/v\(number).png", crop: crop, frame: frame, scale: 2, captureID: "c", sidecar: URL(filePath: "/c.json"),
                             kind: .capture, diffStat: nil, files: [])
    }

    private func image(width: Int, height: Int) -> CGImage {
        let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return context.makeImage()!
    }

    func testTheLayoutPutsEachVersionUnderItsNumberAndDate() {
        let a = version(3, crop: Frame(x: 0, y: 0, w: 200, h: 100), frame: Frame(x: 20, y: 10, w: 80, h: 30))
        let b = version(5, crop: Frame(x: 0, y: 0, w: 160, h: 120), frame: Frame(x: 5, y: 30, w: 120, h: 30))
        let layout = LibraryExport.layout([(a, CGSize(width: 400, height: 200)), (b, CGSize(width: 320, height: 240))], labels: LibraryExport.labels([a, b]))
        // One cell per version, side by side, each as wide as the stage's cell, with a heading above.
        XCTAssertEqual(layout.cell, CGSize(width: 200, height: 120))
        XCTAssertEqual(layout.size, CGSize(width: LibraryExport.margin * 2 + 200 * 2 + LibraryExport.gap,
                                           height: LibraryExport.margin * 2 + LibraryExport.heading + 120))
        XCTAssertEqual(LibraryExport.labels([a, b], calendar: Calendar.current).map(\.number), ["3", "5"])
    }

    func testThePictureIsTwiceTheSizeAndCarriesNoNote() throws {
        let a = version(1, crop: Frame(x: 0, y: 0, w: 50, h: 20), frame: Frame(x: 0, y: 0, w: 50, h: 20))
        let b = version(2, crop: Frame(x: 0, y: 0, w: 50, h: 20), frame: Frame(x: 0, y: 0, w: 50, h: 20))
        let png = try XCTUnwrap(LibraryExport.png([(a, image(width: 100, height: 40)), (b, image(width: 100, height: 40))], picked: 2, dark: false))
        let decoded = try XCTUnwrap(ImageDiff.image(fromPNG: png))
        let size = LibraryExport.layout([(a, CGSize(width: 100, height: 40)), (b, CGSize(width: 100, height: 40))], labels: LibraryExport.labels([a, b])).size
        XCTAssertEqual(decoded.width, Int(size.width * 2))
        XCTAssertEqual(decoded.height, Int(size.height * 2))
        // The only words drawn are each version's number and date: the export takes no element, so no note or name can reach it.
        XCTAssertEqual(LibraryExport.labels([a, b], calendar: Calendar.current).map(\.date).count, 2)
    }

    /// R196.3: the blue number is the picked version's, as on the page. It was the last one's: with version 1 picked, the page has a
    /// blue 1 and a gray 2, and the file had them the other way round.
    func testTheBlueNumberIsThePickedOnes() throws {
        let pair = [1, 2].map { (version($0, crop: Frame(x: 0, y: 0, w: 50, h: 20), frame: Frame(x: 0, y: 0, w: 50, h: 20)), image(width: 100, height: 40)) }
        for picked in [1, 2] {
            let drawn = try XCTUnwrap(ImageDiff.image(fromPNG: try XCTUnwrap(LibraryExport.png(pair, picked: picked, dark: false))))
            let context = try XCTUnwrap(CGContext(data: nil, width: drawn.width, height: drawn.height, bitsPerComponent: 8, bytesPerRow: drawn.width * 4,
                                                  space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.draw(drawn, in: CGRect(x: 0, y: 0, width: drawn.width, height: drawn.height))
            let pixels = try XCTUnwrap(context.data).bindMemory(to: UInt8.self, capacity: drawn.width * drawn.height * 4)
            // The pictures are red, and all other words gray.
            var blue = [false, false]
            for pixel in 0..<drawn.width * drawn.height where pixels[pixel * 4] < 60 && pixels[pixel * 4 + 2] > 180 {
                blue[pixel % drawn.width < drawn.width / 2 ? 0 : 1] = true
            }
            XCTAssertEqual(blue, [picked == 1, picked == 2], "picked \(picked)")
        }
    }

    /// One version is not one of several: its picture has its date and no number, as on the page (R192).
    func testOneVersionHasNoNumber() {
        let only = version(1, crop: Frame(x: 0, y: 0, w: 50, h: 20), frame: Frame(x: 0, y: 0, w: 50, h: 20))
        let labels = LibraryExport.labels([only])
        XCTAssertEqual(labels.map(\.number), [nil])
        XCTAssertLessThan(LibraryExport.headingWidth(labels[0]), LibraryExport.headingWidth(("1", labels[0].date)))
    }

    /// A small element's cell is narrower than its number and date, which then ran into the next one's.
    func testANarrowElementsColumnsAreAsWideAsTheirHeadings() throws {
        let a = version(1, crop: Frame(x: 0, y: 0, w: 50, h: 20), frame: Frame(x: 0, y: 0, w: 50, h: 20))
        let b = version(2, crop: Frame(x: 0, y: 0, w: 50, h: 20), frame: Frame(x: 0, y: 0, w: 50, h: 20))
        let now = try XCTUnwrap(ISO8601DateFormatter().date(from: "2027-01-11T09:00:00-08:00")), locale = Locale(identifier: "en_US")
        let labels = LibraryExport.labels([a, b], now: now, locale: locale)
        XCTAssertTrue(labels[0].date.contains("2026"))
        let layout = LibraryExport.layout([(a, CGSize(width: 100, height: 40)), (b, CGSize(width: 100, height: 40))], labels: labels)
        let widest = labels.map(LibraryExport.headingWidth).max()!
        XCTAssertGreaterThan(widest, 150)
        XCTAssertEqual(layout.column, widest)
        XCTAssertEqual(layout.cell.width, 50, "the pictures keep their size")
        XCTAssertEqual(layout.size.width, LibraryExport.margin * 2 + widest * 2 + LibraryExport.gap)
    }
}
