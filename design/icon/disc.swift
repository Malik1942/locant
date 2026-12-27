// Turns the glass disc into a flat layer: what the disc adds to the icon, as a color and an opacity at each pixel.
// Args: color|white with.png without.png out.png   Two 1024 px renders of the icon, with the glass disc and without it.
// "white" writes the opacity alone, on white, for the tinted and clear looks, where the system picks the color.
import AppKit

let side = 1024
let space = CGColorSpace(name: CGColorSpace.sRGB)!      // the package's fill is in sRGB, and so are its layers

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("disc: \(message)\n".utf8))
    exit(1)
}

/// Straight sRGB, 0 to 1. The disc lies where the icon is opaque, so there is no alpha to undo.
func pixels(_ path: String) -> [SIMD4<Float>] {
    guard let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil),
          let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
          image.width == side, image.height == side else { fail("\(path) is not a \(side) px image") }
    var data = [SIMD4<Float>](repeating: .zero, count: side * side)
    CGContext(data: &data, width: side, height: side, bitsPerComponent: 32, bytesPerRow: side * 16, space: space,
              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.floatComponents.rawValue
                | CGBitmapInfo.byteOrder32Little.rawValue)!
        .draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
    return data
}

let args = CommandLine.arguments
guard args.count == 5, ["color", "white"].contains(args[1]) else { fail("usage: disc color|white with.png without.png out.png") }
let with = pixels(args[2]), without = pixels(args[3])
var layer = [UInt8](repeating: 0, count: side * side * 4)

for y in 0..<side { for x in 0..<side {
    let i = y * side + x, radius = hypot(Double(x) - 511.5, Double(y) - 511.5)
    guard radius < 340 else { continue }                // the disc's edge is at 315; the rest is its shadow
    var under = SIMD3<Float>(), added = SIMD3<Float>()
    for c in 0..<3 { under[c] = min(max(without[i][c], 0), 1); added[c] = min(max(with[i][c], 0), 1) - under[c] }
    if args[1] == "white" { added = SIMD3(repeating: added.sum() / 3); under = SIMD3(repeating: under.sum() / 3) }
    // The least opacity that can reach the color in every channel.
    var opacity: Float = 0
    for c in 0..<3 { opacity = max(opacity, added[c] >= 0 ? added[c] / max(1 - under[c], 1 / 255) : -added[c] / under[c]) }
    // Outside the disc, anything fainter than one step of opacity is dither.
    guard opacity > 0.004 || radius < 318 else { continue }
    // A color at a very low opacity is coarse at 8 bits, so inside the disc it never goes under the glass's own level.
    if args[1] == "color" { opacity = min(max(opacity * 1.02, radius < 318 ? 0.12 : 0), 1) }
    opacity = min(max(opacity, 0), 1)
    let alpha = (opacity * 255).rounded()
    guard alpha > 0 else { continue }
    for c in 0..<3 {
        let color = args[1] == "white" ? 1 : min(max(under[c] + added[c] / (alpha / 255), 0), 1)
        layer[i * 4 + c] = UInt8((color * 255).rounded())
    }
    layer[i * 4 + 3] = UInt8(alpha)
} }

let provider = CGDataProvider(data: Data(layer) as CFData)!
let image = CGImage(width: side, height: side, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: side * 4, space: space,
                    bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue), provider: provider, decode: nil,
                    shouldInterpolate: false, intent: .defaultIntent)!
guard let destination = CGImageDestinationCreateWithURL(URL(fileURLWithPath: args[4]) as CFURL, "public.png" as CFString, 1, nil)
else { fail("cannot write \(args[4])") }
CGImageDestinationAddImage(destination, image, nil)
guard CGImageDestinationFinalize(destination) else { fail("cannot write \(args[4])") }
