import AppKit
import CoreGraphics

/// v0.6 R52: does the element look different from last time? A pixel counts as changed when any
/// channel moves by more than `channelTolerance`; the image counts as changed when more than
/// `changedFraction` of its pixels did, so a blinking caret or an antialiasing wobble is not an
/// iteration but a moved label is. Different sizes are always a change.
enum ImageDiff {
    static let channelTolerance: Int = 24
    static let changedFraction: Double = 0.005

    static func differs(_ a: CGImage, _ b: CGImage) -> Bool {
        guard a.width == b.width, a.height == b.height, a.width > 0, a.height > 0 else { return true }
        guard let pa = rgba(a), let pb = rgba(b) else { return true }
        let pixels = a.width * a.height
        var changed = 0
        let limit = Int(Double(pixels) * changedFraction)
        pa.withUnsafeBufferPointer { ba in
            pb.withUnsafeBufferPointer { bb in
                var i = 0
                let end = pixels * 4
                while i < end {
                    if abs(Int(ba[i]) - Int(bb[i])) > channelTolerance
                        || abs(Int(ba[i + 1]) - Int(bb[i + 1])) > channelTolerance
                        || abs(Int(ba[i + 2]) - Int(bb[i + 2])) > channelTolerance {
                        changed += 1
                        if changed > limit { return }
                    }
                    i += 4
                }
            }
        }
        return changed > limit
    }

    /// PNG bytes, as the store writes them. Unreadable data counts as a change.
    static func differs(png a: Data, png b: Data) -> Bool {
        guard let ia = image(fromPNG: a), let ib = image(fromPNG: b) else { return true }
        return differs(ia, ib)
    }

    static func image(fromPNG data: Data) -> CGImage? {
        NSBitmapImageRep(data: data)?.cgImage
    }

    // MARK: Over the element's frame (specs/library.md R206)

    /// A picture of an element: the image, the rectangle it covers, and the element's frame, both in global points.
    struct Picture: @unchecked Sendable {
        var image: CGImage
        var crop: CGRect
        var element: CGRect
    }

    /// Frames whose sizes differ by at most this many pixels are compared over what they share.
    static let sizeSlack = 2

    /// Whether the element looks different in `b` than in `a`, over its frame without the padding around it. Each
    /// picture is cut by its own crop; two scales are compared at the lower one; frames up to `sizeSlack` pixels apart
    /// in size over what they share from their top left corners, a larger difference in size is a change. An element
    /// outside its picture cannot be compared, which counts as a change.
    static func elementDiffers(_ a: Picture, _ b: Picture) -> Bool {
        let scale = min(scale(of: a), scale(of: b))
        guard scale > 0, let ia = element(of: a, at: scale), let ib = element(of: b, at: scale) else { return true }
        guard abs(ia.width - ib.width) <= sizeSlack, abs(ia.height - ib.height) <= sizeSlack else { return true }
        let shared = CGRect(x: 0, y: 0, width: min(ia.width, ib.width), height: min(ia.height, ib.height))
        guard let ca = ia.cropping(to: shared), let cb = ib.cropping(to: shared) else { return true }
        return differs(ca, cb)
    }

    /// specs/library.md R203.1: whether the element is the same picture in both, every pixel of its frame, at the lower
    /// scale. Used where a person pointed again, so a small change the thresholds let pass is still a version.
    static func elementIdentical(_ a: Picture, _ b: Picture) -> Bool {
        let scale = min(scale(of: a), scale(of: b))
        guard scale > 0, let ia = element(of: a, at: scale), let ib = element(of: b, at: scale),
              ia.width == ib.width, ia.height == ib.height, let pa = rgba(ia), let pb = rgba(ib) else { return false }
        return pa == pb
    }

    /// Pixels per point of a picture, from its image and the rectangle it covers.
    private static func scale(of picture: Picture) -> CGFloat {
        picture.crop.width > 0 ? CGFloat(picture.image.width) / picture.crop.width : 0
    }

    /// The element's frame cut from the picture, drawn at `scale` pixels per point; nil unless the whole frame is in it.
    private static func element(of picture: Picture, at scale: CGFloat) -> CGImage? {
        let own = Self.scale(of: picture)
        let local = picture.element.offsetBy(dx: -picture.crop.minX, dy: -picture.crop.minY)
        let wanted = CGRect(x: local.minX * own, y: local.minY * own, width: local.width * own, height: local.height * own).integral
        let pixels = wanted.intersection(CGRect(x: 0, y: 0, width: picture.image.width, height: picture.image.height))
        guard !pixels.isEmpty, pixels.size == wanted.size, let cut = picture.image.cropping(to: pixels) else { return nil }
        guard own != scale else { return cut }
        let factor = own / scale
        if factor >= 2, abs(factor - factor.rounded()) < 0.01 { return averaged(cut, by: Int(factor.rounded())) }
        let width = Int((CGFloat(cut.width) / factor).rounded()), height = Int((CGFloat(cut.height) / factor).rounded())
        guard width > 0, height > 0, let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        context.interpolationQuality = .medium
        context.draw(cut, in: CGRect(x: 0, y: 0, width: width, height: height))
        return context.makeImage()
    }

    /// `image` made `factor` times smaller, each pixel the mean of the square it covers, as a display at 1x shows what 2x
    /// draws. A smoothing filter would ring at hard edges and read as a change.
    private static func averaged(_ image: CGImage, by factor: Int) -> CGImage? {
        let width = image.width / factor, height = image.height / factor
        guard width > 0, height > 0, let source = rgba(image) else { return nil }
        var bytes = [UInt8](repeating: 255, count: width * height * 4)
        let area = factor * factor
        for y in 0..<height {
            for x in 0..<width {
                var sum = (0, 0, 0)
                for dy in 0..<factor {
                    let row = (y * factor + dy) * image.width
                    for dx in 0..<factor {
                        let i = (row + x * factor + dx) * 4
                        sum.0 += Int(source[i]); sum.1 += Int(source[i + 1]); sum.2 += Int(source[i + 2])
                    }
                }
                let o = (y * width + x) * 4
                bytes[o] = UInt8(sum.0 / area); bytes[o + 1] = UInt8(sum.1 / area); bytes[o + 2] = UInt8(sum.2 / area)
            }
        }
        return bytes.withUnsafeMutableBytes { raw in
            CGContext(data: raw.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?.makeImage()
        }
    }

    /// Straight RGBA8 pixels, drawn through one context so both images share a layout.
    private static func rgba(_ image: CGImage) -> [UInt8]? {
        let width = image.width, height = image.height
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        let ok = bytes.withUnsafeMutableBytes { raw -> Bool in
            guard let context = CGContext(
                data: raw.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        return ok ? bytes : nil
    }
}
