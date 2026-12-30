// Composes the flat icon from two ictool renders of the same package and writes it at each size asked for.
// Args: disc.png rim.png size=out.png ...   disc.png is design generation 26, rim.png generation 27, both 1024 px.
//
// The disc is generation 26's as it is. The outer rim has generation 27's thin cross-section, but ictool only
// lights it from straight above and the disc is lit from the top left, so the rim is laid again here: the same
// cross-section, lit from the top left, fading along the edge the way the disc's own highlight does.
import Accelerate
import AppKit

typealias RGB = SIMD3<Double>

let side = 1024
let light = -45.0            // degrees from straight up, left is negative: where the disc's highlight peaks
let front = 0.75             // the rim's strength on the lit side, against generation 27's top edge
let back = 0.6               // and opposite the light, against generation 27's bottom edge
let band = 56.0              // how far in from the outline the rim is laid, blended out over the last 12 px
/// The disc's highlight at every 15 degrees away from its peak, 0 to 1, measured on the generation 26 render.
let falloff = [1, 0.97, 0.89, 0.78, 0.62, 0.43, 0.24, 0.04, 0, 0, 0, 0, 0]

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("compose: \(message)\n".utf8))
    exit(1)
}

func clamp(_ value: Double) -> Double { min(max(value, 0), 1) }

/// Linear interpolation in a table, held at both ends.
func sample(_ table: [Double], _ at: Double) -> Double {
    let x = min(max(at, 0), Double(table.count - 1)), i = min(Int(x), table.count - 2)
    return table[i] + (table[i + 1] - table[i]) * (x - Double(i))
}

func sample(_ table: [RGB], _ at: Double) -> RGB {
    let x = min(max(at, 0), Double(table.count - 1)), i = min(Int(x), table.count - 2)
    return table[i] + (table[i + 1] - table[i]) * (x - Double(i))
}

let p3 = CGColorSpace(name: CGColorSpace.displayP3)!
func context(_ data: UnsafeMutableRawPointer, _ size: Int) -> CGContext {
    CGContext(data: data, width: size, height: size, bitsPerComponent: 8, bytesPerRow: size * 4,
              space: p3, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
}

struct Render {
    var bytes = [UInt8](repeating: 0, count: side * side * 4)

    init(_ path: String) {
        guard let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
              image.width == side, image.height == side else { fail("\(path) is not a \(side) px image") }
        context(&bytes, side).draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
    }

    func color(_ x: Int, _ y: Int) -> RGB {
        let i = (y * side + x) * 4
        return RGB(Double(bytes[i]), Double(bytes[i + 1]), Double(bytes[i + 2]))
    }

    func alpha(_ x: Int, _ y: Int) -> Double {
        (0..<side).contains(x) && (0..<side).contains(y) ? Double(bytes[(y * side + x) * 4 + 3]) / 255 : 0
    }
}

/// The background gradient, one color a row: read beside the disc, inside the rim, and carried on in a straight
/// line to the top and bottom, where the rim covers it.
func fill(_ render: Render) -> [RGB] {
    var rows = (0..<side).map { y in
        (70..<90).reduce(RGB()) { $0 + render.color($1, y) + render.color(side - 1 - $1, y) } / 40
    }
    for (known, hidden) in [(130..<260, 0..<130), (760..<890, 890..<side)] {
        let n = Double(known.count), middle = Double(known.lowerBound + known.upperBound - 1) / 2
        let mean = known.reduce(RGB()) { $0 + rows[$1] } / n
        let slope = known.reduce(RGB()) { $0 + rows[$1] * (Double($1) - middle) } / (n * (n * n - 1) / 12)
        for y in hidden { rows[y] = mean + slope * (Double(y) - middle) }
    }
    return (0..<side).map { y in
        let near = max(0, y - 5)...min(side - 1, y + 5)
        return near.reduce(RGB()) { $0 + rows[$1] } / Double(near.count)
    }
}

/// How much the rim adds to the fill at each pixel of depth, across a straight edge. Zero from 30 px in.
func section(_ render: Render, _ fill: [RGB], row: (Int) -> Int) -> [RGB] {
    let columns = side / 2 - 230..<side / 2 + 230
    return (0..<40).map { depth in
        let y = row(depth)
        let mean = columns.reduce(RGB()) { $0 + render.color($1, y) } / Double(columns.count)
        return (mean - fill[y]) * clamp(Double(30 - depth) / 14)
    }
}

struct Edge { var x, y, angle: Double }

/// Points along the outline, less than a pixel apart, each with the angle it faces (0 is up, 90 is right).
func outline(_ render: Render) -> [Edge] {
    var edges: [Edge] = []
    func add(_ x: Double, _ y: Double) {
        var gx = 0.0, gy = 0.0
        for dy in -8...8 { for dx in -8...8 where dx * dx + dy * dy <= 64 {
            let a = render.alpha(Int(x.rounded()) + dx, Int(y.rounded()) + dy)
            gx -= a * Double(dx); gy -= a * Double(dy)
        } }
        edges.append(Edge(x: x, y: y, angle: atan2(gx, -gy) * 180 / .pi))
    }
    for i in 0..<side { for j in -1..<side {
        let across = (render.alpha(j, i), render.alpha(j + 1, i)), down = (render.alpha(i, j), render.alpha(i, j + 1))
        if (across.0 < 0.5) != (across.1 < 0.5) { add(Double(j) + (0.5 - across.0) / (across.1 - across.0), Double(i)) }
        if (down.0 < 0.5) != (down.1 < 0.5) { add(Double(i), Double(j) + (0.5 - down.0) / (down.1 - down.0)) }
    } }
    return edges
}

let args = Array(CommandLine.arguments.dropFirst())
guard args.count >= 3 else { fail("usage: compose disc.png rim.png size=out.png ...") }
let disc = Render(args[0]), rim = Render(args[1])
let background = fill(rim)
let lit = section(rim, background) { $0 }, bounce = section(rim, background) { side - 1 - $0 }
let edges = outline(rim)
var icon = [UInt8](repeating: 0, count: side * side * 4)

icon.withUnsafeMutableBufferPointer { pixels in
    nonisolated(unsafe) let pixels = pixels   // each pass writes its own row
    DispatchQueue.concurrentPerform(iterations: side) { y in
        for x in 0..<side {
            let alpha = rim.alpha(x, y)
            guard alpha > 0 else { continue }
            // Between the disc and the rim the two renders are the same but for dither, so this leaves no seam.
            let fromCenter = hypot(Double(x) - 511.5, Double(y) - 511.5)
            let outside = clamp((fromCenter - 325) / 20)
            var color = disc.color(x, y) * (1 - outside) + rim.color(x, y) * outside
            if fromCenter > 440 {
                var nearest = Double.infinity, angle = 0.0
                for edge in edges {
                    let dx = edge.x - Double(x), dy = edge.y - Double(y), d = dx * dx + dy * dy
                    if d < nearest { nearest = d; angle = edge.angle }
                }
                let depth = alpha < 0.5 ? 0 : nearest.squareRoot()
                if depth < band {
                    let away = abs(remainder(angle - light, 360))
                    let laid = background[y] + sample(lit, depth - 0.5) * front * sample(falloff, away / 15)
                        + sample(bounce, depth - 0.5) * back * sample(falloff, (180 - away) / 15)
                    let share = clamp((band - depth) / 12)
                    color = laid * share + color * (1 - share)
                }
            }
            let i = (y * side + x) * 4
            for c in 0..<3 { pixels[i + c] = UInt8((min(max(color[c], 0), 255) * alpha).rounded()) }
            pixels[i + 3] = UInt8((alpha * 255).rounded())
        }
    }
}

for output in args.dropFirst(2) {
    let parts = output.split(separator: "=", maxSplits: 1)
    guard parts.count == 2, let size = Int(parts[0]) else { fail("\(output) is not size=path") }
    var scaled = [UInt8](repeating: 0, count: size * size * 4)
    icon.withUnsafeMutableBytes { from in scaled.withUnsafeMutableBytes { to in
        var a = vImage_Buffer(data: from.baseAddress, height: vImagePixelCount(side), width: vImagePixelCount(side), rowBytes: side * 4)
        var b = vImage_Buffer(data: to.baseAddress, height: vImagePixelCount(size), width: vImagePixelCount(size), rowBytes: size * 4)
        vImageScale_ARGB8888(&a, &b, nil, vImage_Flags(kvImageHighQualityResampling))
    } }
    // The scaler can overshoot at the edge; a premultiplied color never exceeds its alpha.
    for i in stride(from: 0, to: scaled.count, by: 4) { for c in i..<i + 3 { scaled[c] = min(scaled[c], scaled[i + 3]) } }
    let url = URL(fileURLWithPath: String(parts[1])) as CFURL
    guard let image = context(&scaled, size).makeImage(),
          let destination = CGImageDestinationCreateWithURL(url, "public.png" as CFString, 1, nil) else { fail("cannot write \(parts[1])") }
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else { fail("cannot write \(parts[1])") }
}
