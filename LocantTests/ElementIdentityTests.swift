import XCTest
@testable import Locant

/// specs/library.md R201, R202: which captures are one element.
final class ElementIdentityTests: XCTestCase {
    private let paths = Paths { _ in nil }

    private func element(role: String = "button", rawRole: String = "AXButton", label: String? = "Save", identifier: String? = nil,
                         value: ElementValue? = nil, dom: DOMInfo? = nil, component: ComponentInfo? = nil,
                         hint: SourceHint? = nil, row: RowPosition? = nil) -> ResolvedElement {
        ResolvedElement(role: role, rawRole: rawRole, label: label, identifier: identifier, identifierSource: identifier == nil ? .unknown : .declared,
                        value: value, frame: Frame(x: 10, y: 10, w: 80, h: 30), path: [], dom: dom, component: component, sourceHint: hint, row: row)
    }

    private func capture(_ element: ResolvedElement?, app: String = "com.malikzhang.oryne", url: String? = nil, simulatorApp: String? = nil,
                         projectRoot: String? = "/Users/m/Oryne", targets: Int = 0, regions: Bool = false) -> Capture {
        var c = Capture(
            id: "20261220-101500-aaaa", createdAt: "2026-12-20T10:15:00-08:00", mode: .fix,
            image: ImageInfo(path: "/tmp/x.png", widthPt: 100, heightPt: 50, scale: 2, crop: Frame(x: 0, y: 0, w: 100, h: 50)),
            source: SourceInfo(app: AppInfo(bundleId: app, name: "App"), window: nil, url: url,
                               simulator: simulatorApp.map { SimulatorInfo(device: "iPhone 18 Pro", appBundleId: $0) }, projectRoot: projectRoot),
            element: element, note: "make it bigger"
        )
        if targets > 0 {
            let target = CaptureTarget(element: element!, app: AppInfo(bundleId: app, name: "App"), window: nil)
            c.targets = Array(repeating: target, count: targets)
        }
        if regions { c.elements = [] }
        return c
    }

    private func handles(_ capture: Capture, project: String? = nil) -> ElementIdentity.Handles? {
        ElementIdentity.handles(of: capture, project: project, paths: paths)
    }

    private func strength(_ a: Capture, _ b: Capture, project: String? = nil) -> ElementIdentity.Strength? {
        guard let ha = handles(a, project: project), let hb = handles(b, project: project) else { return nil }
        return ElementIdentity.strength(ha, hb)
    }

    private func component(_ file: String, _ line: Int) -> ComponentInfo {
        ComponentInfo(framework: "react", name: "Card", ancestors: [], props: [], source: SourceLocation(file: file, line: line, column: 7), renderedAt: nil)
    }

    private func hint(_ kind: SourceHint.Kind, _ places: [SourcePlace]) -> SourceHint {
        SourceHint(kind: kind, strings: ["Save"], places: places, fileCount: places.count)
    }

    // MARK: The table

    func testSameIdentifierInTheSameAppIsOneElement() {
        let a = capture(element(label: "Save", identifier: "save"))
        let b = capture(element(label: "Save draft", identifier: "save"))
        XCTAssertEqual(strength(a, b), .identifier)
        XCTAssertNil(strength(a, capture(element(identifier: "save"), app: "com.other.app")), "another app")
    }

    func testTheAppInsideTheSimulatorIsTheApp() {
        let sim = "com.apple.dt.Devices"
        let a = capture(element(identifier: "save"), app: sim, simulatorApp: "com.malikzhang.oryne")
        XCTAssertEqual(strength(a, capture(element(identifier: "save"), app: sim, simulatorApp: "com.malikzhang.oryne")), .identifier)
        XCTAssertNil(strength(a, capture(element(identifier: "save"), app: sim, simulatorApp: "com.malikzhang.other")))
        XCTAssertEqual(strength(a, capture(element(identifier: "save"), app: "com.apple.iphonesimulator", simulatorApp: "com.malikzhang.oryne")), .identifier,
                       "Simulator.app and Device Hub show the same app")
    }

    func testTheSameSourceLineFromTheComponent() {
        let page = "http://localhost:5173/"
        let a = capture(element(label: "Save", component: component("/Users/m/site/src/Card.tsx", 42)), app: "com.google.Chrome", url: page)
        let b = capture(element(label: "Save now", component: component("/Users/m/site/src/Card.tsx", 42)), app: "com.google.Chrome", url: page)
        XCTAssertEqual(strength(a, b, project: "/Users/m/site"), .sourceLine, "one label contains the other")
        let c = capture(element(label: nil, component: component("/Users/m/site/src/Card.tsx", 42)), app: "com.google.Chrome", url: page)
        XCTAssertEqual(strength(a, c, project: "/Users/m/site"), .sourceLine, "one has none")
        let d = capture(element(label: "Cancel", component: component("/Users/m/site/src/Card.tsx", 42)), app: "com.google.Chrome", url: page)
        XCTAssertNil(strength(a, d, project: "/Users/m/site"), "two labels that do not contain each other")
    }

    func testTheSameSourceLineFromAnOnlyHintWithOnePlace() {
        let only = hint(.only, [SourcePlace(file: "Oryne/Views/Bar.swift", lines: [18])])
        let a = capture(element(label: "Save", hint: only)), b = capture(element(label: "Save", hint: only))
        XCTAssertEqual(strength(a, b), .sourceLine)
        let twoLines = hint(.only, [SourcePlace(file: "Oryne/Views/Bar.swift", lines: [18, 40])])
        XCTAssertEqual(strength(capture(element(label: "Save", hint: twoLines)), capture(element(label: "Save", hint: twoLines))), .label,
                       "two lines are no source line")
        let likeliest = hint(.likeliest, [SourcePlace(file: "Oryne/Views/Bar.swift", lines: [18])])
        XCTAssertEqual(strength(capture(element(label: "Save", hint: likeliest)), capture(element(label: "Save", hint: likeliest))), .label)
    }

    func testAStyleMarkupOrStringFileIsNoSourceLine() {
        let page = "http://localhost:5173/"
        for file in ["/Users/m/site/src/global.css", "/Users/m/site/index.html", "/Users/m/site/Localizable.xcstrings", "/Users/m/site/README.md"] {
            let a = capture(element(role: "group", rawRole: "AXGroup", label: "Hero", hint: hint(.only, [SourcePlace(file: file, lines: [130])])), app: "com.google.Chrome", url: page)
            let b = capture(element(role: "link", rawRole: "AXLink", label: "Hero", hint: hint(.only, [SourcePlace(file: file, lines: [130])])), app: "com.google.Chrome", url: page)
            XCTAssertNil(strength(a, b, project: "/Users/m/site"), file)
        }
    }

    func testAnItemOfARowMatchesByItsLineOnlyWithTheSameLabel() {
        let line = component("/Users/m/site/src/List.tsx", 12)
        let row = RowPosition(index: 2, count: 5, axis: .column)
        let page = "http://localhost:5173/"
        let a = capture(element(label: "Noodles", component: line, row: row), app: "com.google.Chrome", url: page)
        XCTAssertNil(strength(a, capture(element(label: "Noodles soup", component: line, row: row), app: "com.google.Chrome", url: page), project: "/p"))
        XCTAssertEqual(strength(a, capture(element(label: "Noodles", component: line, row: row), app: "com.google.Chrome", url: page), project: "/p"), .sourceLine)
    }

    func testTheSameDOMIdOnThePage() {
        let page = "http://localhost:5173/settings"
        let a = capture(element(label: "Save", dom: DOMInfo(id: "save", classes: [])), app: "com.google.Chrome", url: page)
        let b = capture(element(label: "Save changes", dom: DOMInfo(id: "save", classes: ["btn"])), app: "company.thebrowser.dia", url: page)
        XCTAssertEqual(strength(a, b, project: "/Users/m/site"), .dom, "another browser on the same project")
        XCTAssertNil(strength(a, capture(element(dom: DOMInfo(id: "save", classes: [])), app: "com.google.Chrome", url: "http://localhost:5173/"), project: "/Users/m/site"),
                     "another page")
    }

    func testATextTakesItsParentsDOMId() {
        let page = "http://localhost:5173/"
        let text = element(role: "staticText", rawRole: "AXStaticText", label: nil, value: .string("Save"),
                           dom: DOMInfo(id: nil, classes: [], parent: .init(role: "button", id: "save", classes: [])))
        let button = element(label: "Save", dom: DOMInfo(id: "save", classes: []))
        XCTAssertEqual(strength(capture(text, app: "com.google.Chrome", url: page), capture(button, app: "com.google.Chrome", url: page), project: "/p"), .dom)
    }

    // R201: only a text takes its parent's id, and two texts under one parent match by it only when one contains the
    // other. On Dec 21 two buttons with no id or class inside one `#toolbar` were one element.
    func testOnlyATextTakesItsParentsDOMId() {
        let page = "http://localhost:5173/settings"
        let toolbar = DOMInfo(id: nil, classes: [], parent: .init(role: "group", id: "toolbar", classes: []))
        let save = capture(element(label: "Save", dom: toolbar), app: "com.google.Chrome", url: page)
        let cancel = capture(element(label: "Cancel", dom: toolbar), app: "com.google.Chrome", url: page)
        XCTAssertNil(strength(save, cancel, project: "/p"), "two buttons in one toolbar")
        XCTAssertNil(handles(save, project: "/p")?.domID, "a button does not take its parent's id")

        let card = DOMInfo(id: nil, classes: [], parent: .init(role: "group", id: "card", classes: []))
        func text(_ words: String) -> Capture {
            capture(element(role: "staticText", rawRole: "AXStaticText", label: nil, value: .string(words), dom: card), app: "com.google.Chrome", url: page)
        }
        XCTAssertNil(strength(text("Weeknight noodles"), text("Ready in 20 minutes"), project: "/p"), "two texts in one card")
        XCTAssertEqual(strength(text("Weeknight noodles"), text("Quick weeknight noodles"), project: "/p"), .dom, "one text, edited")
    }

    func testTheSameRoleAndLabelOrText() {
        XCTAssertEqual(strength(capture(element(label: "Save")), capture(element(label: "Save"))), .label)
        XCTAssertNil(strength(capture(element(label: "Save")), capture(element(role: "link", rawRole: "AXLink", label: "Save"))), "another role")
        let text = element(role: "staticText", rawRole: "AXStaticText", label: nil, value: .string("Weeknight noodles"))
        XCTAssertEqual(strength(capture(text), capture(text)), .label, "a text by its words")
        XCTAssertNil(strength(capture(element(label: nil)), capture(element(label: nil))), "nothing to match by")
    }

    // MARK: Exclusions

    func testDifferentHandlesNeverMatchByAnythingWeaker() {
        XCTAssertNil(strength(capture(element(label: "Save", identifier: "save")), capture(element(label: "Save", identifier: "saveDraft"))))
        let page = "http://localhost:5173/"
        XCTAssertNil(strength(capture(element(label: "Save", dom: DOMInfo(id: "a", classes: [])), app: "com.google.Chrome", url: page),
                              capture(element(label: "Save", dom: DOMInfo(id: "b", classes: [])), app: "com.google.Chrome", url: page), project: "/p"))
        XCTAssertNil(strength(capture(element(label: "Save", component: component("/p/src/A.tsx", 4)), app: "com.google.Chrome", url: page),
                              capture(element(label: "Save", component: component("/p/src/B.tsx", 4)), app: "com.google.Chrome", url: page), project: "/p"))
        XCTAssertEqual(strength(capture(element(label: "Save", component: component("/p/src/A.tsx", 4)), app: "com.google.Chrome", url: page),
                                capture(element(label: "Save", component: component("/p/src/A.tsx", 9)), app: "com.google.Chrome", url: page), project: "/p"),
                       .label, "an edit above moves the line")
    }

    func testCapturesThatAreNeverJoined() {
        XCTAssertNil(handles(capture(nil)), "no element")
        XCTAssertNil(handles(capture(element(), regions: true)), "a drawn frame")
        XCTAssertNil(handles(capture(element(role: ElementResolver.clusterRole, rawRole: ""))), "a cluster")
        XCTAssertNil(handles(capture(element(role: "staticText", rawRole: ElementResolver.textRawRole))), "read text")
        XCTAssertNil(handles(capture(element(), targets: 2)), "a Shift set")
        XCTAssertNotNil(handles(capture(element(), targets: 1)))
    }

    // MARK: Pages and paths

    func testAPageIsItsPath() {
        XCTAssertEqual(ElementIdentity.page(of: "http://localhost:5173/settings?tab=2#top"), "/settings")
        XCTAssertEqual(ElementIdentity.page(of: "http://localhost:3000/settings/"), "/settings")
        XCTAssertEqual(ElementIdentity.page(of: "http://localhost:3000/"), "/")
        XCTAssertEqual(ElementIdentity.page(of: "http://localhost:3000"), "/")
        XCTAssertEqual(ElementIdentity.page(of: "http://localhost:5173/#/inbox"), "/#/inbox")
        XCTAssertEqual(ElementIdentity.page(of: "http://localhost:5173/#!/inbox?x=1"), "/#!/inbox")
        XCTAssertNil(ElementIdentity.page(of: "not a url"))
    }

    func testAPathInAWorktreeIsThePathInItsRepository() {
        XCTAssertEqual(paths.repositoryPath("/Users/m/Locant/.claude/worktrees/hover-lag/Locant/App.swift"), "/Users/m/Locant/Locant/App.swift")
        XCTAssertEqual(paths.repositoryPath("/Users/m/Locant/.claude/worktrees/hover-lag"), "/Users/m/Locant")
        XCTAssertEqual(paths.repositoryPath("/Users/m/site/.worktrees/feat/src/Card.tsx"), "/Users/m/site/src/Card.tsx")
        let disk = Paths { dir in
            switch dir {
            case "/tmp/wt": "gitdir: /Users/m/Oryne/.git/worktrees/wt\n"
            case "/Users/m/Oryne": ""
            default: nil
            }
        }
        XCTAssertEqual(disk.repositoryPath("/tmp/wt/Oryne/Bar.swift"), "/Users/m/Oryne/Oryne/Bar.swift", "a folder whose .git is a file")
        XCTAssertEqual(disk.repository(of: "/tmp/wt/Oryne/Bar.swift"), "/Users/m/Oryne")
        XCTAssertEqual(disk.repository(of: "/Users/m/Oryne/Oryne/Bar.swift"), "/Users/m/Oryne")
        XCTAssertNil(disk.repository(of: "/Users/m/Elsewhere/a.swift"))
    }

    func testASourceLineInAWorktreeMatchesTheSameLineInTheRepository() {
        let a = capture(element(label: "Save", hint: hint(.only, [SourcePlace(file: "Oryne/Bar.swift", lines: [18])])), projectRoot: "/Users/m/Oryne/.claude/worktrees/x")
        let b = capture(element(label: "Save", hint: hint(.only, [SourcePlace(file: "Oryne/Bar.swift", lines: [18])])), projectRoot: "/Users/m/Oryne")
        XCTAssertEqual(strength(a, b), .sourceLine)
    }

    // MARK: Grouping

    func testEachCaptureJoinsTheElementWithTheStrongestMatch() {
        let first = handles(capture(element(label: "Save")))       // element 0 by label
        let second = handles(capture(element(label: "Done", identifier: "save")))  // element 1
        let third = handles(capture(element(label: "Save", identifier: "save")))   // label with 0, identifier with 1
        XCTAssertEqual(ElementIdentity.group([first, second, third]), [[0], [1, 2]])
    }

    func testOneLabelWithDifferentIdentifiersStaysTwo() {
        let a = handles(capture(element(label: "Save", identifier: "save")))
        let b = handles(capture(element(label: "Save", identifier: "saveDraft")))
        let c = handles(capture(element(label: "Save")))
        XCTAssertEqual(ElementIdentity.group([a, b]), [[0], [1]])
        XCTAssertEqual(ElementIdentity.group([a, b, c]).count, 2, "a third without an identifier joins one of them, not both")
    }

    func testACaptureNeverJoinedIsItsOwnElement() {
        XCTAssertEqual(ElementIdentity.group([handles(capture(element(label: "Save"))), nil, handles(capture(element(label: "Save")))]), [[0, 2], [1]])
    }
}
