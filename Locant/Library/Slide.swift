import SwiftUI

/// R192: where Slide's line stands, from 0 to 1 across the pictures. It is at the pointer. A press away from it sends it
/// there: it is drawn behind `at` by what it has not gone of its way, so a drag begun on the way moves it at once.
struct SlideLine: Equatable {
    private(set) var at: CGFloat = 0.5
    /// The ways all presses have sent it, added up: the one number that animates, so a press on the way goes on from there.
    private(set) var way: CGFloat = 0

    init(at: CGFloat = 0.5) { self.at = at }

    mutating func press(at place: CGFloat) {
        let from = at
        move(to: place)
        way += at - from
    }

    mutating func move(to place: CGFloat) { at = min(max(place, 0), 1) }

    /// Where it is drawn when it has gone `gone` of `way`.
    func drawn(gone: CGFloat) -> CGFloat { min(max(at - (way - gone), 0), 1) }
}

/// R192: Slide: two pictures and the line between them. A press sends the line to the pointer, a drag moves it.
struct Slide<Left: View, Right: View>: View {
    let left: Left
    let right: Right
    let cell: CGSize
    @Binding var line: SlideLine
    @State private var near = false
    @GestureState private var held = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        SlidePair(left: left, right: right, cell: cell, line: line, grown: near || held)
            .contentShape(Rectangle())
            .onContinuousHover { phase in
                if case .active(let place) = phase { near = isNear(place) } else { near = false }
            }
            .gesture(DragGesture(minimumDistance: 0)
                .updating($held) { _, held, _ in held = true }
                .onChanged { drag in
                    let place = drag.location.x / max(cell.width, 1)
                    if drag.location == drag.startLocation {
                        withAnimation(reduceMotion ? nil : LibraryTokens.hover) { line.press(at: place) }
                    } else {
                        line.move(to: place)
                    }
                }
                .onEnded { near = isNear($0.location) })
    }

    private func isNear(_ place: CGPoint) -> Bool {
        abs(place.x - line.at * cell.width) <= LibraryTokens.slideReach && (0...cell.height).contains(place.y)
    }
}

/// R192: what stands at Slide's line as it is drawn, also while a press has it on its way: the two pictures' parts, and the
/// corners around one of them. `content` gets the line's place, from 0 to 1.
struct AtLine<Content: View>: View, Animatable {
    private let line: SlideLine
    private let content: (CGFloat) -> Content
    private var gone: CGFloat

    init(_ line: SlideLine, @ViewBuilder content: @escaping (CGFloat) -> Content) {
        (self.line, self.content) = (line, content)
        gone = line.way
    }

    nonisolated var animatableData: CGFloat {
        get { gone }
        set { gone = newValue }
    }

    var body: some View { content(line.drawn(gone: gone)) }
}

/// R192: Slide's two pictures, each on its own side of the line.
struct SlidePair<Left: View, Right: View>: View {
    let left: Left
    let right: Right
    let cell: CGSize
    let line: SlideLine
    /// The pointer is near the line or holds it.
    var grown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        AtLine(line) { at in
            let split = cell.width * at
            ZStack(alignment: .topLeading) {
                // Cut by the cell, not by the picture's own size: the narrower one would be cut away from the line.
                left.frame(width: cell.width, height: cell.height, alignment: .topLeading)
                    .mask(alignment: .leading) { Rectangle().frame(width: split) }
                right.frame(width: cell.width, height: cell.height, alignment: .topLeading)
                    .mask(alignment: .trailing) { Rectangle().frame(width: cell.width - split) }
                ZStack {
                    Rectangle().fill(.white).frame(width: 1)
                        .frame(width: Self.room)
                        .background(Self.shade)
                        .mask(ends)
                    grip
                }
                .frame(width: Self.room, height: cell.height)
                .offset(x: split - Self.room / 2)
            }
        }
        .frame(width: cell.width, height: cell.height, alignment: .topLeading)
    }

    /// The width of the line with its shade.
    private static var room: CGFloat { 24 }

    /// Darkest at the line, so its edge shows on a white picture as the line itself does on a dark one, and gone within
    /// a few points: a shade, not a second line.
    private static var shade: LinearGradient {
        let dark: [(points: CGFloat, opacity: Double)] = [(0.5, 0.56), (1.25, 0.5), (1.75, 0.16), (4, 0.07), (12, 0)]
        let right = dark.map { Gradient.Stop(color: .black.opacity($0.opacity), location: 0.5 + $0.points / room) }
        let left = dark.reversed().map { Gradient.Stop(color: .black.opacity($0.opacity), location: 0.5 - $0.points / room) }
        return LinearGradient(stops: left + right, startPoint: .leading, endPoint: .trailing)
    }

    /// The line goes out toward the pictures' top and bottom.
    private var ends: LinearGradient {
        let part = min(LibraryTokens.slideFade / max(cell.height, 1), 0.4)
        return LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: part),
                                      .init(color: .black, location: 1 - part), .init(color: .clear, location: 1)],
                              startPoint: .top, endPoint: .bottom)
    }

    /// Says the line can be moved, and grows when the pointer comes near.
    private var grip: some View {
        let size = grown ? LibraryTokens.slideGripGrown : LibraryTokens.slideGrip
        return Capsule().fill(.white)
            .frame(width: size.width, height: min(size.height, cell.height / 2))
            .shadow(color: .black.opacity(0.45), radius: 0.75)
            .shadow(color: .black.opacity(0.3), radius: 6, y: 1)
            .animation(reduceMotion ? nil : LibraryTokens.hover, value: grown)
    }
}
