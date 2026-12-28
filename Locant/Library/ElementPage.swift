import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// specs/library.md R192: one element, two of its versions compared on the stage, every version in the strip, and what is
/// known about it in the info column. The comparison canvas came from the Before & After window (R35).
struct ElementPage: View {
    @Bindable var model: LibraryModel
    @Namespace private var corners

    var body: some View {
        if let element = model.element, let pick = model.pick {
            GeometryReader { geometry in
                HStack(spacing: 0) {
                    VStack(spacing: 0) {
                        top(element)
                        Stage(element: element, pick: pick, model: model)
                        if LibraryIndex.Facts(element).versions {
                            ModePicker(mode: $model.mode).padding(.bottom, 18)
                            strip(element, pick: pick)
                        }
                    }
                    .background(LibraryTokens.ground)
                    // R192: the column hides when the window is narrower than 960 pt.
                    if geometry.size.width >= LibraryTokens.infoColumnMinimumWindow {
                        InfoColumn(element: element, pick: pick)
                            .frame(width: LibraryTokens.infoColumn)
                    }
                }
            }
            .background { keys(element) }
        }
    }

    private func top(_ element: LibraryIndex.Element) -> some View {
        HStack(spacing: 10) {
            Button("Library") { model.back() }
                .buttonStyle(.plain)
                .padding(.horizontal, 16)
                .frame(height: 32)
                .libraryGlass()
            HStack(spacing: 0) {
                arrow("chevron.left", label: "Previous element", to: model.neighbor(-1))
                arrow("chevron.right", label: "Next element", to: model.neighbor(1))
            }
            .libraryGlass()
            Spacer()
            exportMenu(element)
            SettingsButton()
        }
        .padding(.leading, 94)
        .padding(.trailing, 24)
        .frame(height: LibraryTokens.titleBar)
    }

    /// R193: Export saves this comparison or every version in a row.
    private func exportMenu(_ element: LibraryIndex.Element) -> some View {
        Menu {
            if let pick = model.pick {
                Button("This Comparison…") { model.export(element, pick.sides.map { element.versions[$0 - 1] }) }
            }
            Button("All Versions…") { model.export(element, element.versions) }
        } label: {
            Text("Export")
                .padding(.horizontal, 16)
                .frame(height: 32)
                .contentShape(Capsule())
        }
        .libraryMenu()
        .libraryGlass()
    }

    private func arrow(_ symbol: String, label: String, to element: LibraryIndex.Element?) -> some View {
        Button { if let element { model.open(element) } } label: {
            Image(systemName: symbol).frame(width: 34, height: 32).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(element == nil)
        .opacity(element == nil ? 0.35 : 1)
        .accessibilityLabel(label)
    }

    /// R192: the strip holds every version. A click picks one, ⌥-click the one to compare it with.
    private func strip(_ element: LibraryIndex.Element, pick: LibraryIndex.Pick) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 0) {
                ForEach(element.versions) { version in
                    let mark: VersionTile.Mark? = version.number == pick.picked ? .picked : version.number == pick.compared ? .compared : nil
                    VStack(alignment: .leading, spacing: 10) {
                        VersionTile(element: element, version: version, size: LibraryTokens.stripPicture, marked: mark, corners: corners,
                                    hovered: .constant(nil), cornersID: mark == .compared ? "compared" : "picked",
                                    trash: { model.trash(element, version) }) {
                            let number = version.number
                            if NSEvent.modifierFlags.contains(.option) {
                                model.updatePick { $0.compare(number) }
                            } else {
                                model.updatePick { $0.pick(number) }
                            }
                        }
                        NumberLine(number: version.number, last: version.number == element.versions.count,
                                   time: LibraryText.date(version.date),
                                   blue: mark == .picked, gray: mark == .compared, width: LibraryTokens.stripPicture.width + 16)
                    }
                    .padding(.trailing, 16)
                }
            }
            .padding(.horizontal, 44)
            .padding(.vertical, LibraryTokens.cornerOutset + 2)
            .animation(LibraryTokens.hover, value: pick)
        }
        .defaultScrollAnchor(.leading, for: .alignment)
        .defaultScrollAnchor(.trailing, for: .initialOffset)
        .padding(.bottom, 22)
    }

    /// R192: ← and → move the picked one; Esc goes back to the list.
    private func keys(_ element: LibraryIndex.Element) -> some View {
        Group {
            Button("") { model.updatePick { $0.move(by: -1) } }.keyboardShortcut(.leftArrow, modifiers: [])
            Button("") { model.updatePick { $0.move(by: 1) } }.keyboardShortcut(.rightArrow, modifiers: [])
            Button("") { model.back() }.keyboardShortcut(.cancelAction)
            // R193: ⌫ is Move to Trash for the picked version.
            Button("") { if let pick = model.pick { model.trash(element, element.versions[pick.picked - 1]) } }
                .keyboardShortcut(.delete, modifiers: [])
            Button("") { model.zoom = min(model.zoom * 1.25, 4) }.keyboardShortcut("=")
            Button("") { model.zoom = max(model.zoom / 1.25, 0.5) }.keyboardShortcut("-")
            Button("") { model.zoom = 1 }.keyboardShortcut("0")
        }
        .hidden()
    }
}

/// R192: the stage compares two versions, drawn at one scale with the elements' top left corners level.
private struct Stage: View {
    let element: LibraryIndex.Element
    let pick: LibraryIndex.Pick
    @Bindable var model: LibraryModel
    @State private var pictures: [String: (image: NSImage, pixels: CGSize)] = [:]
    @State private var split: CGFloat = 0.5
    @State private var flipped = false
    @State private var pinch: CGFloat = 1

    /// The versions on the stage, left to right.
    private var shown: [LibraryIndex.Version] { pick.sides.map { element.versions[$0 - 1] } }

    var body: some View {
        GeometryReader { geometry in
            let ready = shown.allSatisfy { pictures[$0.imagePath] != nil }
            ZStack {
                if ready {
                    canvas(shown, in: geometry.size)
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .contentShape(Rectangle())
            .gesture(MagnifyGesture().onChanged { pinch = $0.magnification }.onEnded { value in
                model.zoom = min(max(model.zoom * value.magnification, 0.5), 4)
                pinch = 1
            })
        }
        .task(id: shown.map(\.imagePath)) {
            for version in shown where pictures[version.imagePath] == nil {
                if let loaded = await LibraryPictures.shared.full(version.imagePath) {
                    pictures[version.imagePath] = (NSImage(cgImage: loaded.picture.image, size: .zero), loaded.pixels)
                }
            }
        }
        .onChange(of: pick) { flipped = false }
    }

    @ViewBuilder
    private func canvas(_ shown: [LibraryIndex.Version], in size: CGSize) -> some View {
        let layout = LibraryIndex.stage(shown.map { ($0, pictures[$0.imagePath]!.pixels) })
        let header: CGFloat = 52
        let sideBySide = shown.count == 2 && model.mode == .sideBySide
        let columns: CGFloat = sideBySide ? 2 : 1
        let gap: CGFloat = 32
        let available = CGSize(width: (size.width - 88 - gap * (columns - 1)) / columns, height: size.height - header - 24)
        // One scale for both: fit the cell, never past twice its points, then the zoom.
        let fit = min(available.width / max(layout.cell.width, 1), available.height / max(layout.cell.height, 1), 2)
        let scale = max(fit, 0.05) * model.zoom * pinch
        let cell = CGSize(width: layout.cell.width * scale, height: layout.cell.height * scale)
        if shown.count == 1 {
            // No strip below: the picture itself has what a version in it gives (R193).
            column(shown[0], rect: layout.pictures[0], scale: scale, cell: cell)
                .modifier(VersionActions(version: shown[0]) { model.trash(element, shown[0]) })
        } else if sideBySide {
            HStack(alignment: .center, spacing: gap) {
                column(shown[0], rect: layout.pictures[0], scale: scale, cell: cell)
                column(shown[1], rect: layout.pictures[1], scale: scale, cell: cell)
            }
        } else if model.mode == .slide {
            VStack(alignment: .leading, spacing: 12) {
                // As wide as the pictures, or as its two headings over a small element.
                HStack(spacing: 24) {
                    heading(shown[0])
                    Spacer(minLength: 0)
                    heading(shown[1])
                }
                .frame(minWidth: min(cell.width, available.width))
                .fixedSize(horizontal: true, vertical: false)
                ScrollView([.horizontal, .vertical]) {
                    SlidePair(left: placed(shown[0], rect: layout.pictures[0], scale: scale),
                              right: placed(shown[1], rect: layout.pictures[1], scale: scale), cell: cell, split: split)
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                        split = min(max(value.location.x / max(cell.width, 1), 0), 1)
                    })
                }
                .frame(maxWidth: min(cell.width, available.width), maxHeight: min(cell.height, available.height))
            }
        } else {
            // The picked one first; a click shows the other.
            let showing = (shown[0].number == pick.picked) != flipped ? 0 : 1
            column(shown[showing], rect: layout.pictures[showing], scale: scale, cell: cell)
                .onTapGesture { flipped.toggle() }
                .help("Click to flip")
        }
    }

    private func column(_ version: LibraryIndex.Version, rect: CGRect, scale: CGFloat, cell: CGSize) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            heading(version)
            ScrollView([.horizontal, .vertical]) {
                placed(version, rect: rect, scale: scale)
                    .frame(width: cell.width, height: cell.height, alignment: .topLeading)
            }
            .scrollDisabled(model.zoom * pinch <= 1)
            .frame(maxWidth: cell.width, maxHeight: cell.height)
        }
    }

    private func heading(_ version: LibraryIndex.Version) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("\(version.number)")
                .font(LibraryTokens.display(LibraryTokens.title))
                .tracking(LibraryTokens.tracking(LibraryTokens.title))
                .foregroundStyle(version.number == pick.picked ? LibraryTokens.blue : LibraryTokens.secondary)
            Text(LibraryText.date(version.date)).font(LibraryTokens.small).foregroundStyle(LibraryTokens.secondary)
        }
        .monospacedDigit()
        .lineLimit(1)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(LibraryText.spoken(name: element.name, number: version.number, of: element.versions.count, date: version.date))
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
        .offset(x: rect.minX * scale, y: rect.minY * scale)
    }
}

/// R192: Slide's two pictures, each on its own side of the line at `split` of the cell.
struct SlidePair<Left: View, Right: View>: View {
    let left: Left
    let right: Right
    let cell: CGSize
    let split: CGFloat

    var body: some View {
        ZStack(alignment: .topLeading) {
            // Cut by the cell, not by the picture's own size: the narrower one would be cut away from the line.
            left.frame(width: cell.width, height: cell.height, alignment: .topLeading)
                .mask(alignment: .leading) { Rectangle().frame(width: cell.width * split) }
            right.frame(width: cell.width, height: cell.height, alignment: .topLeading)
                .mask(alignment: .trailing) { Rectangle().frame(width: cell.width * (1 - split)) }
            // White with a thin dark edge: one of the two shows on any picture.
            Rectangle().fill(LibraryTokens.slideLine).frame(width: 1.5, height: cell.height)
                .padding(.horizontal, 0.5)
                .background(LibraryTokens.slideLineEdge)
                .offset(x: cell.width * split - 1.25)
        }
        .frame(width: cell.width, height: cell.height, alignment: .topLeading)
    }
}

/// R192: Side by side, Slide, and Flip, floating on the glass.
private struct ModePicker: View {
    @Binding var mode: LibraryModel.Mode

    var body: some View {
        HStack(spacing: 2) {
            ForEach(LibraryModel.Mode.allCases) { item in
                Button { mode = item } label: {
                    Text(item.rawValue)
                        .fontWeight(mode == item ? .semibold : .regular)
                        .padding(.horizontal, 14)
                        .frame(height: 28)
                        .background { if mode == item { Capsule().fill(LibraryTokens.surface) } }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .libraryGlass()
    }
}

/// R192: the info column: the name, how many versions, first, latest, source, the picked version's code change, and the
/// notes, newest first, each with the number of the version it was written on. With one version, what `Facts` keeps.
private struct InfoColumn: View {
    let element: LibraryIndex.Element
    let pick: LibraryIndex.Pick
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        ZStack(alignment: .topLeading) {
            LibraryTokens.surface
            ScrollView(.vertical) { content }
        }
        .overlay(alignment: .leading) { Rectangle().fill(contrast == .increased ? LibraryTokens.ink : LibraryTokens.hairline).frame(width: 1) }
    }

    private var content: some View {
            let facts = LibraryIndex.Facts(element)
            let change = element.versions[pick.picked - 1].diffStat.flatMap(GitFacts.summaryLine(of:))
            let rows = facts.versions || element.sourceLine != nil || change != nil
            return VStack(alignment: .leading, spacing: 0) {
                if facts.name {
                    Text(element.name)
                        .font(LibraryTokens.display(LibraryTokens.elementName))
                        .tracking(LibraryTokens.tracking(LibraryTokens.elementName))
                        .lineLimit(2)
                }
                if facts.versions {
                    Text(LibraryText.versions(element.versions.count))
                        .foregroundStyle(LibraryTokens.secondary)
                        .padding(.top, 2)
                }
                if rows {
                    Grid(alignment: .leading, horizontalSpacing: 20, verticalSpacing: 8) {
                        if facts.versions {
                            row("First", LibraryText.date(element.first))
                            row("Latest", LibraryText.date(element.latest))
                        }
                        if let line = element.sourceLine {
                            GridRow {
                                Text("Source").foregroundStyle(LibraryTokens.secondary)
                                source(line)
                            }
                        }
                        if let change { row("Change", change) }
                    }
                    .monospacedDigit()
                    .padding(.top, facts.name ? 22 : 0)
                }
                if !element.notes.isEmpty {
                    if facts.name || rows { hairline.padding(.vertical, 20) }
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(element.notes.enumerated()), id: \.offset) { offset, note in
                            if offset > 0 { hairline.padding(.vertical, 14) }
                            HStack(alignment: .firstTextBaseline, spacing: 12) {
                                if facts.versions {
                                    Text("\(note.version)")
                                        .font(LibraryTokens.lead)
                                        .foregroundStyle(note.version == pick.picked ? LibraryTokens.blue : LibraryTokens.ink)
                                        .frame(minWidth: 12, alignment: .leading)
                                }
                                VStack(alignment: .leading, spacing: 4) {
                                    if facts.noteDates {
                                        Text(LibraryText.date(note.date)).font(LibraryTokens.small).foregroundStyle(LibraryTokens.secondary)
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
            .padding(.top, LibraryTokens.titleBar)
            .padding(.bottom, 24)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var hairline: some View {
        Rectangle().fill(contrast == .increased ? LibraryTokens.ink : LibraryTokens.hairline).frame(height: 1)
    }

    private func row(_ title: String, _ value: String) -> some View {
        GridRow {
            Text(title).foregroundStyle(LibraryTokens.secondary)
            Text(value)
        }
    }

    /// R192: a click on Source opens the file where it is, or shows it in Finder when opening would run it (`SourceClick`).
    @ViewBuilder
    private func source(_ line: String) -> some View {
        // No check while drawing: a project in Documents can make that wait on a permission. The click looks, off the main actor.
        if let file = element.sourceFile, file.hasPrefix("/") {
            Button {
                let url = URL(filePath: file)
                Task {
                    switch await Task.detached(operation: { SourceClick.action(for: url) }).value {
                    case .open: NSWorkspace.shared.open(url)
                    case .showInFinder: NSWorkspace.shared.activateFileViewerSelecting([url])
                    case .nothing: break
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
/// or a launcher runs, Terminal settings. Those are shown in Finder instead; a missing file does nothing.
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
