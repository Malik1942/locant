import CoreGraphics
import Foundation

/// specs/annotate.md: the rules of one round, with no windows and no clock of its own. The session feeds it what
/// happened and does what it says: which keys are Locant's (R211), what closing a note keeps (R211, R213, R214,
/// R223), the numbers (R214), the bar (R216), Clear and Undo (R216), and the round's id and order (R219).
struct AnnotateRound: Equatable, Sendable {
    /// Marking takes clicks; away lets every click and key through, and the marks stay (R210).
    enum State: Equatable, Sendable { case marking, away }

    struct Mark: Equatable, Sendable {
        let id: UUID
        var note: String
        /// R219: grows by one with each saved mark and never goes back.
        let order: Int
        var captureID: String?
    }

    /// The mark whose note field is open. A new one is not among `marks` until its note is saved.
    struct Open: Equatable, Sendable {
        let id: UUID
        let isNew: Bool
    }

    /// R216: what the bar holds.
    enum Bar: Equatable, Sendable {
        case empty
        case marking(Int)
        case away(Int)
        case cleared(Int)
    }

    enum Key: Sendable { case returnKey, commandReturn, escape, hotkey }

    /// How a note field closed.
    enum Close: Equatable, Sendable { case returnKey, commandReturn, escape, hotkey, clickElsewhere, open, doubleClick }

    struct NoteState: Equatable, Sendable {
        var isNew: Bool
        var hasText: Bool
    }

    struct KeyContext: Equatable, Sendable {
        var state: State
        var note: NoteState?
        /// Marks on screen, or cleared ones that Undo can still bring back.
        var hasMarks: Bool
    }

    enum Effect: Equatable, Sendable {
        case passToApp
        /// The note field's own key: Return saves, Esc closes (R214).
        case passToField
        case finish
        case saveAndFinish
        case leave
        case end
        case comeBack
        case closeNoteAndLeave(Close)
    }

    /// R223: a mouse-down, for telling a double-click.
    struct Click: Equatable, Sendable {
        var time: TimeInterval
        var point: CGPoint

        /// Within the system's double-click time and 5 pt.
        func isFirstOfDouble(with next: Click, interval: TimeInterval) -> Bool {
            next.time - time < interval && hypot(next.point.x - point.x, next.point.y - point.y) < 5
        }
    }

    /// R213: what the session's event tap hears. Moves come by the tap and not by a global monitor: macOS gives some
    /// moves to Locant's own click-through panels, a global monitor is told only of events sent to other apps, and so
    /// three moves in ten never reached the hover (measured Dec 19).
    static let tapped: [CGEventType] = [.leftMouseDown, .leftMouseDragged, .leftMouseUp, .keyDown, .mouseMoved]

    /// Whether the tap keeps a drag or a mouse-up from the app: when it took their mouse-down. Never a move.
    static func keeps(_ type: CGEventType, taking: Bool) -> Bool {
        type != .mouseMoved && taking
    }

    /// R216: the cleared marks wait this long for Undo, then go to the Trash.
    static let undoTime: TimeInterval = 6

    var state = State.marking
    private(set) var marks: [Mark] = []
    private(set) var open: Open?
    /// R219: the first mark's capture id, kept when that mark is removed.
    private(set) var id: String?
    /// Away after Clear, once Undo's time is over.
    private(set) var isOver = false
    private var pending: Mark?
    private var cleared: [Mark] = []
    private var clearedAt: TimeInterval?
    private var nextOrder = 1
    private var idOrder = Int.max

    var hasMarks: Bool { !marks.isEmpty || !cleared.isEmpty }

    var bar: Bar {
        if !marks.isEmpty { return state == .marking ? .marking(marks.count) : .away(marks.count) }
        if !cleared.isEmpty { return .cleared(cleared.count) }
        return .empty
    }

    // MARK: R211

    static func effect(of key: Key, in context: KeyContext) -> Effect {
        if context.state == .away { return key == .hotkey ? .comeBack : .passToApp }
        if context.note != nil {
            switch key {
            case .returnKey, .escape: return .passToField
            case .commandReturn: return .saveAndFinish
            case .hotkey: return .closeNoteAndLeave(.hotkey)
            }
        }
        switch key {
        case .returnKey: return .passToApp
        case .commandReturn: return .finish
        case .escape, .hotkey: return context.hasMarks ? .leave : .end
        }
    }

    // MARK: R213

    /// The mark a click opens: one whose element has the clicked element's frame. One element, one note.
    static func clickTarget<ID: Hashable>(element: CGRect, marks: [(ID, CGRect)]) -> ID? {
        marks.first { _, frame in
            abs(frame.minX - element.minX) < 2 && abs(frame.minY - element.minY) < 2
                && abs(frame.width - element.width) < 3 && abs(frame.height - element.height) < 3
        }?.0
    }

    // MARK: Notes

    /// A new mark with its note field open.
    @discardableResult
    mutating func startMark() -> UUID {
        let mark = Mark(id: UUID(), note: "", order: 0)
        pending = mark
        open = Open(id: mark.id, isNew: true)
        return mark.id
    }

    mutating func openMark(_ id: UUID) {
        guard marks.contains(where: { $0.id == id }) else { return }
        pending = nil
        open = Open(id: id, isNew: false)
    }

    /// Closes the open note and returns the marks whose files now go to the Trash: saving a new mark ends the
    /// chance to undo a Clear.
    @discardableResult
    mutating func closeNote(_ text: String, how: Close) -> [Mark] {
        guard let open else { return [] }
        self.open = nil
        let empty = text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        if open.isNew {
            defer { pending = nil }
            let keep = switch how {
            case .returnKey, .commandReturn: true
            case .escape, .doubleClick: false
            case .hotkey, .clickElsewhere, .open: !empty
            }
            guard keep, var mark = pending else { return [] }
            mark = Mark(id: mark.id, note: text, order: nextOrder, captureID: nil)
            nextOrder += 1
            marks.append(mark)
            let trash = cleared
            cleared = []
            clearedAt = nil
            return trash
        }
        let save = switch how {
        case .returnKey, .commandReturn, .clickElsewhere, .open: true
        case .escape, .doubleClick: false
        case .hotkey: !empty
        }
        if save, let index = marks.firstIndex(where: { $0.id == open.id }) { marks[index].note = text }
        return []
    }

    /// R219: called once the capture id is made, when the note is saved.
    mutating func setCaptureID(_ captureID: String, for id: UUID) {
        guard let index = marks.firstIndex(where: { $0.id == id }) else { return }
        marks[index].captureID = captureID
        if marks[index].order < idOrder {
            idOrder = marks[index].order
            self.id = captureID
        }
    }

    /// The number people see: the mark's place among those left. The open new mark comes after them all.
    func number(of id: UUID) -> Int? {
        if let index = marks.firstIndex(where: { $0.id == id }) { return index + 1 }
        return pending?.id == id ? marks.count + 1 : nil
    }

    // MARK: R214, R216

    /// Remove: returns the mark for the Trash. Removing the last one is Clear, which waits for Undo.
    @discardableResult
    mutating func remove(_ id: UUID, at now: TimeInterval) -> [Mark] {
        guard let index = marks.firstIndex(where: { $0.id == id }) else { return [] }
        if open?.id == id { open = nil }
        if marks.count == 1 {
            clear(at: now)
            return []
        }
        return [marks.remove(at: index)]
    }

    /// Every mark leaves the screen and the list; an open note closes unsaved.
    mutating func clear(at now: TimeInterval) {
        open = nil
        pending = nil
        guard !marks.isEmpty else { return }
        cleared = marks + cleared
        marks = []
        clearedAt = now
    }

    mutating func undo() {
        guard !cleared.isEmpty else { return }
        marks = cleared + marks
        cleared = []
        clearedAt = nil
    }

    /// Once Undo's time is over: the cleared marks, for the Trash. Away, the round is then over.
    mutating func expireClear(at now: TimeInterval) -> [Mark] {
        guard let clearedAt, now - clearedAt >= Self.undoTime else { return [] }
        let trash = cleared
        cleared = []
        self.clearedAt = nil
        if state == .away, marks.isEmpty { isOver = true }
        return trash
    }
}
