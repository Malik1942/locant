import XCTest
@testable import Locant

/// specs/library.md R204: the element is found again only when exactly one element has the capture's handle, on the
/// capture's page. Nothing nearby stands in.
final class ElementRefinderTests: XCTestCase {
    private func snap(_ role: String, label: String? = nil, id: String? = nil, dom: String? = nil, text: String? = nil,
                      url: String? = nil, x: Double, y: Double, w: Double = 60, h: Double = 40) -> ElementSnapshot {
        var attributes = AttributeSet(role: role, description: label, value: text.map(ElementValue.string), identifier: id,
                                      frame: Frame(x: x, y: y, w: w, h: h), childCount: 0)
        if let dom { attributes.domId = dom; attributes.domClasses = [] }
        var snapshot = ElementSnapshot(element: attributes, ancestors: [])
        snapshot.url = url
        return snapshot
    }
    private func target(_ role: String, label: String? = nil, id: String? = nil, dom: String? = nil, text: String? = nil,
                        row: RowPosition? = nil, x: Double = 0, y: Double = 0) -> ResolvedElement {
        var element = ResolvedElement(role: role, rawRole: "AX" + role.prefix(1).uppercased() + role.dropFirst(), label: label, identifier: id,
                                      identifierSource: id == nil ? .unknown : .declared, value: text.map(ElementValue.string),
                                      frame: Frame(x: x, y: y, w: 60, h: 40), path: [])
        if let dom { element.dom = DOMInfo(id: dom, classes: []) }
        element.row = row
        return element
    }

    // MARK: Handles, strongest first

    func testIdentifierWinsOverSameLabelSibling() {
        let live = [snap("AXButton", label: "Save", x: 0, y: 0), snap("AXButton", label: "Save", id: "saveButton", x: 500, y: 500)]
        let found = ElementRefinder.match(target("button", label: "Save", id: "saveButton"), page: nil, among: live)
        XCTAssertEqual(found?.element.frame.x, 500)
        XCTAssertEqual(found?.match, .identifier)
    }

    func testAnIdentifierThatIsGoneFindsNothingEvenWhenTheLabelIsThere() {
        let live = [snap("AXButton", label: "Save", x: 0, y: 0)]
        XCTAssertNil(ElementRefinder.match(target("button", label: "Save", id: "saveButton"), page: nil, among: live))
    }

    func testAnIdentifierOnTwoElementsIsNarrowedByRole() {
        let live = [snap("AXGroup", id: "card", x: 0, y: 0), snap("AXButton", id: "card", x: 100, y: 0)]
        XCTAssertEqual(ElementRefinder.match(target("button", id: "card"), page: nil, among: live)?.element.frame.x, 100)
        let twice = [snap("AXButton", id: "card", x: 0, y: 0), snap("AXButton", id: "card", x: 100, y: 0)]
        XCTAssertNil(ElementRefinder.match(target("button", id: "card"), page: nil, among: twice), "two of one role: neither stands in")
    }

    func testTheDOMIdComesBeforeTheLabel() {
        let page = "http://localhost:5173/recipes"
        let live = [snap("AXButton", label: "Save", url: page, x: 0, y: 0), snap("AXButton", label: "Keep", dom: "save", url: page, x: 300, y: 0)]
        let found = ElementRefinder.match(target("button", label: "Save", dom: "save"), page: page, among: live)
        XCTAssertEqual(found?.element.frame.x, 300, "the id holds when the words change")
        XCTAssertEqual(found?.match, .dom)
        XCTAssertNil(ElementRefinder.match(target("button", label: "Save", dom: "save"), page: page, among: [live[0]]))
    }

    func testRoleAndLabelWhenThereIsNoHandle() {
        let live = [snap("AXStaticText", label: "Save", x: 10, y: 10), snap("AXButton", label: "Save", x: 300, y: 300), snap("AXButton", label: "Cancel", x: 0, y: 0)]
        let found = ElementRefinder.match(target("button", label: "Save"), page: nil, among: live)
        XCTAssertEqual(found?.element.frame.x, 300)
        XCTAssertEqual(found?.match, .label)
    }

    func testATextWithNoLabelIsFoundByItsWords() {
        let live = [snap("AXStaticText", text: "Weeknight noodles", x: 40, y: 80), snap("AXStaticText", text: "Soups", x: 40, y: 120)]
        let found = ElementRefinder.match(target("staticText", text: "Weeknight noodles"), page: nil, among: live)
        XCTAssertEqual(found?.element.frame.y, 80)
        XCTAssertEqual(found?.match, .label)
    }

    // MARK: Nothing stands in

    func testNothingNearbyStandsIn() {
        let live = [snap("AXButton", label: "Other", x: 10, y: 10)]
        XCTAssertNil(ElementRefinder.match(target("button", label: "Gone"), page: nil, among: live))
        XCTAssertNil(ElementRefinder.match(target("button"), page: nil, among: live), "an element with no handle at all is never found")
        XCTAssertNil(ElementRefinder.match(target(ElementResolver.clusterRole), page: nil, among: live), "clusters are computed, never refound")
    }

    func testTwoWithTheLabelFindNothingWithoutARowPlace() {
        let live = [snap("AXButton", label: "Add", x: 0, y: 0), snap("AXButton", label: "Add", x: 0, y: 100)]
        XCTAssertNil(ElementRefinder.match(target("button", label: "Add"), page: nil, among: live))
    }

    func testTheRowPlacePicksOneOfSeveral() {
        let live = [snap("AXButton", label: "Add", x: 0, y: 200), snap("AXButton", label: "Add", x: 0, y: 0), snap("AXButton", label: "Add", x: 0, y: 100)]
        let second = target("button", label: "Add", row: RowPosition(index: 2, count: 3, axis: .column))
        XCTAssertEqual(ElementRefinder.match(second, page: nil, among: live)?.element.frame.y, 100, "top to bottom in a column")
        let across = [snap("AXButton", label: "Add", x: 200, y: 0), snap("AXButton", label: "Add", x: 0, y: 0)]
        let first = target("button", label: "Add", row: RowPosition(index: 1, count: 2, axis: .row))
        XCTAssertEqual(ElementRefinder.match(first, page: nil, among: across)?.element.frame.x, 0, "left to right in a row")
        XCTAssertNil(ElementRefinder.match(second, page: nil, among: across), "the row has another length now: no place to trust")
    }

    // The schema says a row has 2 or more, but a sidecar written by hand may not: its element, gone, finds nothing.
    func testARowOfNoneFindsNothing() {
        let gone = target("button", label: "Add", row: RowPosition(index: 1, count: 0, axis: .column))
        XCTAssertNil(ElementRefinder.match(gone, page: nil, among: [snap("AXButton", label: "Delete", x: 0, y: 0)]))
        let backwards = target("button", label: "Add", row: RowPosition(index: 3, count: 2, axis: .column))
        XCTAssertNil(ElementRefinder.match(backwards, page: nil, among: [snap("AXButton", label: "Add", x: 0, y: 0), snap("AXButton", label: "Add", x: 0, y: 100)]))
    }

    // MARK: The page (R201, R204)

    func testAnotherPageFindsNothing() {
        let live = [snap("AXButton", label: "Save", url: "http://localhost:5173/settings", x: 0, y: 0)]
        XCTAssertNil(ElementRefinder.match(target("button", label: "Save"), page: "http://localhost:5173/recipes", among: live))
        XCTAssertNil(ElementRefinder.match(target("button", label: "Save"), page: "http://localhost:5173/settings",
                                           among: [snap("AXButton", label: "Save", x: 0, y: 0)]), "an element that is not on a page is not on this one")
        XCTAssertNotNil(ElementRefinder.match(target("button", label: "Save"), page: "http://localhost:5173/settings?tab=2#top", among: live))
    }

    func testAPageIsItsHostPortAndPath() {
        XCTAssertTrue(ElementRefinder.samePage("http://localhost:5173/recipes?sort=new", "http://localhost:5173/recipes#list"))
        XCTAssertTrue(ElementRefinder.samePage("http://localhost:5173/recipes/", "http://localhost:5173/recipes"))
        XCTAssertFalse(ElementRefinder.samePage("http://localhost:5173/recipes", "http://localhost:3000/recipes"), "another server")
        XCTAssertFalse(ElementRefinder.samePage("http://localhost:5173/recipes", "http://127.0.0.1:5173/recipes"))
        XCTAssertFalse(ElementRefinder.samePage("http://localhost:5173/#/recipes", "http://localhost:5173/#/settings"), "a route in the fragment counts")
        XCTAssertFalse(ElementRefinder.samePage("http://localhost:5173/#!/a", "http://localhost:5173/#!/b"))
        XCTAssertTrue(ElementRefinder.samePage("http://localhost:5173/#/items?id=1", "http://localhost:5173/#/items?id=2"),
                      "a route's query is ignored, as the Library ignores it (R201)")
        XCTAssertTrue(ElementRefinder.samePage(nil, nil))
        XCTAssertFalse(ElementRefinder.samePage("http://localhost:5173/", nil))
    }

    // MARK: On screen and on top (R204)

    func testTheFrameMustBeInsideItsWindowOnTheDisplay() {
        let window = CGRect(x: 100, y: 100, width: 800, height: 600)
        let display = CGRect(x: 0, y: 0, width: 1512, height: 982)
        XCTAssertTrue(ElementRefinder.isVisible(CGRect(x: 120, y: 140, width: 60, height: 40), in: window, display: display))
        XCTAssertTrue(ElementRefinder.isVisible(CGRect(x: 99.5, y: 140, width: 60, height: 40), in: window, display: display), "half a point of rounding")
        XCTAssertFalse(ElementRefinder.isVisible(CGRect(x: 120, y: 680, width: 60, height: 40), in: window, display: display), "scrolled under the window's edge")
        XCTAssertFalse(ElementRefinder.isVisible(CGRect(x: 1480, y: 140, width: 60, height: 40),
                                                 in: CGRect(x: 1000, y: 100, width: 800, height: 600), display: display), "off the display")
    }

    func testTheHitAtItsCenterMustLandOnItOrInside() {
        let found = target("button", label: "Save", x: 100, y: 200)
        let button = AttributeSet(role: "AXButton", description: "Save", frame: Frame(x: 100, y: 200, w: 60, h: 40))
        let icon = AttributeSet(role: "AXImage", frame: Frame(x: 110, y: 210, w: 16, h: 16))
        let sheet = AttributeSet(role: "AXSheet", frame: Frame(x: 0, y: 0, w: 800, h: 600))
        XCTAssertTrue(ElementRefinder.lands(on: found, chain: [button]))
        XCTAssertTrue(ElementRefinder.lands(on: found, chain: [icon, button]), "an icon inside the button")
        XCTAssertFalse(ElementRefinder.lands(on: found, chain: [sheet]), "a sheet over it")
        XCTAssertFalse(ElementRefinder.lands(on: found, chain: []))
    }

    // Dec 20 2026, on this Mac: a Chrome window covered entirely showed nothing of a change its page made while covered.
    // A window that ordinary windows in front of it cover entirely is not pictured (R205).
    func testAWindowCoveredEntirelyIsNotPictured() {
        let window = CGRect(x: 100, y: 100, width: 400, height: 300)
        XCTAssertTrue(ElementRefinder.isCovered(window, by: [CGRect(x: 50, y: 50, width: 500, height: 400)]))
        XCTAssertTrue(ElementRefinder.isCovered(window, by: [CGRect(x: 100, y: 100, width: 200, height: 300), CGRect(x: 290, y: 90, width: 300, height: 400)]),
                      "two windows together")
        XCTAssertFalse(ElementRefinder.isCovered(window, by: [CGRect(x: 100, y: 100, width: 360, height: 300)]), "a strip still shows")
        XCTAssertFalse(ElementRefinder.isCovered(window, by: [CGRect(x: 100, y: 100, width: 200, height: 300), CGRect(x: 300, y: 100, width: 200, height: 250)]),
                       "a corner still shows")
        XCTAssertTrue(ElementRefinder.isCovered(window, by: [CGRect(x: 100.4, y: 100, width: 400, height: 300)]), "under a point of it is rounding")
        XCTAssertFalse(ElementRefinder.isCovered(window, by: []))
    }
}
