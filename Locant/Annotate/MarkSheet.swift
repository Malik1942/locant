import AppKit
import CoreText

/// specs/annotate.md R217: the sheet, one PNG on the clipboard with every mark's picture. Each picture keeps its captured
/// size, with its number at its top left, outside the picture. The cells read left to right, then down, and wrap so the
/// sheet comes out about half again as tall as it is wide. Past the limit, everything shrinks together.
enum MarkSheet {
    struct Picture: Sendable {
        var number: Int
        var image: CGImage
        /// The picture's size in points, as captured (`ImageInfo.widthPt` and `heightPt`).
        var size: CGSize
    }

    /// Rects in points, from the sheet's top left.
    struct Cell: Equatable, Sendable {
        var number: CGRect
        var picture: CGRect
    }

    struct Layout: Equatable, Sendable {
        var size: CGSize
        var cells: [Cell]
    }

    static let margin: CGFloat = 24
    static let gap: CGFloat = 24
    /// The number's column: the number, then 8 pt to the picture.
    static let gutter: CGFloat = 40
    static let numberBox = CGSize(width: 32, height: 24)
    /// Height over width that the wrapping aims for.
    static let aspect: CGFloat = 1.5
    /// The light ground of docs/brand.md, `#F5F5F7`, and the product blue, `#0060DF`, for the numbers.
    static let ground = CGColor(srgbRed: 0xF5 / 255, green: 0xF5 / 255, blue: 0xF7 / 255, alpha: 1)
    static let ink = CGColor(srgbRed: 0, green: 0x60 / 255, blue: 0xDF / 255, alpha: 1)
    /// The hairline, `#D2D2D7`, 1 pt outside each picture, so a light picture keeps its edge on the light ground.
    static let hairline = CGColor(srgbRed: 0xD2 / 255, green: 0xD2 / 255, blue: 0xD7 / 255, alpha: 1)

    static func layout(sizes: [CGSize]) -> Layout {
        let widest = sizes.map { gutter + $0.width }.max() ?? 0
        let area = sizes.reduce(0) { $0 + (gutter + $1.width + gap) * (max($1.height, numberBox.height) + gap) }
        let target = max(widest, (area / aspect).squareRoot())
        var cells: [Cell] = []
        var x = margin, y = margin, row: CGFloat = 0, right: CGFloat = 0
        for size in sizes {
            let width = gutter + size.width
            if x > margin, x + width > margin + target {
                x = margin
                y += row + gap
                row = 0
            }
            cells.append(Cell(number: CGRect(origin: CGPoint(x: x, y: y), size: numberBox),
                              picture: CGRect(origin: CGPoint(x: x + gutter, y: y), size: size)))
            row = max(row, size.height, numberBox.height)
            right = max(right, x + width)
            x += width + gap
        }
        guard !cells.isEmpty else { return Layout(size: .zero, cells: []) }
        return Layout(size: CGSize(width: right + margin, height: y + row + margin), cells: cells)
    }

    /// The sheet's long edge in pixels, at most. Provisional: step 1 of section 5 (the sheet tried in agents) sets it.
    static let limit: CGFloat = 4000

    /// Pixels per point: the captured scale, unless the sheet's long edge would pass `limit` pixels.
    static func scale(sheet: CGSize, captured: CGFloat, limit: CGFloat) -> CGFloat {
        let long = max(sheet.width, sheet.height)
        guard long > 0 else { return captured }
        return min(captured, limit / long)
    }

    /// Nil when there is nothing to draw or the PNG cannot be made; the caller then copies the text alone (R217).
    static func png(_ pictures: [Picture], limit: CGFloat) -> Data? {
        guard !pictures.isEmpty else { return nil }
        let layout = layout(sizes: pictures.map(\.size))
        let captured = pictures.map { CGFloat($0.image.width) / max($0.size.width, 1) }.max() ?? 2
        let scale = scale(sheet: layout.size, captured: captured, limit: limit)
        let width = Int((layout.size.width * scale).rounded()), height = Int((layout.size.height * scale).rounded())
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        context.interpolationQuality = .high
        context.scaleBy(x: scale, y: scale)
        context.setFillColor(ground)
        context.fill(CGRect(origin: .zero, size: layout.size))
        // Core Graphics counts from the bottom; the layout counts from the top.
        func flipped(_ rect: CGRect) -> CGRect {
            CGRect(x: rect.minX, y: layout.size.height - rect.maxY, width: rect.width, height: rect.height)
        }
        let font = NSFont.monospacedDigitSystemFont(ofSize: 20, weight: .semibold)
        context.setLineWidth(1)
        for (picture, cell) in zip(pictures, layout.cells) {
            // Set for each picture: drawing a number leaves its color in the context.
            context.setStrokeColor(hairline)
            context.stroke(flipped(cell.picture).insetBy(dx: -0.5, dy: -0.5))
            context.draw(picture.image, in: flipped(cell.picture))
            let text = NSAttributedString(string: "\(picture.number)", attributes: [.font: font, .foregroundColor: NSColor(cgColor: ink) ?? .systemBlue])
            let line = CTLineCreateWithAttributedString(text)
            context.textPosition = CGPoint(x: cell.number.minX, y: layout.size.height - cell.number.minY - font.ascender)
            CTLineDraw(line, context)
        }
        guard let image = context.makeImage() else { return nil }
        return NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
    }
}
