import AppKit
import SwiftUI

/// specs/library.md R193: Export saves a PNG of this comparison or of every version in a row, with numbers and dates, on
/// the window's ground, at twice the size, or less for a row too long for that. It carries no Locant name or mark, and no notes:
/// it goes into someone's own work.
enum LibraryExport {
    static let margin: CGFloat = 32
    static let gap: CGFloat = 24
    /// The number and date above each picture.
    static let heading: CGFloat = 48
    /// The most pixels SwiftUI draws on a side. Past that its picture is empty, and no PNG comes of it.
    static let longest: CGFloat = 16384

    /// The number is nil for the one version of an element.
    typealias Label = (number: String?, date: String)
    typealias Layout = (size: CGSize, column: CGFloat, cell: CGSize, pictures: [CGRect])

    /// The picture's size in points, the width of each version's column, the one cell every version is drawn in (the
    /// stage's, R192), and each version's place. A column is as wide as its cell or, over a small element, as the widest
    /// number and date.
    static func layout(_ versions: [(version: LibraryIndex.Version, pixels: CGSize)], labels: [Label]) -> Layout {
        let stage = LibraryIndex.stage(versions)
        let count = CGFloat(versions.count)
        let column = max(stage.cell.width, labels.map(headingWidth).max() ?? 0)
        let size = CGSize(width: margin * 2 + column * count + gap * max(count - 1, 0), height: margin * 2 + heading + stage.cell.height)
        return (size, column, stage.cell, stage.pictures)
    }

    /// The only words drawn: each version's number and date. One version alone has no number, as on its page (R192).
    static func labels(_ versions: [LibraryIndex.Version], now: Date = .now, calendar: Calendar = .current, locale: Locale = .current) -> [Label] {
        versions.map { (versions.count > 1 ? "\($0.number)" : nil, LibraryText.date($0.date, now: now, calendar: calendar, locale: locale)) }
    }

    /// The heading's sizes: the number's and the date's.
    static let numberSize: CGFloat = 28, dateSize: CGFloat = 13, headingGap: CGFloat = 10

    /// How wide a version's number and date are on one line.
    static func headingWidth(_ label: Label) -> CGFloat {
        func width(_ text: String, _ size: CGFloat, _ weight: NSFont.Weight) -> CGFloat {
            (text as NSString).size(withAttributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: size, weight: weight)]).width
        }
        let number = label.number.map { width($0, numberSize, .semibold) + headingGap } ?? 0
        return (number + width(label.date, dateSize, .regular)).rounded(.up)
    }

    /// The PNG, or nil when it could not be drawn. The number of the `picked` version is blue, as on the page (R196.3).
    @MainActor
    static func png(_ versions: [(version: LibraryIndex.Version, image: CGImage)], picked: Int?, dark: Bool) -> Data? {
        let labels = labels(versions.map(\.version))
        let placed = layout(versions.map { ($0.version, CGSize(width: $0.image.width, height: $0.image.height)) }, labels: labels)
        let view = ExportView(versions: versions, picked: picked, labels: labels, placed: placed)
            .environment(\.colorScheme, dark ? .dark : .light)
        let renderer = ImageRenderer(content: view)
        renderer.scale = min(2, longest / max(placed.size.width, placed.size.height))
        guard let image = renderer.cgImage else { return nil }
        return NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
    }

    /// The file's name: the element's, cut between words when it is longer than 60 characters, and the versions' numbers. Names come
    /// from pages, and one can be a whole caption: macOS did not write a name of 299 (R193).
    static func fileName(_ name: String, numbers: [Int]) -> String {
        let limit = 60, end = (numbers.count > 1 ? " " + numbers.map(String.init).joined(separator: "-") : "") + ".png"
        var short = name
        if name.count > limit {
            let word = name.prefix(limit + 1).lastIndex(where: \.isWhitespace).map { name[..<$0] }
            // A cut that would leave less than half is made inside the word.
            short = String(word.flatMap { $0.count * 2 > limit ? $0 : nil } ?? name.prefix(limit))
            while let last = short.last, " ,;:.-–—([".contains(last) { short.removeLast() }
        }
        // macOS takes 255 bytes, and one character can be many.
        while !short.isEmpty, (short + end).utf8.count > 255 { short.removeLast() }
        return short + end
    }

    /// Writes the PNG. When macOS does not, the alert that says why.
    @MainActor
    static func write(_ data: Data, to url: URL) -> NSAlert? {
        do { try data.write(to: url, options: .atomic) } catch { return NSAlert(error: error) }
        return nil
    }

    /// The alert for a version's picture that is gone or cannot be read.
    @MainActor
    static func unreadable(_ path: String) -> NSAlert {
        do { _ = try Data(contentsOf: URL(filePath: path)) } catch { return NSAlert(error: error) }
        return NSAlert(error: CocoaError(.fileReadCorruptFile, userInfo: [NSFilePathErrorKey: path]))
    }

    @MainActor
    static func show(_ alert: NSAlert, in window: NSWindow?) {
        if let window { alert.beginSheetModal(for: window) } else { alert.runModal() }
    }

    /// Asks where to save, then writes the PNG there. What goes wrong is said.
    @MainActor
    static func save(_ versions: [(version: LibraryIndex.Version, image: CGImage)], picked: Int?, name: String, dark: Bool, in window: NSWindow?) {
        guard let data = png(versions, picked: picked, dark: dark) else { return show(NSAlert(error: CocoaError(.fileWriteUnknown)), in: window) }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.nameFieldStringValue = name
        let write: (NSApplication.ModalResponse) -> Void = { response in
            guard response == .OK, let url = panel.url, let alert = Self.write(data, to: url) else { return }
            // The panel is still there, and a window shows one sheet at a time.
            panel.orderOut(nil)
            show(alert, in: window)
        }
        if let window { panel.beginSheetModal(for: window, completionHandler: write) } else { write(panel.runModal()) }
    }
}

private struct ExportView: View {
    let versions: [(version: LibraryIndex.Version, image: CGImage)]
    let picked: Int?
    let labels: [LibraryExport.Label]
    let placed: LibraryExport.Layout

    var body: some View {
        HStack(alignment: .top, spacing: LibraryExport.gap) {
            ForEach(versions.indices, id: \.self) { index in
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .firstTextBaseline, spacing: LibraryExport.headingGap) {
                        if let number = labels[index].number {
                            Text(number)
                                .font(LibraryTokens.display(LibraryExport.numberSize))
                                .tracking(LibraryTokens.tracking(LibraryExport.numberSize))
                                .foregroundStyle(versions[index].version.number == picked ? LibraryTokens.blue : LibraryTokens.secondary)
                        }
                        Text(labels[index].date).font(.system(size: LibraryExport.dateSize)).foregroundStyle(LibraryTokens.secondary)
                    }
                    .monospacedDigit()
                    .lineLimit(1)
                    .frame(height: LibraryExport.heading, alignment: .topLeading)
                    ZStack(alignment: .topLeading) {
                        let rect = placed.pictures[index]
                        Image(decorative: versions[index].image, scale: 1)
                            .resizable()
                            .interpolation(.high)
                            .frame(width: rect.width, height: rect.height)
                            .background(LibraryTokens.surface)
                            .clipShape(RoundedRectangle(cornerRadius: LibraryTokens.pictureRadius))
                            .offset(x: rect.minX, y: rect.minY)
                    }
                    .frame(width: placed.cell.width, height: placed.cell.height, alignment: .topLeading)
                }
                .frame(width: placed.column, alignment: .leading)
            }
        }
        .padding(LibraryExport.margin)
        .frame(width: placed.size.width, height: placed.size.height, alignment: .topLeading)
        .background(LibraryTokens.ground)
    }
}
