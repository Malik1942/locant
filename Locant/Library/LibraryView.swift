import AppKit
import SwiftUI

/// specs/library.md R188: the window's two pages.
struct LibraryRoot: View {
    @Bindable var model: LibraryModel
    let point: () -> Void

    var body: some View {
        Group {
            switch model.page {
            case .list: LibraryList(model: model, point: point)
            case .element: ElementPage(model: model)
            }
        }
        .frame(minWidth: LibraryTokens.windowMinimum.width, minHeight: LibraryTokens.windowMinimum.height)
        // Both pages place themselves from the window's top edge: the element page's bar sits in the title bar row.
        .ignoresSafeArea(.container, edges: .top)
        .background(LibraryTokens.ground)
        // R193: ⌘Z puts back what Move to Trash took.
        .background { Button("Undo") { model.undo() }.keyboardShortcut("z").hidden() }
        .foregroundStyle(LibraryTokens.ink)
    }
}

// MARK: - The list (R189–R191, R194)

struct LibraryList: View {
    @Bindable var model: LibraryModel
    let point: () -> Void
    @Namespace private var corners
    @State private var hovered: String?
    @FocusState private var searching: Bool

    var body: some View {
        VStack(spacing: 0) {
            top
            let days = model.days
            if !model.loaded {
                Spacer()
            } else if model.index.elements.isEmpty {
                LibraryEmpty(point: point)
            } else if days.isEmpty {
                Spacer()
                Text("No matches").foregroundStyle(LibraryTokens.secondary)
                Spacer()
            } else {
                ScrollView(.vertical) {
                    LazyVStack(alignment: .leading, spacing: 36) {
                        ForEach(days) { day in
                            DayView(day: day, model: model, hovered: $hovered, corners: corners)
                        }
                    }
                    .padding(.top, 16)
                    .padding(.bottom, 40)
                    .background(alignment: .topLeading) { RailLine() }
                }
            }
        }
    }

    private var top: some View {
        HStack(spacing: 16) {
            Text("Library")
                .font(LibraryTokens.display(34))
                .tracking(LibraryTokens.tracking(34))
                .padding(.trailing, 8)
            ProjectFilter(model: model)
            Spacer(minLength: 16)
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").foregroundStyle(LibraryTokens.secondary)
                TextField("Search", text: $model.query)
                    .textFieldStyle(.plain)
                    .focused($searching)
                    .onExitCommand { model.query = ""; searching = false }
            }
            .padding(.horizontal, 14)
            .frame(minWidth: 150, maxWidth: 260, minHeight: 32, maxHeight: 32)
            .libraryGlass()
            // R191: ⌘F.
            .background { Button("Search") { searching = true }.keyboardShortcut("f").hidden() }
            SettingsButton()
        }
        .padding(.leading, 76)
        .padding(.trailing, 24)
        .padding(.top, LibraryTokens.titleBar)
        .padding(.bottom, 12)
    }
}

/// R189: the rail's hairline, behind the dots.
private struct RailLine: View {
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        Rectangle()
            .fill(contrast == .increased ? LibraryTokens.ink : LibraryTokens.hairline)
            .frame(width: 1)
            .padding(.leading, LibraryTokens.railWidth + 19.5)
            .frame(maxHeight: .infinity)
    }
}

private struct DayView: View {
    let day: LibraryIndex.Day
    @Bindable var model: LibraryModel
    @Binding var hovered: String?
    let corners: Namespace.ID

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            VStack(alignment: .trailing, spacing: 2) {
                Text(LibraryText.day(day.date)).font(.system(size: 15, weight: .semibold))
                Text(LibraryText.elements(day.count)).font(.system(size: 13)).foregroundStyle(LibraryTokens.secondary)
            }
            .monospacedDigit()
            .frame(width: LibraryTokens.railWidth, alignment: .trailing)
            Circle()
                .fill(LibraryTokens.ink)
                .frame(width: 9, height: 9)
                .padding(.top, 6)
                .padding(.horizontal, 15.5)
            VStack(alignment: .leading, spacing: 28) {
                ForEach(day.rows) { element in
                    ElementRow(element: element, rowDay: day.date, model: model, hovered: $hovered, corners: corners)
                }
                if !day.singles.isEmpty {
                    Flow(spacing: 10) {
                        ForEach(day.singles) { element in
                            VersionTile(element: element, version: element.versions[0], size: LibraryTokens.singlePicture,
                                        marked: hovered == element.versions[0].id ? .pointed : nil, corners: corners,
                                        hovered: $hovered, trash: { model.trash(element, element.versions[0]) }) { model.open(element) }
                        }
                        Text(LibraryText.singles(day.singles.count))
                            .font(.system(size: 13))
                            .foregroundStyle(LibraryTokens.secondary)
                            .frame(height: LibraryTokens.singlePicture.height)
                            .padding(.leading, 10)
                    }
                }
            }
            .padding(.trailing, 24)
        }
    }
}

/// R189: an element with versions, its versions from first to latest.
private struct ElementRow: View {
    let element: LibraryIndex.Element
    let rowDay: Date
    @Bindable var model: LibraryModel
    @Binding var hovered: String?
    let corners: Namespace.ID

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button { model.open(element) } label: {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(element.name).font(.system(size: 17, weight: .semibold)).lineLimit(1)
                    Text(element.page).font(.system(size: 13)).foregroundStyle(LibraryTokens.secondary).lineLimit(1)
                    if let line = element.sourceLine {
                        Text(line).font(LibraryTokens.mono).foregroundStyle(LibraryTokens.secondary).lineLimit(1)
                    }
                }
            }
            .buttonStyle(.plain)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 0) {
                    ForEach(element.versions) { version in
                        VStack(alignment: .leading, spacing: 10) {
                            VersionTile(element: element, version: version, size: LibraryTokens.rowPicture,
                                        marked: hovered == version.id ? .pointed : nil, corners: corners,
                                        hovered: $hovered, trash: { model.trash(element, version) }) { model.open(element, version: version.number) }
                            NumberLine(number: version.number, last: version.number == element.versions.count,
                                       time: LibraryText.time(version.date, rowDay: rowDay),
                                       blue: hovered == version.id, width: LibraryTokens.rowPicture.width + 18)
                        }
                        .padding(.trailing, 18)
                    }
                }
                .padding(LibraryTokens.cornerOutset + 2)
            }
            // R189: a row longer than the window opens at its latest version; a short one starts at the left.
            .defaultScrollAnchor(.leading, for: .alignment)
            .defaultScrollAnchor(.trailing, for: .initialOffset)
            .padding(-(LibraryTokens.cornerOutset + 2))
        }
    }
}

/// R196.2: a version's number, a hairline to the next, and its time below.
struct NumberLine: View {
    let number: Int
    let last: Bool
    let time: String
    var blue: Bool = false
    var gray: Bool = false
    let width: CGFloat
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Text("\(number)")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(blue ? LibraryTokens.blue : gray ? LibraryTokens.secondary : LibraryTokens.ink)
                if !last {
                    Rectangle().fill(contrast == .increased ? LibraryTokens.ink : LibraryTokens.hairline).frame(height: 1)
                }
            }
            Text(time).font(.system(size: 13)).foregroundStyle(LibraryTokens.secondary)
        }
        .monospacedDigit()
        .frame(width: width, alignment: .leading)
    }
}

/// A version's picture: the button that opens it, the corners when it is marked, and VoiceOver's words (R197).
struct VersionTile: View {
    enum Mark { case pointed, picked, compared }

    let element: LibraryIndex.Element
    let version: LibraryIndex.Version
    let size: CGSize
    let marked: Mark?
    let corners: Namespace.ID
    @Binding var hovered: String?
    var cornersID: String = "pointer"
    let trash: () -> Void
    let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            VersionPicture(version: version, size: size)
                .clipShape(RoundedRectangle(cornerRadius: LibraryTokens.pictureRadius))
        }
        .buttonStyle(.plain)
        // R193: a version dragged out of the window is its PNG file.
        .onDrag { NSItemProvider(contentsOf: URL(filePath: version.imagePath)) ?? NSItemProvider() }
        .contextMenu {
            Button("Copy Image") {
                if let data = try? Data(contentsOf: URL(filePath: version.imagePath)) { PasteboardWriter.write(png: data) }
            }
            Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([URL(filePath: version.imagePath)]) }
            Divider()
            Button("Move to Trash") { trash() }
        }
        .overlay {
            if let marked {
                SelectionCorners()
                    .stroke(marked == .compared ? LibraryTokens.secondary : marked == .picked ? LibraryTokens.blue : LibraryTokens.blue,
                            style: StrokeStyle(lineWidth: LibraryTokens.cornerStroke, lineCap: .square))
                    .matchedGeometryEffect(id: cornersID, in: corners)
                    .allowsHitTesting(false)
            }
        }
        .onHover { inside in
            withAnimation(reduceMotion ? nil : LibraryTokens.hover) {
                if inside { hovered = version.id } else if hovered == version.id { hovered = nil }
            }
        }
        .accessibilityLabel(LibraryText.spoken(name: element.name, number: version.number, of: element.versions.count, date: version.date))
    }
}

/// R261: a version's picture on the surface, placed so that its element shows whole; decoded off the main thread and kept small.
struct VersionPicture: View {
    let version: LibraryIndex.Version
    let size: CGSize
    @State private var loaded: (image: NSImage, pixels: CGSize)?

    var body: some View {
        LibraryTokens.surface
            .frame(width: size.width, height: size.height)
            .overlay(alignment: .topLeading) {
                if let loaded {
                    let place = LibraryIndex.tile(version, pixels: loaded.pixels, in: size)
                    Image(nsImage: loaded.image).resizable().interpolation(.high)
                        .frame(width: place.width, height: place.height)
                        .offset(x: place.minX, y: place.minY)
                        // What sticks out of the tile is cut off by its shape but would still answer the pointer.
                        .allowsHitTesting(false)
                }
            }
            .task(id: version.imagePath) {
                guard let small = await LibraryPictures.shared.thumbnail(version.imagePath) else { return }
                loaded = (NSImage(cgImage: small.picture.image, size: .zero), small.pixels)
            }
    }
}

/// R191: "All" and the projects by latest version, those past the fourth in a menu. A narrow window moves more into the
/// menu rather than squeezing the names.
private struct ProjectFilter: View {
    @Bindable var model: LibraryModel

    var body: some View {
        let projects = model.index.projects
        if !projects.isEmpty {
            ViewThatFits(in: .horizontal) {
                ForEach([4, 3, 2, 1, 0], id: \.self) { count in
                    filter(shown: Array(projects.prefix(count)), more: Array(projects.dropFirst(count))).fixedSize()
                }
            }
        }
    }

    private func filter(shown: [String], more: [String]) -> some View {
        HStack(spacing: 2) {
            item("All", selected: model.project == nil) { model.project = nil }
            ForEach(shown, id: \.self) { project in
                item(project, selected: model.project == project) { model.project = project }
            }
            if !more.isEmpty {
                Menu {
                    ForEach(more, id: \.self) { project in Button(project) { model.project = project } }
                } label: {
                    Text(more.contains(model.project ?? "") ? model.project ?? "More" : "More")
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .padding(.horizontal, 12)
            }
        }
        .padding(3)
        .libraryGlass()
    }

    private func item(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .lineLimit(1)
                .padding(.horizontal, 14)
                .frame(height: 28)
                .background { if selected { Capsule().fill(LibraryTokens.surface) } }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

/// R188: the top bar of both pages ends with Settings.
struct SettingsButton: View {
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Button { openSettings() } label: {
            Image(systemName: "gearshape")
                .font(.system(size: 15))
                .frame(width: 32, height: 32)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .libraryGlass()
        .help("Settings")
        .accessibilityLabel("Settings")
    }
}

/// R194: the two corners around an empty space.
private struct LibraryEmpty: View {
    let point: () -> Void

    var body: some View {
        VStack(spacing: 18) {
            Spacer()
            Color.clear
                .frame(width: 132, height: 88)
                .overlay {
                    SelectionCorners().stroke(LibraryTokens.blue, style: StrokeStyle(lineWidth: LibraryTokens.cornerStroke, lineCap: .square))
                }
                .padding(.bottom, 8)
            Text("Point, don\u{2019}t describe.")
                .font(LibraryTokens.display(22))
                .tracking(LibraryTokens.tracking(22))
            Text("Elements you point at in apps you build appear here, with every version Locant saves.")
                .foregroundStyle(LibraryTokens.secondary)
            Button("Point", action: point)
                .buttonStyle(.plain)
                .padding(.horizontal, 18)
                .frame(height: 32)
                .libraryGlass()
                .padding(.top, 4)
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }
}

/// R189: the line of single versions wraps.
struct Flow: Layout {
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(subviews, width: proposal.width ?? .infinity)
        return CGSize(width: rows.map(\.width).max() ?? 0, height: rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(rows.count - 1, 0)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(subviews, width: bounds.width) {
            var x = bounds.minX
            for index in row.items {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> [(items: [Int], width: CGFloat, height: CGFloat)] {
        var rows: [(items: [Int], width: CGFloat, height: CGFloat)] = []
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            if let last = rows.last, last.width + spacing + size.width <= width {
                rows[rows.count - 1].items.append(index)
                rows[rows.count - 1].width += spacing + size.width
                rows[rows.count - 1].height = max(last.height, size.height)
            } else {
                rows.append(([index], size.width, size.height))
            }
        }
        return rows
    }
}
