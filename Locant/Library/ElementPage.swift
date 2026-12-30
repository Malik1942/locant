import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// specs/library.md R192: one element, two of its versions compared on the stage, every version in the strip, and what is
/// known about it in the info column. The comparison canvas came from the Before & After window (R35).
struct ElementPage: View {
    @Bindable var model: LibraryModel
    @Namespace private var corners
    @State private var pointer = ListPointer()

    var body: some View {
        if let element = model.element, let pick = model.pick {
            GeometryReader { geometry in
                HStack(spacing: 0) {
                    VStack(spacing: 0) {
                        top(element)
                        Stage(scene: .init(element: element, pick: pick, zoom: model.zoom), model: model)
                        if LibraryIndex.Facts(element).versions {
                            ModePicker(mode: $model.mode).padding(.bottom, 18)
                            strip(element, pick: pick)
                        }
                    }
                    .background(LibraryTokens.ground)
                    // R192: the column hides when the window is narrower than 960 pt.
                    if geometry.size.width >= LibraryTokens.infoColumnMinimumWindow {
                        InfoColumn(element: element, pick: pick, model: model)
                            .frame(width: LibraryTokens.infoColumn)
                    }
                }
            }
            .background { keys(element) }
        }
    }

    private func top(_ element: LibraryIndex.Element) -> some View {
        HStack(spacing: 10) {
            Button { model.back() } label: {
                Text("Library")
                    .padding(.horizontal, 16)
                    .frame(height: LibraryTokens.control)
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .libraryGlass()
            Spacer()
            export(element)
            SettingsButton()
        }
        .padding(.leading, 94)
        .padding(.trailing, 24)
        .frame(height: LibraryTokens.titleBar)
    }

    /// R193: Export saves this comparison or every version in a row, and asks which only when they differ.
    private func export(_ element: LibraryIndex.Element) -> some View {
        let label = Text("Export")
            .padding(.horizontal, 16)
            .frame(height: LibraryTokens.control)
            .contentShape(Capsule())
        return Group {
            if let pick = model.pick, !pick.showsAll {
                Menu {
                    Button("This Comparison…") { model.export(element, pick.sides.map { element.versions[$0 - 1] }) }
                    Button("All Versions…") { model.export(element, element.versions) }
                } label: {
                    label
                }
                .libraryMenu()
            } else {
                Button { model.export(element, element.versions) } label: { label }.buttonStyle(.plain)
            }
        }
        .libraryGlass()
    }

    /// R192: the strip holds every version. A click picks one, ⌥-click the one to compare it with.
    private func strip(_ element: LibraryIndex.Element, pick: LibraryIndex.Pick) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .bottom, spacing: 0) {
                ForEach(element.versions) { version in
                    let mark: VersionTile.Mark? = version.number == pick.picked ? .picked : version.number == pick.compared ? .compared : nil
                    VStack(alignment: .leading, spacing: 10) {
                        VersionTile(element: element, version: version, today: model.today, height: LibraryTokens.stripPicture, marked: mark,
                                    corners: corners, pointer: pointer, selecting: pick.showsAll ? nil : pick.side,
                                    trash: { model.trash(element, version) }) {
                            let number = version.number
                            if NSEvent.modifierFlags.contains(.option) {
                                model.updatePick { $0.compare(number) }
                            } else {
                                model.updatePick { $0.pick(number) }
                            }
                        }
                        NumberLine(number: version.number, last: version.number == element.versions.count,
                                   time: LibraryText.date(version.date, now: model.today), color: pick.color(of: version.number),
                                   minimum: LibraryIndex.tileSize(version, height: LibraryTokens.stripPicture).width + 16)
                    }
                    .padding(.trailing, 16)
                }
            }
            .padding(.horizontal, 44)
            .padding(.vertical, LibraryTokens.cornerOutset + LibraryTokens.cornerSwell + 2)
            .animation(LibraryTokens.hover, value: pick)
        }
        .defaultScrollAnchor(.leading, for: .alignment)
        .defaultScrollAnchor(.trailing, for: .initialOffset)
        // Room for the corners to swell, not for the page.
        .padding(.vertical, -LibraryTokens.cornerSwell)
        .padding(.bottom, 22)
    }

    /// R192: ← and → go one by one, through the versions and on to the next element; A and D go straight to the element
    /// before or after; Esc goes back to the list.
    private func keys(_ element: LibraryIndex.Element) -> some View {
        Group {
            Button("") { model.step(by: -1) }.keyboardShortcut(.leftArrow, modifiers: [])
            Button("") { model.step(by: 1) }.keyboardShortcut(.rightArrow, modifiers: [])
            Button("") { model.open(id: model.place?.previous) }.keyboardShortcut("a", modifiers: [])
            Button("") { model.open(id: model.place?.next) }.keyboardShortcut("d", modifiers: [])
            Button("") { model.back() }.keyboardShortcut(.cancelAction)
            // R193: ⌫ is Move to Trash for the selected version.
            Button("") { if let pick = model.pick { model.trash(element, element.versions[pick.selected - 1]) } }
                .keyboardShortcut(.delete, modifiers: [])
            Button("") { model.zoom(by: 1) }.keyboardShortcut("=")
            Button("") { model.zoom(by: -1) }.keyboardShortcut("-")
            Button("") { model.zoom = 1 }.keyboardShortcut("0")
        }
        .hidden()
    }
}

/// R192: the stage. It reads the pictures it needs, then the ones a key would bring, and lets the others go. Until the
/// next ones are read it keeps what it drew last, for up to 0.3 s: an empty stage between two elements is a flash.
private struct Stage: View {
    let scene: Scene
    let model: LibraryModel
    @State private var pictures: [String: Comparison.Picture] = [:]
    @State private var last: Scene?

    /// What the stage shows of an element.
    struct Scene: Equatable {
        var element: LibraryIndex.Element
        var pick: LibraryIndex.Pick
        var zoom: Double

        /// The versions on the stage, left to right.
        var versions: [LibraryIndex.Version] { pick.sides.map { element.versions[$0 - 1] } }
        var paths: [String] { versions.map(\.imagePath) }
    }

    var body: some View {
        let ready = scene.paths.allSatisfy { pictures[$0] != nil }
        ZStack {
            Color.clear
            if let drawn = ready ? scene : last {
                Comparison(scene: drawn, pictures: pictures, model: model)
            }
        }
        .allowsHitTesting(ready)
        .onChange(of: ready ? scene : nil, initial: true) { _, drawn in
            if let drawn { last = drawn }
        }
        .task(id: scene) {
            let near = scene.paths + model.index.ahead(of: scene.element, pick: scene.pick, place: model.place).map(\.imagePath)
            pictures = pictures.filter { near.contains($0.key) || last?.paths.contains($0.key) == true }
            for path in near where pictures[path] == nil && !Task.isCancelled {
                if let loaded = await LibraryPictures.shared.full(path) {
                    pictures[path] = (NSImage(cgImage: loaded.picture.image, size: .zero), loaded.pixels)
                }
            }
        }
        .task(id: ready ? nil : scene) {
            guard !ready, (try? await Task.sleep(for: .milliseconds(300))) != nil else { return }
            last = nil
        }
    }
}

/// R192: the stage's pictures: two versions drawn at one scale with the elements' top left corners level, or the one there is.
private struct Comparison: View {
    typealias Picture = (image: NSImage, pixels: CGSize)

    let scene: Stage.Scene
    let pictures: [String: Picture]
    let model: LibraryModel
    @State private var line = SlideLine()
    @State private var pinch: CGFloat = 1
    /// A pinch under way: its fingers on the stage, the side they are on, and the place it has come to, exactly. A scroll is
    /// rounded: going on from that, a slow pinch would not move the place at all.
    @State private var held: (fingers: CGPoint, side: Int, place: CGPoint)?
    /// The middle of what shows of each side, on the stage. The left one is that of the picture when there is one.
    @State private var middles = [CGPoint.zero, .zero]
    /// Zoomed in, the place that shows: in Side by side, of both.
    @State private var scrolled = CGPoint.zero
    @State private var scroll = ScrollPosition()
    /// The side the pointer is on. In Slide that is its number and date.
    @State private var pointed: Int?
    @Namespace private var corners
    @Environment(\.displayScale) private var display
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var element: LibraryIndex.Element { scene.element }
    private var pick: LibraryIndex.Pick { scene.pick }

    /// What a place in the pictures is measured by. A zoom, another way to compare, or another window size changes how they
    /// fit, and the place that shows is kept (R192).
    private struct Sight: Equatable {
        var paths: [String]
        var mode: LibraryModel.Mode
        var fit: LibraryIndex.Fit
    }

    var body: some View {
        GeometryReader { geometry in
            stage(scene.versions, in: geometry.size)
        }
    }

    private func stage(_ shown: [LibraryIndex.Version], in size: CGSize) -> some View {
        let sized = shown.map { (version: $0, pixels: pictures[$0.imagePath]!.pixels) }
        let layout = LibraryIndex.stage(sized)
        let header: CGFloat = 52
        let sideBySide = shown.count == 2 && model.mode == .sideBySide
        let columns: CGFloat = sideBySide ? 2 : 1
        let gap: CGFloat = 32
        let available = CGSize(width: ((size.width - 2 * LibraryTokens.stageMargin - gap * (columns - 1)) / columns).rounded(.down),
                               height: (size.height - header - 24).rounded(.down))
        // One scale for both, then the zoom.
        let scale = LibraryIndex.stageScale(sized, cell: layout.cell, in: available, display: display) * scene.zoom * pinch
        // Zoomed in, it stops at the margins and scrolls.
        let fit = LibraryIndex.Fit(cell: CGSize(width: layout.cell.width * scale, height: layout.cell.height * scale), in: available)
        return ZStack {
            canvas(shown, layout: layout.pictures, scale: scale, fit: fit, gap: gap)
        }
        .frame(width: size.width, height: size.height)
        .contentShape(Rectangle())
        .coordinateSpace(.named(Self.space))
        // Simultaneous: a button keeps a pinch on it from a plain gesture around it, and the two sides are buttons.
        .simultaneousGesture(MagnifyGesture().onChanged { value in
            if held == nil { held = (value.startLocation, sideBySide && value.startLocation.x > size.width / 2 ? 1 : 0, scrolled) }
            pinch = min(max(value.magnification, LibraryModel.zooms.lowerBound / scene.zoom), LibraryModel.zooms.upperBound / scene.zoom)
        }.onEnded { _ in
            model.zoom = scene.zoom * pinch
            pinch = 1
            held = nil
        })
        .onChange(of: Sight(paths: scene.paths, mode: model.mode, fit: fit)) { old, new in
            guard old.paths == new.paths else { return }
            let fingers = held.map { CGPoint(x: $0.fingers.x - middles[$0.side].x, y: $0.fingers.y - middles[$0.side].y) }
            scrolled = new.fit.scrolled(from: old.fit, at: held?.place ?? scrolled, around: fingers ?? .zero)
            held?.place = scrolled
            scroll.scrollTo(point: scrolled)
        }
        // Another element opens with Slide's line in the middle, as it opens at its own size.
        .onChange(of: element.id) { line = SlideLine() }
    }

    private static let space = "stage"

    @ViewBuilder
    private func canvas(_ shown: [LibraryIndex.Version], layout: [CGRect], scale: CGFloat, fit: LibraryIndex.Fit, gap: CGFloat) -> some View {
        let (cell, view) = (fit.cell, fit.view)
        if shown.count == 1 {
            // No strip below: the picture itself has what a version in it gives (R193).
            column(shown[0], rect: layout[0], scale: scale, cell: cell, view: view)
                .modifier(VersionActions(version: shown[0]) { model.trash(element, shown[0]) })
        } else if model.mode == .sideBySide {
            let scrolls = fit.hidden != .zero
            HStack(alignment: .center, spacing: gap) {
                ForEach([0, 1], id: \.self) { side in
                    selectable(shown[side]) {
                        VStack(alignment: .leading, spacing: 12) {
                            heading(shown[side])
                            placed(shown[side], rect: layout[side], scale: scale)
                                .frame(width: cell.width, height: cell.height, alignment: .topLeading)
                                .offset(x: scrolls ? -scrolled.x : 0, y: scrolls ? -scrolled.y : 0)
                                .frame(width: view.width, height: view.height, alignment: .topLeading)
                                .clipShape(RoundedRectangle(cornerRadius: LibraryTokens.pictureRadius))
                                .modifier(Middle(at: $middles[side], in: Self.space))
                                .overlay(alignment: .topLeading) {
                                    mark(shown[side], side, around: frame(layout[side], scale: scale, scrolled: scrolls ? scrolled : .zero, in: view))
                                }
                        }
                    }
                }
            }
            .overlay { if scrolls { SharedScroll(hidden: fit.hidden, position: $scroll, place: $scrolled) { select(shown[$0]) } } }
            // Of the two sides and the scroll over them: when a zoom brings that one or takes it away, the pointer stays on its side.
            .onContinuousHover { phase in
                if case .active(let at) = phase { point(at.x < view.width + gap / 2 ? 0 : 1, true) } else if let pointed { point(pointed, false) }
            }
            .onDisappear { pointed = nil }
            .animation(reduceMotion ? nil : LibraryTokens.hover, value: pick.side)
        } else if model.mode == .slide {
            VStack(spacing: 12) {
                // As wide as the pictures, or as its two headings over a small element, which stays in the middle.
                HStack(spacing: 24) {
                    selectable(shown[0]) { heading(shown[0]) }.onHover { point(0, $0) }
                    Spacer(minLength: 0)
                    selectable(shown[1]) { heading(shown[1]) }.onHover { point(1, $0) }
                }
                .frame(minWidth: view.width)
                .fixedSize(horizontal: true, vertical: false)
                ScrollView([.horizontal, .vertical]) {
                    Slide(left: placed(shown[0], rect: layout[0], scale: scale),
                          right: placed(shown[1], rect: layout[1], scale: scale), cell: cell, line: $line)
                }
                .modifier(ZoomedScroll(position: $scroll, place: $scrolled))
                .frame(maxWidth: view.width, maxHeight: view.height)
                .clipShape(RoundedRectangle(cornerRadius: LibraryTokens.pictureRadius))
                .modifier(Middle(at: $middles[0], in: Self.space))
                // Not in the scroll: it would cut them off at its edge.
                .overlay(alignment: .topLeading) {
                    AtLine(line) { at in
                        ZStack(alignment: .topLeading) {
                            ForEach([0, 1], id: \.self) { side in
                                let part = LibraryIndex.part(of: layout[side], side: side, line: cell.width * at / scale)
                                mark(shown[side], side, around: frame(part, scale: scale, scrolled: scrolled, in: view))
                            }
                        }
                    }
                }
            }
            .animation(reduceMotion ? nil : LibraryTokens.hover, value: pick.side)
        } else {
            // The picked one first; a click shows the other, and the arrows are for the one that shows.
            let showing = (shown[0].number == pick.picked) == (pick.side == .picked) ? 0 : 1
            column(shown[showing], rect: layout[showing], scale: scale, cell: cell, view: view)
                .onTapGesture { model.updatePick { $0.select(shown[1 - showing].number) } }
                .help("Click to flip")
        }
    }

    private func column(_ version: LibraryIndex.Version, rect: CGRect, scale: CGFloat, cell: CGSize, view: CGSize) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            heading(version)
            ScrollView([.horizontal, .vertical]) {
                placed(version, rect: rect, scale: scale)
                    .frame(width: cell.width, height: cell.height, alignment: .topLeading)
            }
            .scrollDisabled(scene.zoom * pinch <= 1)
            .modifier(ZoomedScroll(position: $scroll, place: $scrolled))
            .frame(maxWidth: view.width, maxHeight: view.height)
            .clipShape(RoundedRectangle(cornerRadius: LibraryTokens.pictureRadius))
            .modifier(Middle(at: $middles[0], in: Self.space))
        }
    }

    private func select(_ version: LibraryIndex.Version) { model.updatePick { $0.select(version.number) } }

    /// The pointer can be on the next side before it is told to leave this one.
    private func point(_ side: Int, _ inside: Bool) {
        guard inside != (pointed == side) else { return }
        withAnimation(reduceMotion ? nil : LibraryTokens.hover) { pointed = inside ? side : nil }
    }

    /// R192: a click on a side gives it the arrows, the strip, and ⌫. Two versions have no third to bring in.
    @ViewBuilder
    private func selectable(_ version: LibraryIndex.Version, @ViewBuilder side: () -> some View) -> some View {
        if pick.showsAll {
            side()
        } else {
            Button { select(version) } label: { side().contentShape(Rectangle()) }
                .buttonStyle(StillButton())
                .help(marks(version) ? "← and → change this version" : "Click to change this version with ← and →")
                .accessibilityAddTraits(marks(version) ? .isSelected : [])
        }
    }

    private func marks(_ version: LibraryIndex.Version) -> Bool { !pick.showsAll && version.number == pick.selected }

    /// The corners of a side: the ones its version has in the strip, in the same color (R196.1). The side that is not selected has
    /// them pale while the pointer is on it. Two views, as in the strip: clicked, the pale ones stay as the others come over.
    @ViewBuilder
    private func mark(_ version: LibraryIndex.Version, _ side: Int, around frame: CGRect) -> some View {
        if frame.isNull {
            // Zoomed in, a small picture can be scrolled out whole.
            EmptyView()
        } else if marks(version) {
            corners(version, around: frame, pale: false)
        } else if pointed == side, !pick.showsAll {
            corners(version, around: frame, pale: true)
        }
    }

    private func corners(_ version: LibraryIndex.Version, around frame: CGRect, pale: Bool) -> some View {
        SelectionCorners()
            .stroke(pick.color(of: version.number), style: StrokeStyle(lineWidth: LibraryTokens.cornerStroke, lineCap: .square))
            .opacity(pale ? LibraryTokens.cornerPointed : 1)
            .matchedGeometryEffect(id: pale ? "pointed" : "selected", in: corners)
            .frame(width: frame.width, height: frame.height)
            .offset(x: frame.minX, y: frame.minY)
            .allowsHitTesting(false)
    }

    /// What shows of a picture, in its cell's view.
    private func frame(_ rect: CGRect, scale: CGFloat, scrolled: CGPoint, in view: CGSize) -> CGRect {
        CGRect(x: rect.minX * scale - scrolled.x, y: rect.minY * scale - scrolled.y, width: rect.width * scale, height: rect.height * scale)
            .intersection(CGRect(origin: .zero, size: view))
    }

    private func heading(_ version: LibraryIndex.Version) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            if LibraryIndex.Facts(element).versions {
                Text("\(version.number)")
                    .font(LibraryTokens.display(LibraryTokens.title))
                    .tracking(LibraryTokens.tracking(LibraryTokens.title))
                    .foregroundStyle(pick.color(of: version.number))
            }
            Text(LibraryText.date(version.date, now: model.today)).font(LibraryTokens.small)
                .foregroundStyle(marks(version) ? LibraryTokens.ink : LibraryTokens.secondary)
        }
        .monospacedDigit()
        .lineLimit(1)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(LibraryText.spoken(name: element.name, number: version.number, of: element.versions.count, date: version.date, now: model.today))
    }

    /// The picture at its place in the cell, on the surface, with nothing behind it (R197).
    private func placed(_ version: LibraryIndex.Version, rect: CGRect, scale: CGFloat) -> some View {
        Group {
            if let picture = pictures[version.imagePath] {
                Image(nsImage: picture.image).resizable().interpolation(.high)
            }
        }
        .frame(width: rect.width * scale, height: rect.height * scale)
        .background(LibraryTokens.surface)
        .clipShape(RoundedRectangle(cornerRadius: LibraryTokens.pictureRadius))
        .modifier(PictureEdge(radius: LibraryTokens.pictureRadius))
        .offset(x: rect.minX * scale, y: rect.minY * scale)
    }
}

/// A picture you click stays as it is: the plain style dims it while the button is down.
private struct StillButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { configuration.label }
}

/// R192: a scroll that a zoom moves as well, and that says where it is.
private struct ZoomedScroll: ViewModifier {
    @Binding var position: ScrollPosition
    @Binding var place: CGPoint

    func body(content: Content) -> some View {
        content.scrollPosition($position)
            // They would lie on the pictures: with a mouse they are always there, 16 pt wide.
            .scrollIndicators(.never)
            .onScrollGeometryChange(for: CGPoint.self) { $0.contentOffset } action: { _, offset in place = offset }
    }
}

/// Says where the middle of a view is in `space`.
private struct Middle: ViewModifier {
    @Binding var at: CGPoint
    let space: String

    init(at: Binding<CGPoint>, in space: String) { (_at, self.space) = (at, space) }

    func body(content: Content) -> some View {
        content.onGeometryChange(for: CGPoint.self) { [space] geometry in
            let frame = geometry.frame(in: .named(space))
            return CGPoint(x: frame.midX, y: frame.midY)
        } action: { at = $0 }
    }
}

/// R192: zoomed in Side by side, one scroll over both pictures, so they always show the same place. It lies over the two
/// sides, so a click on it is for the one under it: 0 or 1.
private struct SharedScroll: View {
    /// How much of a picture's cell does not show.
    let hidden: CGSize
    @Binding var position: ScrollPosition
    @Binding var place: CGPoint
    let click: (Int) -> Void

    var body: some View {
        GeometryReader { area in
            ScrollView([.horizontal, .vertical]) {
                HStack(spacing: 0) {
                    // They part in the middle of what shows, wherever that is.
                    button(0).frame(width: max(area.size.width / 2 + place.x, 0))
                    button(1)
                }
                .frame(width: area.size.width + hidden.width, height: area.size.height + hidden.height)
            }
            .modifier(ZoomedScroll(position: $position, place: $place))
        }
    }

    private func button(_ side: Int) -> some View {
        Button { click(side) } label: { Color.clear.contentShape(Rectangle()) }
            .buttonStyle(StillButton())
            .accessibilityHidden(true)
    }
}

/// R192: Side by side, Slide, and Flip.
struct ModePicker: View {
    @Binding var mode: LibraryModel.Mode

    var body: some View {
        HStack(spacing: 2) {
            ForEach(LibraryModel.Mode.allCases) { item in
                Button { mode = item } label: {
                    Text(item.rawValue)
                        .padding(.horizontal, 14)
                        .frame(height: LibraryTokens.choice)
                        .background { if mode == item { ChosenCapsule() } }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(mode == item ? .isSelected : [])
            }
        }
        .choiceTrack()
    }
}

/// R192: the info column: the name, how many versions, first, latest, source, the picked version's code change, and the
/// notes, newest first, each with the number of the version it was written on. With one version, what `Facts` keeps.
private struct InfoColumn: View {
    let element: LibraryIndex.Element
    let pick: LibraryIndex.Pick
    let model: LibraryModel
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        ZStack(alignment: .topLeading) {
            LibraryTokens.surface
            VStack(spacing: 0) {
                paging.frame(height: LibraryTokens.titleBar)
                ScrollView(.vertical) { content }
            }
        }
        .overlay(alignment: .leading) { Rectangle().fill(contrast == .increased ? LibraryTokens.ink : LibraryTokens.hairline).frame(width: 1) }
    }

    /// R192: which element of the list this is, and the ones before and after it there. The versions are paged in the strip.
    @ViewBuilder private var paging: some View {
        HStack(spacing: 0) {
            if let place = model.place, place.count > 1 {
                Text(LibraryText.place(place.number, of: place.count))
                    .font(LibraryTokens.small)
                    .monospacedDigit()
                    .foregroundStyle(LibraryTokens.secondary)
                Spacer()
                chevron("chevron.left", label: "Previous element", key: "A", to: place.previous)
                chevron("chevron.right", label: "Next element", key: "D", to: place.next)
            }
        }
        .padding(.leading, 22)
        .padding(.trailing, 14)
    }

    private func chevron(_ symbol: String, label: String, key: String, to id: String?) -> some View {
        Button { model.open(id: id) } label: {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .medium))
                .frame(width: LibraryTokens.choice, height: LibraryTokens.choice)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(id == nil)
        .opacity(id == nil ? 0.35 : 1)
        .help("\(label) (\(key))")
        .accessibilityLabel(label)
    }

    private var content: some View {
            let facts = LibraryIndex.Facts(element)
            let change = element.versions[pick.picked - 1].diffStat.flatMap(GitFacts.summaryLine(of:))
            return VStack(alignment: .leading, spacing: 0) {
                if facts.name {
                    Text(element.name)
                        .font(LibraryTokens.display(LibraryTokens.elementName))
                        .tracking(LibraryTokens.tracking(LibraryTokens.elementName))
                        .lineLimit(2)
                        // A name can be a picture's whole description: up to 295 characters in Malik's folder.
                        .help(element.name)
                }
                if facts.versions {
                    Text(LibraryText.versions(element.versions.count))
                        .foregroundStyle(LibraryTokens.secondary)
                        .padding(.top, 2)
                }
                Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 12, verticalSpacing: 8) {
                    if facts.versions {
                        row("First", LibraryText.date(element.first, now: model.today))
                        row("Latest", LibraryText.date(element.latest, now: model.today))
                    }
                    row(element.pageTitle, element.page)
                    if let line = element.sourceLine {
                        GridRow {
                            label("Source")
                            // Its letters are 2 pt smaller than the label's. In a value of two lines the grid would lift the row by that.
                            source(line).padding(.top, 2)
                        }
                    }
                    if let change { row("Change", change) }
                }
                .monospacedDigit()
                .padding(.top, facts.name ? 22 : 0)
                if !element.notes.isEmpty {
                    hairline.padding(.vertical, 20)
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(element.notes.enumerated()), id: \.offset) { offset, note in
                            if offset > 0 { hairline.padding(.vertical, 14) }
                            HStack(alignment: .firstTextBaseline, spacing: 12) {
                                if facts.versions {
                                    Text("\(note.version)")
                                        .font(LibraryTokens.lead)
                                        .foregroundStyle(pick.color(of: note.version))
                                        .frame(minWidth: 12, alignment: .leading)
                                }
                                VStack(alignment: .leading, spacing: 4) {
                                    if facts.noteDates {
                                        Text(LibraryText.date(note.date, now: model.today)).font(LibraryTokens.small).foregroundStyle(LibraryTokens.secondary)
                                    }
                                    Text(note.text).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                                }
                            }
                            .monospacedDigit()
                        }
                    }
                }
            }
            .font(LibraryTokens.body)
            .padding(.horizontal, 22)
            .padding(.bottom, 24)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var hairline: some View {
        Rectangle().fill(contrast == .increased ? LibraryTokens.ink : LibraryTokens.hairline).frame(height: 1)
    }

    private func row(_ title: String, _ value: String) -> some View {
        GridRow {
            label(title)
            Text(value)
        }
    }

    private func label(_ title: String) -> some View {
        Text(title).foregroundStyle(LibraryTokens.secondary).frame(width: LibraryTokens.infoLabel, alignment: .leading)
    }

    /// R192: a click on Source opens the file where it is, or shows it in Finder when opening would run it (`SourceClick`). One that
    /// is gone is no link, and says so.
    @ViewBuilder
    private func source(_ line: String) -> some View {
        // No check while drawing: a project in Documents can make that wait on a permission. The index looked, and the click looks
        // again, both off the main actor.
        if element.sourceGone {
            VStack(alignment: .leading, spacing: 2) {
                Text(line).font(LibraryTokens.mono)
                Text("File not found").font(LibraryTokens.small).foregroundStyle(LibraryTokens.secondary)
            }
            .help(element.sourceFile ?? line)
        } else if let file = element.sourceFile, file.hasPrefix("/") {
            Button {
                let url = URL(filePath: file)
                Task {
                    switch await Task.detached(operation: { SourceClick.action(for: url) }).value {
                    case .open: NSWorkspace.shared.open(url)
                    case .showInFinder: NSWorkspace.shared.activateFileViewerSelecting([url])
                    // It went after the index looked.
                    case .nothing: model.reload()
                    }
                }
            } label: {
                Text(line).font(LibraryTokens.mono).underline()
            }
            .buttonStyle(.plain)
            .help(file)
        } else {
            Text(line).font(LibraryTokens.mono)
        }
    }
}

/// specs/library.md R192: what a click on Source does with its file. The path comes from a sidecar, which anyone can
/// write, and opening a file in its app can run it: an app or another package, a file marked executable, a script Terminal
/// or a launcher runs, Terminal settings. Those are shown in Finder instead; for a missing file there is nothing to open.
enum SourceClick: Equatable {
    case open, showInFinder, nothing

    nonisolated static func action(for url: URL) -> SourceClick {
        let url = url.resolvingSymlinksInPath()
        guard let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .isExecutableKey, .contentTypeKey]) else { return .nothing }
        let runs = [UTType.shellScript, UTType("com.apple.terminal.settings")].compactMap { $0 }
        let type = values.contentType ?? UTType(filenameExtension: url.pathExtension)
        guard values.isRegularFile == true, values.isExecutable != true, !runs.contains(where: { type?.conforms(to: $0) == true }) else {
            return .showInFinder
        }
        return .open
    }
}
