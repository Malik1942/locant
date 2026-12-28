import AppKit
import SwiftUI

// Draws the Library in every state it can be in, from a folder of real captures it only reads, and saves each as
// <light|dark>-<state>.png. The window stays behind the others and takes no clicks and no focus. Built by scripts/draw-library.sh.
@main struct DrawLibrary {
    @MainActor static func main() {
        let arguments = CommandLine.arguments
        let look = arguments[1], out = URL(filePath: arguments[2]), captures = URL(filePath: arguments[3]), nothing = URL(filePath: arguments[4])
        let dark = look == "dark"
        let app = NSApplication.shared
        // A program with no bundle starts as one macOS never makes active. It stays so: as an accessory it took the keyboard
        // from the app in front while it drew (Dec 27, 2026).
        precondition(app.activationPolicy() == .prohibited)
        // macOS draws the glass of a window behind others flat, with no shadow and no light on its edge, and nobody uses the
        // Library that way. These windows say they are in front, and still never take the front from anyone. Three of the
        // five have no public name: fine for this tool, never for the app.
        for name in ["isKeyWindow", "isMainWindow", "_hasActiveAppearance", "hasKeyAppearance", "hasMainAppearance"] {
            guard let method = class_getInstanceMethod(NSWindow.self, NSSelectorFromString(name)) else {
                print("no \(name): the glass may be drawn as in a window behind")
                continue
            }
            let yes: @convention(block) (NSWindow) -> Bool = { _ in true }
            method_setImplementation(method, imp_implementationWithBlock(yes))
        }

        func library(_ folder: URL) -> (model: LibraryModel, window: NSWindow) {
            let model = LibraryModel(folder: { folder })
            model.reload()
            let window = LibraryWindow.makeWindow(LibraryRoot(model: model, point: {}))
            window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            window.orderBack(nil)
            return (model, window)
        }
        func save(_ window: NSWindow, _ state: String) async {
            try? await Task.sleep(for: .milliseconds(900))
            let shot = Process()
            shot.executableURL = URL(filePath: "/usr/sbin/screencapture")
            shot.arguments = ["-x", "-o", "-l\(window.windowNumber)", out.appending(path: "\(look)-\(state).png").path]
            try? shot.run()
            shot.waitUntilExit()
        }

        let (model, window) = library(captures), empty = library(nothing)
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.5))
            await save(empty.window, "empty")
            model.query = "zzzz"
            await save(window, "no-match")
            model.query = ""
            await save(window, "list")
            let projects = model.index.projects
            for (state, project) in [("project-first", projects.first), ("project-last", projects.last), ("project-port", projects.first { $0.contains(":") })] {
                guard let project else { continue }
                model.project = project
                await save(window, state)
            }
            model.project = nil

            // Elements by what they are, not by name, so the states stay the same as the captures change.
            let elements = model.index.elements, single = elements.filter { $0.versions.count == 1 }
            func namedByNote(_ element: LibraryIndex.Element) -> Bool { element.notes.first?.text.hasPrefix(element.name) ?? false }
            for (state, element) in [
                ("one", single.first { !$0.notes.isEmpty && !namedByNote($0) }),
                ("one-named-by-note", single.first(where: namedByNote)),
                ("one-no-note", single.first { $0.notes.isEmpty }),
                ("one-long-note", single.max { ($0.notes.first?.text.count ?? 0) < ($1.notes.first?.text.count ?? 0) }),
                ("source-line", elements.first { $0.sourceLine != nil }),
            ] {
                guard let element else { print("no element for \(state)"); continue }
                model.open(element)
                await save(window, state)
            }

            guard let most = elements.max(by: { $0.versions.count < $1.versions.count }), most.versions.count > 1 else {
                print("no element with two versions")
                exit(1)
            }
            for (state, version) in [("latest", most.versions.count), ("first", 1)] {
                model.open(most, version: version)
                model.mode = .sideBySide
                await save(window, "\(state)-side")
                model.mode = .slide
                await save(window, "\(state)-slide")
                model.mode = .flip
                await save(window, "\(state)-flip")
            }
            // The two latest versions that differ most in width: where Slide and the headings are hardest to line up.
            func unevenness(_ element: LibraryIndex.Element) -> CGFloat {
                let widths = element.versions.suffix(2).map { CGFloat(Pictures.image(at: $0.imagePath)?.width ?? 0) }
                return abs(widths[0] - widths[1])
            }
            if let uneven = elements.filter({ $0.versions.count > 1 }).max(by: { unevenness($0) < unevenness($1) }) {
                model.mode = .slide
                model.open(uneven)
                await save(window, "uneven-slide")
            }
            // The lightest picture: what is drawn over the pictures has to show there too.
            func brightness(_ element: LibraryIndex.Element) -> CGFloat {
                guard let last = element.versions.last, let image = Pictures.image(at: last.imagePath) else { return 0 }
                var pixel = [UInt8](repeating: 0, count: 1)
                CGContext(data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 1, space: CGColorSpaceCreateDeviceGray(),
                          bitmapInfo: CGImageAlphaInfo.none.rawValue)?.draw(image, in: CGRect(x: 0, y: 0, width: 1, height: 1))
                return CGFloat(pixel[0])
            }
            if let lightest = elements.filter({ $0.versions.count > 1 }).max(by: { brightness($0) < brightness($1) }) {
                model.mode = .slide
                model.open(lightest)
                await save(window, "lightest-slide")
            }
            model.mode = .sideBySide
            model.open(most)
            let pair = most.versions.suffix(2).compactMap { version in
                Pictures.image(at: version.imagePath).map { (version: version, image: $0) }
            }
            try? LibraryExport.png(pair, picked: most.versions.count, dark: dark)?.write(to: out.appending(path: "\(look)-export.png"))
            window.setContentSize(NSSize(width: 760, height: 480))
            await save(window, "narrow")
            exit(0)
        }
        app.run()
    }
}
