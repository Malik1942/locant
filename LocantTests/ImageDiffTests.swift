import AppKit
import XCTest
@testable import Locant

final class ImageDiffTests: XCTestCase {
    /// A solid image with an optional block of another color.
    private func image(width: Int = 40, height: Int = 40, fill: (r: UInt8, g: UInt8, b: UInt8) = (200, 200, 200),
                       block: (x: Int, y: Int, w: Int, h: Int, r: UInt8, g: UInt8, b: UInt8)? = nil) -> CGImage {
        var bytes = [UInt8](repeating: 255, count: width * height * 4)
        for y in 0..<height {
            for x in 0..<width {
                let i = (y * width + x) * 4
                var (r, g, b) = fill
                if let block, x >= block.x, x < block.x + block.w, y >= block.y, y < block.y + block.h { (r, g, b) = (block.r, block.g, block.b) }
                bytes[i] = r; bytes[i + 1] = g; bytes[i + 2] = b
            }
        }
        let context = CGContext(data: &bytes, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        return context.makeImage()!
    }

    private func png(_ image: CGImage) -> Data {
        NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])!
    }

    // 1
    func testSameImageIsNoChange() {
        let a = image()
        XCTAssertFalse(ImageDiff.differs(a, image()))
        XCTAssertFalse(ImageDiff.differs(png: png(a), png: png(image())))
    }

    // 2
    func testMovedBlockIsAChange() {
        let a = image(block: (5, 5, 10, 10, 20, 20, 20))
        let b = image(block: (15, 5, 10, 10, 20, 20, 20))
        XCTAssertTrue(ImageDiff.differs(a, b))
        XCTAssertTrue(ImageDiff.differs(png: png(a), png: png(b)))
    }

    // 3
    func testAFewPixelsAreNotAChange() {
        // 4 of 1600 pixels (0.25%) is under the 0.5% line: a caret, not an edit.
        let a = image()
        let b = image(block: (10, 10, 2, 2, 0, 0, 0))
        XCTAssertFalse(ImageDiff.differs(a, b))
    }

    // 4
    func testSubtleShadeIsNotAChange() {
        XCTAssertFalse(ImageDiff.differs(image(fill: (200, 200, 200)), image(fill: (210, 190, 205))))
        XCTAssertTrue(ImageDiff.differs(image(fill: (200, 200, 200)), image(fill: (150, 200, 200))))
    }

    // 5
    func testSizeChangeIsAChange() {
        XCTAssertTrue(ImageDiff.differs(image(width: 40, height: 40), image(width: 40, height: 41)))
    }

    // 6
    func testUnreadableDataIsAChange() {
        XCTAssertTrue(ImageDiff.differs(png: Data([1, 2, 3]), png: png(image())))
    }

    // MARK: Over the element's frame (specs/library.md R206)

    private func picture(_ image: CGImage, crop: CGRect = CGRect(x: 0, y: 0, width: 100, height: 100),
                         element: CGRect = CGRect(x: 30, y: 30, width: 40, height: 40)) -> ImageDiff.Picture {
        ImageDiff.Picture(image: image, crop: crop, element: element)
    }

    // 7: a change in the padding around the element is not a version of it.
    func testOnlyTheElementsFrameIsCompared() {
        let before = picture(image(width: 100, height: 100))
        XCTAssertFalse(ImageDiff.elementDiffers(before, picture(image(width: 100, height: 100, block: (0, 0, 25, 100, 20, 20, 20)))), "a neighbor changed")
        XCTAssertTrue(ImageDiff.elementDiffers(before, picture(image(width: 100, height: 100, block: (35, 35, 20, 20, 20, 20, 20)))))
    }

    // 8: each picture is cut by its own crop, so a crop clamped to another window edge still lines up.
    func testEachPictureIsCutByItsOwnCrop() {
        let element = CGRect(x: 230, y: 330, width: 40, height: 40)
        let a = picture(image(width: 100, height: 100, block: (40, 40, 10, 10, 20, 20, 20)), crop: CGRect(x: 200, y: 300, width: 100, height: 100), element: element)
        let b = picture(image(width: 80, height: 100, block: (20, 40, 10, 10, 20, 20, 20)), crop: CGRect(x: 220, y: 300, width: 80, height: 100), element: element)
        XCTAssertFalse(ImageDiff.elementDiffers(a, b))
    }

    // 9: frames up to 2 px apart in size are compared over what they share; more is a change.
    func testFramesTwoPixelsApartAreComparedOverWhatTheyShare() {
        let a = picture(image(width: 100, height: 100))
        XCTAssertFalse(ImageDiff.elementDiffers(a, picture(image(width: 100, height: 100), element: CGRect(x: 30, y: 30, width: 42, height: 41))))
        XCTAssertTrue(ImageDiff.elementDiffers(a, picture(image(width: 100, height: 100), element: CGRect(x: 30, y: 30, width: 43, height: 40))),
                      "3 px wider is a change in size")
    }

    // 10: a picture at 2x and one at 1x are compared at 1x.
    func testTwoScalesAreComparedAtTheLowerOne() {
        let retina = picture(image(width: 200, height: 200, block: (80, 80, 20, 20, 20, 20, 20)))
        let plain = picture(image(width: 100, height: 100, block: (40, 40, 10, 10, 20, 20, 20)))
        XCTAssertFalse(ImageDiff.elementDiffers(retina, plain))
        XCTAssertFalse(ImageDiff.elementDiffers(plain, retina))
        XCTAssertTrue(ImageDiff.elementDiffers(retina, picture(image(width: 100, height: 100, block: (55, 55, 10, 10, 20, 20, 20)))))
    }

    // 11: an element outside its picture cannot be compared, which counts as a change.
    func testAnElementOutsideItsPictureIsAChange() {
        let a = picture(image(width: 100, height: 100))
        XCTAssertTrue(ImageDiff.elementDiffers(a, picture(image(width: 100, height: 100), element: CGRect(x: 300, y: 30, width: 40, height: 40))))
    }

    // 12: specs/library.md R203.1: pointing again joins the last version only when the element is the same picture. A
    // small icon changed inside a card, which the thresholds let pass, is not the same.
    func testIdenticalMeansEveryPixelOfTheElement() {
        let a = picture(image(width: 100, height: 100, block: (0, 0, 20, 20, 20, 20, 20)))
        XCTAssertTrue(ImageDiff.elementIdentical(a, picture(image(width: 100, height: 100))), "the padding around it is not compared")
        let icon = picture(image(width: 100, height: 100, block: (40, 40, 2, 2, 20, 20, 20)))
        XCTAssertFalse(ImageDiff.elementDiffers(a, icon), "the thresholds let it pass")
        XCTAssertFalse(ImageDiff.elementIdentical(a, icon))
        XCTAssertFalse(ImageDiff.elementIdentical(a, picture(image(width: 100, height: 100), element: CGRect(x: 30, y: 30, width: 41, height: 40))),
                       "another size")
        XCTAssertFalse(ImageDiff.elementIdentical(a, picture(image(width: 100, height: 100), element: CGRect(x: 300, y: 30, width: 40, height: 40))))
        let retina = picture(image(width: 200, height: 200))
        XCTAssertTrue(ImageDiff.elementIdentical(retina, picture(image(width: 100, height: 100))), "two scales, at the lower one")
    }
}
