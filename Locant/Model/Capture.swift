import CoreGraphics
import Foundation

/// Mirrors `schema/capture.schema.json` v1. Keys the schema requires are always
/// written, so optionals that are nil encode as explicit `null`; keys it leaves
/// optional may be absent when read, whatever their default here.
struct Capture: Codable, Sendable, Equatable {
    var schemaVersion: Int = 1
    var id: String
    var createdAt: String
    var mode: CaptureMode
    var image: ImageInfo
    var source: SourceInfo
    var element: ResolvedElement?
    var note: String
    var ocr: String? = nil
    var iterations: [Iteration] = []
    var resolved: Bool = false
    /// Region captures: every element at least half inside the drawn frame (v0.2).
    var elements: [RegionElement]? = nil
    /// Null-element point captures: the nearest labeled neighbors (v0.2).
    var nearby: [RegionElement]? = nil
    /// v0.8 R58: every element selected with Shift, in order; `element` is the first of them.
    var targets: [CaptureTarget]? = nil
    /// specs/annotate.md R219: a mark of an Annotate round.
    var round: RoundInfo? = nil

    private enum CodingKeys: String, CodingKey {
        case schemaVersion, id, createdAt, mode, image, source, element, note, ocr, iterations, resolved, elements, nearby, targets, round
    }

    func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(schemaVersion, forKey: .schemaVersion)
        try c.encode(id, forKey: .id)
        try c.encode(createdAt, forKey: .createdAt)
        try c.encode(mode, forKey: .mode)
        try c.encode(image, forKey: .image)
        try c.encode(source, forKey: .source)
        try c.encode(element, forKey: .element)
        try c.encode(note, forKey: .note)
        try c.encode(ocr, forKey: .ocr)
        try c.encode(iterations, forKey: .iterations)
        try c.encode(resolved, forKey: .resolved)
        try c.encodeIfPresent(elements, forKey: .elements)
        try c.encodeIfPresent(nearby, forKey: .nearby)
        try c.encodeIfPresent(targets, forKey: .targets)
        try c.encodeIfPresent(round, forKey: .round)
    }
}

extension Capture {
    /// The schema's `required` list decides what must be there, not the defaults above: a sidecar without
    /// `iterations` is valid, and the synthesized decoder refused it, so `list_captures` never showed it.
    /// In an extension so the memberwise initializer stays.
    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try c.decode(Int.self, forKey: .schemaVersion)
        id = try c.decode(String.self, forKey: .id)
        createdAt = try c.decode(String.self, forKey: .createdAt)
        mode = try c.decode(CaptureMode.self, forKey: .mode)
        image = try c.decode(ImageInfo.self, forKey: .image)
        source = try c.decode(SourceInfo.self, forKey: .source)
        element = try c.decode(ResolvedElement?.self, forKey: .element)
        note = try c.decode(String.self, forKey: .note)
        resolved = try c.decode(Bool.self, forKey: .resolved)
        ocr = try c.decodeIfPresent(String.self, forKey: .ocr)
        iterations = try c.decodeIfPresent([Iteration].self, forKey: .iterations) ?? []
        elements = try c.decodeIfPresent([RegionElement].self, forKey: .elements)
        nearby = try c.decodeIfPresent([RegionElement].self, forKey: .nearby)
        targets = try c.decodeIfPresent([CaptureTarget].self, forKey: .targets)
        round = try c.decodeIfPresent(RoundInfo.self, forKey: .round)
    }
}

/// specs/annotate.md R219: which round a mark belongs to. `id` is the first mark's capture id; `order` only grows,
/// so the number people see is the mark's place among those left.
struct RoundInfo: Codable, Sendable, Equatable {
    var id: String
    var order: Int
}

/// v0.8 R58: one of several elements selected with Shift. Each names its own app and window, since
/// the set may span apps: the view in the Simulator and the reference in a browser.
struct CaptureTarget: Codable, Sendable, Equatable {
    var element: ResolvedElement
    var app: AppInfo
    var window: WindowInfo?
    var url: String? = nil
    /// Its own crop when the set did not fit one image. Nil when `image` covers it.
    var imagePath: String? = nil

    private enum CodingKeys: String, CodingKey { case element, app, window, url, imagePath }

    func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(element, forKey: .element)
        try c.encode(app, forKey: .app)
        try c.encode(window, forKey: .window)
        try c.encodeIfPresent(url, forKey: .url)
        try c.encodeIfPresent(imagePath, forKey: .imagePath)
    }
}

/// One element inside a drawn frame, or one neighbor of a null element. No path: it is one of many.
struct RegionElement: Codable, Sendable, Equatable {
    var role: String
    var rawRole: String
    var label: String?
    var identifier: String?
    var identifierSource: IdentifierSource
    var frame: Frame

    private enum CodingKeys: String, CodingKey { case role, rawRole, label, identifier, identifierSource, frame }

    func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(role, forKey: .role)
        try c.encode(rawRole, forKey: .rawRole)
        try c.encode(label, forKey: .label)
        try c.encode(identifier, forKey: .identifier)
        try c.encode(identifierSource, forKey: .identifierSource)
        try c.encode(frame, forKey: .frame)
    }
}

enum CaptureMode: String, Codable, Sendable {
    case fix
    case reference
}

struct ImageInfo: Codable, Sendable, Equatable {
    var path: String
    var widthPt: Double
    var heightPt: Double
    var scale: Double
    var crop: Frame?
}

struct SourceInfo: Codable, Sendable, Equatable {
    var app: AppInfo
    var window: WindowInfo?
    var url: String?
    var simulator: SimulatorInfo?
    /// The project directory that produced the app, when inference found one (v0.3).
    var projectRoot: String? = nil
    /// The project's HEAD at capture time, when it is a repository (v0.4).
    var gitCommit: String? = nil
    /// specs/library.md R202: for a local page, the folder its dev server runs in (R166), the page's project.
    var devServerRoot: String? = nil

    private enum CodingKeys: String, CodingKey { case app, window, url, simulator, projectRoot, gitCommit, devServerRoot }

    func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(app, forKey: .app)
        try c.encode(window, forKey: .window)
        try c.encode(url, forKey: .url)
        try c.encode(simulator, forKey: .simulator)
        try c.encodeIfPresent(projectRoot, forKey: .projectRoot)
        try c.encodeIfPresent(gitCommit, forKey: .gitCommit)
        try c.encodeIfPresent(devServerRoot, forKey: .devServerRoot)
    }
}

struct AppInfo: Codable, Sendable, Equatable {
    var bundleId: String
    var name: String
}

struct WindowInfo: Codable, Sendable, Equatable {
    var title: String?

    private enum CodingKeys: String, CodingKey { case title }

    func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(title, forKey: .title)
    }
}

struct SimulatorInfo: Codable, Sendable, Equatable {
    var device: String
    var appBundleId: String?

    private enum CodingKeys: String, CodingKey { case device, appBundleId }

    func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(device, forKey: .device)
        try c.encode(appBundleId, forKey: .appBundleId)
    }
}

/// Platform-neutral description of the element under the cursor.
struct ResolvedElement: Codable, Sendable, Equatable {
    var role: String
    var rawRole: String
    var label: String?
    var identifier: String?
    var identifierSource: IdentifierSource
    var value: ElementValue?
    var frame: Frame
    var path: [PathEntry]
    /// Present only when `role` is `cluster`: what the computed grouping contains (see `HitRefiner`).
    var members: [ElementMember]? = nil
    /// v0.8: present for elements of a web page or an Electron app, the DOM's own handles.
    var dom: DOMInfo? = nil
    /// specs/web-source.md: the component that rendered a web node and where its code is, read inside a
    /// local page (React development builds). Nil when the page was not asked or had nothing to say.
    var component: ComponentInfo? = nil
    /// specs/source-hints.md R157: where the element's strings sit in the project's source, when Locant looked.
    var sourceHint: SourceHint? = nil
    /// specs/source-hints.md R167: the element's place among the siblings that look like it, on screen.
    var row: RowPosition? = nil

    private enum CodingKeys: String, CodingKey {
        case role, rawRole, label, identifier, identifierSource, value, frame, path, members, dom, component, sourceHint, row
    }

    func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(role, forKey: .role)
        try c.encode(rawRole, forKey: .rawRole)
        try c.encode(label, forKey: .label)
        try c.encode(identifier, forKey: .identifier)
        try c.encode(identifierSource, forKey: .identifierSource)
        try c.encode(value, forKey: .value)
        try c.encode(frame, forKey: .frame)
        try c.encode(path, forKey: .path)
        try c.encodeIfPresent(members, forKey: .members)
        try c.encodeIfPresent(dom, forKey: .dom)
        try c.encodeIfPresent(component, forKey: .component)
        try c.encodeIfPresent(sourceHint, forKey: .sourceHint)
        try c.encodeIfPresent(row, forKey: .row)
    }
}

extension ResolvedElement {
    /// v0.8: the DOM handle a label shows when there is no accessibility identifier: `#id`, else
    /// the first two classes as `.a.b`, else nil.
    var domReadout: String? {
        guard let dom else { return nil }
        if let id = dom.id { return "#" + id }
        guard !dom.classes.isEmpty else { return nil }
        return "." + dom.classes.prefix(2).joined(separator: ".")
    }
}

/// v0.8: what the DOM says about an element in a browser or an Electron app. The `id` attribute is
/// what an agent greps for; the class list is the next best handle when there is no id.
struct DOMInfo: Codable, Sendable, Equatable {
    var id: String?
    var classes: [String]
    /// specs/source-hints.md R171: for a node with no id and no class (a text node), the nearest element
    /// above it that has one. The markup names that element, not the text.
    var parent: Parent? = nil

    struct Parent: Codable, Sendable, Equatable {
        var role: String
        var id: String?
        var classes: [String]
    }

    private enum CodingKeys: String, CodingKey { case id, classes, parent }

    func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(classes, forKey: .classes)
        try c.encodeIfPresent(parent, forKey: .parent)
    }
}

/// One accessibility element inside a visual cluster.
struct ElementMember: Codable, Sendable, Equatable {
    var role: String
    var label: String?
    var identifier: String?

    private enum CodingKeys: String, CodingKey { case role, label, identifier }

    func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(role, forKey: .role)
        try c.encode(label, forKey: .label)
        try c.encode(identifier, forKey: .identifier)
    }
}

enum IdentifierSource: String, Codable, Sendable {
    case declared
    case possiblySymbolName
    case unknown
}

struct PathEntry: Codable, Sendable, Equatable {
    var role: String
    var identifier: String?
    /// v0.8: the DOM handle of a web node, `#id` or `.firstClass`, when it has no accessibility identifier.
    var dom: String? = nil

    private enum CodingKeys: String, CodingKey { case role, identifier, dom }

    func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(role, forKey: .role)
        try c.encode(identifier, forKey: .identifier)
        try c.encodeIfPresent(dom, forKey: .dom)
    }
}

/// A rectangle in global screen points, top-left origin (the accessibility convention).
struct Frame: Codable, Sendable, Hashable {
    var x: Double
    var y: Double
    var w: Double
    var h: Double

    init(x: Double, y: Double, w: Double, h: Double) {
        self.x = x; self.y = y; self.w = w; self.h = h
    }

    init(_ rect: CGRect) {
        self.init(x: rect.origin.x, y: rect.origin.y, w: rect.width, h: rect.height)
    }

    var cgRect: CGRect { CGRect(x: x, y: y, width: w, height: h) }
}

/// The element's value as the schema allows it: string, number, or boolean.
enum ElementValue: Codable, Sendable, Equatable {
    case string(String)
    case number(Double)
    case bool(Bool)

    init(from decoder: any Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let s = try? c.decode(String.self) { self = .string(s); return }
        if let b = try? c.decode(Bool.self) { self = .bool(b); return }
        self = .number(try c.decode(Double.self))
    }

    func encode(to encoder: any Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .string(let s): try c.encode(s)
        case .number(let d): try c.encode(d)
        case .bool(let b): try c.encode(b)
        }
    }
}

/// One Verify record (v0.4). Never produced by the v0.1 app; modeled so the sidecar round-trips.
struct Iteration: Codable, Sendable, Equatable {
    var capturedAt: String
    var imagePath: String
    var gitBefore: String?
    var gitAfter: String?
    var diffStat: String?
    var files: [String]
    /// Where the element was found this time, screen points (v0.4, optional).
    var frame: Frame? = nil
    /// specs/library.md R206: how the element was found (optional). An iteration without one came from the old rule.
    var match: ElementRefinder.Handle? = nil
    /// specs/library.md R206: the rectangle the after-image covers, global points (optional).
    var crop: Frame? = nil

    private enum CodingKeys: String, CodingKey {
        case capturedAt, imagePath, gitBefore, gitAfter, diffStat, files, frame, match, crop
    }

    func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(capturedAt, forKey: .capturedAt)
        try c.encode(imagePath, forKey: .imagePath)
        try c.encode(gitBefore, forKey: .gitBefore)
        try c.encode(gitAfter, forKey: .gitAfter)
        try c.encode(diffStat, forKey: .diffStat)
        try c.encode(files, forKey: .files)
        try c.encodeIfPresent(frame, forKey: .frame)
        try c.encodeIfPresent(match, forKey: .match)
        try c.encodeIfPresent(crop, forKey: .crop)
    }
}

/// What was on screen at hotkey time (R5). Collected before the overlay appears.
struct CaptureContext: Sendable, Equatable {
    var source: SourceInfo
    var frontPID: pid_t
    /// Signals for mode inference (v0.3): where the bundle lives and who signed it.
    var bundlePath: String? = nil
    var teamID: String? = nil
    /// The simulated app's running copy, in the device's container (specs/simulator-project-root.md R105).
    var simulatedBundlePath: String? = nil
}

/// specs/web-source.md: what a page's own framework says about a web node, read by running a script in the page
/// (`WebSourceLocator`). `source` is where this element's JSX is; `renderedAt` is where `name` is used.
struct ComponentInfo: Codable, Sendable, Equatable {
    var framework: String
    /// The nearest component that rendered the element.
    var name: String?
    /// The components above `name`, nearest first.
    var ancestors: [String]
    var props: [ComponentProp]
    var source: SourceLocation?
    var renderedAt: SourceLocation?

    private enum CodingKeys: String, CodingKey { case framework, name, ancestors, props, source, renderedAt }

    func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(framework, forKey: .framework)
        try c.encode(name, forKey: .name)
        try c.encode(ancestors, forKey: .ancestors)
        try c.encode(props, forKey: .props)
        try c.encode(source, forKey: .source)
        try c.encode(renderedAt, forKey: .renderedAt)
    }
}

/// One prop of a component, its value shortened: strings quoted and cut, objects as their keys.
struct ComponentProp: Codable, Sendable, Equatable {
    var name: String
    var value: String
}

/// A place in a source file. `file` is an absolute path on this Mac when Locant found the file,
/// else the path the dev server serves it under (`/src/Library.tsx`).
struct SourceLocation: Codable, Sendable, Equatable {
    var file: String
    var line: Int
    var column: Int?

    private enum CodingKeys: String, CodingKey { case file, line, column }

    func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(file, forKey: .file)
        try c.encode(line, forKey: .line)
        try c.encode(column, forKey: .column)
    }

    var text: String { column.map { "\(file):\(line):\($0)" } ?? "\(file):\(line)" }
}
