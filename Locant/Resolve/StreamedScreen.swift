import CoreGraphics
import Foundation

// specs/claude-simulator.md: a simulator shown as a picture, as Claude's desktop app streams one into its page. The
// accessibility tree ends at the picture, so what hover lands on inside it is read from the screen: the lines of text
// (`TextLineReader`), the shapes (`ShapeFinder`), and what is drawn. Pure.

// MARK: - Recognizing it (R270)

extension HitRefiner {
    /// Points: a smaller picture, either way, is no screen to point into.
    static let pictureMinSide: Double = 100

    /// R270: the frame of the simulator's picture `hit` stands for; nil for anything else. Claude lays three empty
    /// groups of one frame over each other, and a hit test may answer with any of them. One takes the touches, and its
    /// title names the device. `siblings`, the children of the hit's parent, are read only for a hit that could be one
    /// of the three, and `booted`, the names of the simulators running now, only where a group takes touches.
    static func streamedScreen(for hit: AttributeSet, siblings: () -> [AttributeSet], booted: () -> [String]) -> Frame? {
        guard hit.isWebNode, ElementResolver.mapRole(hit.role ?? "", subrole: hit.subrole) == "group", (hit.childCount ?? 0) == 0,
              let frame = hit.frame, frame.w >= pictureMinSide, frame.h >= pictureMinSide else { return nil }
        func takesTouches(_ node: AttributeSet) -> Bool {
            node.subrole == "AXWebApplication" && node.frame.map { matches($0, frame) } ?? false
        }
        guard let surface = takesTouches(hit) ? hit : siblings().first(where: takesTouches) else { return nil }
        let names = [surface.title, surface.description].compactMap(ElementResolver.nonEmpty)
        guard !names.isEmpty, booted().contains(where: { device in !device.isEmpty && names.contains { $0.contains(device) } })
        else { return nil }
        return frame
    }
}

// MARK: - Drawings (R273)

extension PixelGrid {
    /// Points: what is drawn this close together is one drawing. It holds an icon's strokes together.
    static let drawingGap: CGFloat = 3
    /// Points: a drawing under this on its longer side is a speck, and under this on its shorter side a line.
    static let drawingMinLong: CGFloat = 6
    static let drawingMinShort: CGFloat = 3

    /// R273: the bounds, in global points, of each thing drawn inside `bound`: the edge samples (`edges`), joined
    /// where `drawingGap` or less apart. Not specks or lines, and not what crosses the bound from side to side or
    /// covers most of it (R127's background).
    func drawings(in bound: CGRect) -> [CGRect] {
        guard let box = box(of: bound) else { return [] }
        let gap = Int((Self.drawingGap * scale).rounded())
        // Each run of a row is a piece at first; pieces that meet share a root, whose box holds them all.
        var pieces: [SampleBox] = []
        var parent: [Int] = []
        func root(of piece: Int) -> Int {
            var piece = piece
            while parent[piece] != piece {
                parent[piece] = parent[parent[piece]]
                piece = parent[piece]
            }
            return piece
        }
        func join(_ a: Int, _ b: Int) {
            let (a, b) = (root(of: a), root(of: b))
            guard a != b else { return }
            parent[b] = a
            pieces[a] = pieces[a].union(pieces[b])
        }
        // The runs of the rows close enough above to join, left to right in each.
        var above: [(y: Int, runs: Range<Int>)] = []
        var runs: [(from: Int, to: Int)] = [] // in step with `pieces`, which grow as they join
        edges.withUnsafeBufferPointer { edge in
            for y in box.minY...box.maxY {
                above.removeAll { y - $0.y > gap }
                let row = y * width, start = runs.count
                var x = box.minX
                while x <= box.maxX {
                    guard edge[row + x] else { x += 1; continue }
                    let from = x
                    var to = x
                    while x <= box.maxX, x - to <= gap {
                        if edge[row + x] { to = x }
                        x += 1
                    }
                    let piece = pieces.count
                    pieces.append(SampleBox(minX: from, minY: y, maxX: to, maxY: y))
                    parent.append(piece)
                    runs.append((from, to))
                    for near in above {
                        for other in near.runs {
                            if runs[other].from > to + gap { break }
                            if runs[other].to >= from - gap { join(other, piece) }
                        }
                    }
                }
                if runs.count > start { above.append((y, start..<runs.count)) }
            }
        }
        let bound = rect(of: box), slack = ShapeFinder.edgeSlack
        return pieces.indices.filter { parent[$0] == $0 }.map { rect(of: pieces[$0]) }.filter { drawing in
            let crosses = (drawing.minX - bound.minX <= slack && bound.maxX - drawing.maxX <= slack)
                || (drawing.minY - bound.minY <= slack && bound.maxY - drawing.maxY <= slack)
            return !crosses && max(drawing.width, drawing.height) >= Self.drawingMinLong
                && min(drawing.width, drawing.height) >= Self.drawingMinShort
                && drawing.width * drawing.height < ShapeFinder.maxAreaFraction * bound.width * bound.height
        }
    }
}

private extension SampleBox {
    func union(_ other: SampleBox) -> SampleBox {
        SampleBox(minX: min(minX, other.minX), minY: min(minY, other.minY), maxX: max(maxX, other.maxX), maxY: max(maxY, other.maxY))
    }
}

// MARK: - What the pointer lands on (R272, R275)

/// What can be told apart on a simulator's picture without asking the pixels again.
private struct Picture {
    /// R272: a button's shorter side is at most this many times the height of its words, or the length of its icon.
    static let buttonFit: CGFloat = 5

    let lines: [TextLine]
    let drawings: [CGRect]

    /// R273: the strokes of the lines are drawings too, a word or two each. Those at least half under the lines' boxes
    /// go: the line stands for them.
    init(lines: [TextLine], drawings: [CGRect]) {
        self.lines = lines
        self.drawings = drawings.filter { drawing in
            let covered = lines.reduce(0) { sum, line in
                let under = drawing.intersection(line.frame.cgRect)
                return under.isNull ? sum : sum + under.width * under.height
            }
            return covered < RegionResolver.minimumInside * drawing.width * drawing.height
        }
    }

    /// The smallest drawing whose bounds, grown by a line's reach, hold `point`.
    func drawing(at point: CGPoint) -> CGRect? {
        smallest { $0.insetBy(dx: -HitRefiner.textReach, dy: -HitRefiner.textReach).contains(point) }
    }

    /// The smallest drawing that holds `rect` and is not the same rectangle.
    func drawing(around rect: CGRect) -> CGRect? {
        smallest { HitRefiner.holds($0, rect) && !isSame($0, rect) }
    }

    private func smallest(_ fits: (CGRect) -> Bool) -> CGRect? {
        drawings.filter(fits).min { $0.width * $0.height < $1.width * $1.height }
    }

    /// What is drawn on `shape`, without its own outline.
    private func drawn(on shape: CGRect) -> [CGRect] {
        drawings.filter { HitRefiner.holds(shape, $0) && !isSame($0, shape) }
    }

    private func lines(on shape: CGRect) -> [TextLine] {
        lines.filter { line in
            let box = line.frame.cgRect, inside = box.intersection(shape)
            return !inside.isNull && inside.width * inside.height >= RegionResolver.minimumInside * box.width * box.height
        }
    }

    func isBlank(_ shape: CGRect) -> Bool { lines(on: shape).isEmpty && drawn(on: shape).isEmpty }

    /// R272 (3): `shape`, the one right around `part`, is a button and `part` its words or its icon. Beside words, only
    /// an icon ahead of them, where the two are all there is: what follows the words (a chevron, a microphone, a
    /// cross) is often a control of its own, and ⌥ goes outward, so it could not be reached.
    func isButton(_ shape: CGRect, around part: CGRect) -> Bool {
        let short = min(shape.width, shape.height), words = lines(on: shape), drawn = drawn(on: shape)
        guard let line = words.first else {
            let icon = drawn.reduce(part) { $0.union($1) }, long = max(icon.width, icon.height)
            return long <= short && short <= Self.buttonFit * long
        }
        let box = line.frame.cgRect
        guard words.count == 1, short <= Self.buttonFit * box.height else { return false }
        let leads = part.midX < box.minX || part.midY < box.minY
        return part.intersects(box) || leads && drawn.allSatisfy { $0.intersects(box) || $0.intersects(part) }
    }

    private func isSame(_ a: CGRect, _ b: CGRect) -> Bool { HitRefiner.matches(Frame(a), Frame(b), within: HitRefiner.shapeMerge) }
}

extension HitRefiner {
    /// R272, R275: hover's ladder in a simulator's picture, `snapshot`'s element. Rung 0 is the line of text under the
    /// pointer, else the smaller of the shape and the drawing there; the button, where that is its words or its icon.
    /// Then what holds it: a drawing, the shapes around it, the picture, and the page it is in. Where nothing is under
    /// the pointer, the picture.
    static func selectionLevels(for snapshot: ElementSnapshot, at point: CGPoint, lines: [TextLine],
                                shapes: inout ShapeLookup) -> [ResolvedElement?] {
        let today = selectionLevels(for: snapshot, at: point).compactMap { $0 }
        guard let screen = snapshot.streamedScreen else { return today }
        let picture = Picture(lines: lines, drawings: shapes.drawings())
        // R277: the lines stand as the picture's children, so a shape's members are found among them (R129).
        var read = snapshot
        read.children = lines.map { AttributeSet(role: "AXStaticText", title: $0.text, frame: $0.frame) }

        var first: ResolvedElement
        let part: CGRect
        var isWhole = false
        if let line = textRung(lines: lines, at: point, answer: nil, answerFrame: screen) {
            first = line
            part = line.frame.cgRect.insetBy(dx: textReach, dy: textReach) // the line's own box
        } else {
            let shape = shapes.shape(at: point), drawing = picture.drawing(at: point)
            if let shape, drawing.map({ area(shape) <= area($0) || matches(Frame(shape), Frame($0), within: shapeMerge) }) ?? true {
                part = shape
                isWhole = !picture.isBlank(shape) // a button or a card already, with something on it
            } else if let drawing {
                part = drawing
            } else {
                return today
            }
            first = shapeElement(frame: part, snapshot: read)
        }
        let around = shapes.shapes(around: part)
        if !isWhole, let shape = around.first, picture.isButton(shape, around: part) {
            first = shapeElement(frame: shape, snapshot: read)
        }
        let wider = (around + [picture.drawing(around: first.frame.cgRect)].compactMap { $0 })
            .sorted { area($0) < area($1) }
            .map { shapeElement(frame: $0, snapshot: read) }
        var ladder = [first]
        for rung in wider + today {
            let last = ladder[ladder.count - 1].frame
            guard holds(rung.frame.cgRect, last.cgRect), !matches(rung.frame, last, within: shapeMerge) else { continue }
            ladder.append(rung)
        }
        return ladder
    }

    private static func area(_ rect: CGRect) -> CGFloat { rect.width * rect.height }
}
