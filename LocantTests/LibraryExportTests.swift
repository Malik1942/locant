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

    /// SwiftUI draws nothing past 16,384 pixels on a side, and Export then said that the file could not be saved, and not why: six
    /// versions 1,400 pt wide were enough (Dec 28, 2026).
    func testARowTooLongForTwiceTheSizeIsSmaller() throws {
        let frame = Frame(x: 0, y: 0, w: 1400, h: 20)
        let row = (1...6).map { (version($0, crop: frame, frame: frame), image(width: 2800, height: 40)) }
        let png = try XCTUnwrap(LibraryExport.png(row, picked: 6, dark: false))
        let drawn = try XCTUnwrap(ImageDiff.image(fromPNG: png))
        XCTAssertEqual(drawn.width, 16384)
        // The last picture is there: red, up to the margin.
        let place = NSBitmapImageRep(cgImage: drawn), scale = CGFloat(drawn.width) / CGFloat(64 + 1400 * 6 + 24 * 5)
        let color = try XCTUnwrap(place.colorAt(x: drawn.width - Int(40 * scale), y: Int((LibraryExport.margin + LibraryExport.heading + 10) * scale)))
        XCTAssertGreaterThan(color.redComponent, 0.9)
        XCTAssertLessThan(color.greenComponent, 0.3)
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

    /// R193: the file has the element's name, short enough to read and for macOS to write. Names come from pages: 20 of Malik's 79 were
    /// longer than 60 characters, and the longest made a file name of 299, which macOS refused (Dec 28, 2026).
    func testTheFilesNameIsCutBetweenWords() throws {
        XCTAssertEqual(LibraryExport.fileName("Save button", numbers: [1]), "Save button.png")
        XCTAssertEqual(LibraryExport.fileName("Save button", numbers: [3, 4]), "Save button 3-4.png")
        let sixty = String(repeating: "abcd ", count: 11) + "abcde"
        XCTAssertEqual(LibraryExport.fileName(sixty, numbers: [1]), "\(sixty).png")
        XCTAssertEqual(LibraryExport.fileName(sixty + " and more", numbers: [1]), "\(sixty).png")
        XCTAssertEqual(LibraryExport.fileName("A desk by a window, with a laptop, a lamp, two cups, and, beside them, a cat", numbers: [1, 2]),
                       "A desk by a window, with a laptop, a lamp, two cups, and 1-2.png")
        // Nothing to cut between, or too early to be worth it.
        let chinese = String(repeating: "很长的名字", count: 20)
        XCTAssertEqual(LibraryExport.fileName(chinese, numbers: [1]), "\(chinese.prefix(60)).png")
        let address = "See example.com/" + String(repeating: "a", count: 90)
        XCTAssertEqual(LibraryExport.fileName(address, numbers: [1]), "\(address.prefix(60)).png")
        // macOS counts bytes, and one character can be many.
        let folder = FileManager.default.temporaryDirectory.appending(path: "export-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        for name in [String(repeating: "👨‍👩‍👧‍👦", count: 80), String(repeating: "क्षि", count: 80), String(repeating: "é", count: 300)] {
            let made = LibraryExport.fileName(name, numbers: [3, 4])
            XCTAssertTrue(made.hasSuffix(" 3-4.png"), made)
            XCTAssertNoThrow(try Data().write(to: folder.appending(path: made), options: .atomic), "\(made.utf8.count) bytes")
        }
    }

    /// R193: an export that fails says so. Nothing did: the save panel closed and there was no file (Dec 28, 2026).
    func testAnExportThatFailsSaysSo() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "export-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let good = folder.appending(path: "Save button.png")
        XCTAssertNil(LibraryExport.write(Data([1]), to: good))
        XCTAssertEqual(try Data(contentsOf: good), Data([1]))
        let refused = try XCTUnwrap(LibraryExport.write(Data([1]), to: folder.appending(path: "\(String(repeating: "a", count: 300)).png")))
        XCTAssertTrue(refused.messageText.contains("aaa"), refused.messageText)
        // A version's own picture that is gone, and one that is not a picture.
        for (name, path) in [("gone.png", folder.appending(path: "gone.png")), ("Save button.png", good)] {
            let alert = LibraryExport.unreadable(path.path(percentEncoded: false))
            XCTAssertTrue(alert.messageText.contains(name), alert.messageText)
        }
    }
}
