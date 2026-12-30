import CoreGraphics
import Foundation

/// What a click has locked by the time its note is saved. Point's session and an Annotate mark both make their capture
/// from one of these (specs/annotate.md, section 5), so a new mark can start while the last one is still being written.
struct LockedCapture: Sendable {
    var context: CaptureContext
    var crop: Task<CroppedImage, any Error>
    var element: ResolvedElement?
    /// specs/web-source.md R146: the page's own answer about the element, asked at the click.
    var component: Task<WebSourceLocator.Outcome, Never>? = nil
    var elements: [RegionElement]? = nil
    var nearby: [RegionElement]? = nil
    /// specs/source-hints.md R158: the labels around the element, nearest first.
    var neighborLabels: [String] = []
    /// specs/source-hints.md R163: the project's source, read while the note is typed.
    var corpus: Task<SourceHints.Corpus?, Never>? = nil
    /// v0.8 R58: a set, and the crops of the elements after the first.
    var targets: [CaptureTarget]? = nil
    var extraCrops: [Task<CroppedImage, any Error>] = []
}

/// Locked capture → files on disk. Everything Return did in Point after the note, except the clipboard and the toast.
enum CaptureMaker {
    struct Made: Sendable {
        var capture: Capture
        var png: Data
        /// The web page's answer and its browser, for Diagnostics and the setup hint.
        var web: (outcome: WebSourceLocator.Outcome?, browser: WebBrowser)?
    }

    /// specs/web-source.md R146, R151: ask a local page for the component and source lines while the note is typed.
    /// R174: not for an element the page has dropped; the page would answer for what is there now.
    static func askPage(about element: ResolvedElement?, snapshot: ElementSnapshot?, bundleId: String?, point: CGPoint,
                        pid: pid_t?) -> Task<WebSourceLocator.Outcome, Never>? {
        guard let element, element.dom != nil, snapshot?.fromRecording != true, let url = snapshot?.url,
              let bundleId, WebSourceLocator.asks(bundleId: bundleId, url: url) else { return nil }
        return Task.detached {
            await WebSourceLocator.locate(element: element, bundleId: bundleId, url: url, point: point, pid: pid)
        }
    }

    /// specs/source-hints.md R163: once an element is locked, a fix capture's project folder is read in the background,
    /// so saving only has to search what is already in memory. A localhost page has no project folder of its own; its
    /// dev server's folder stands in (R166).
    static func readSource(signals: ModeSignals, url: String?) -> Task<SourceHints.Corpus?, Never> {
        Task.detached {
            let decision = ModeInference.infer(signals)
            guard decision.mode == .fix,
                  let root = decision.projectRoot ?? url.flatMap(WebSourceLocator.devServerRoot(for:)) else { return nil }
            return SourceHints.Corpus.load(root: URL(filePath: root))
        }
    }

    /// `id` and `createdAt` come from the caller: Point stamps the save, a mark stamps its click (R219).
    static func make(_ locked: LockedCapture, note: String, id: String, createdAt: Date, round: RoundInfo? = nil,
                     signals: ModeSignals, store: FileStore) async throws -> Made {
        let image = try await locked.crop.value
        var element = locked.element
        var web: (outcome: WebSourceLocator.Outcome?, browser: WebBrowser)?
        if let task = locked.component, element != nil, let browser = WebSourceLocator.browser(bundleId: locked.context.source.app.bundleId) {
            let outcome = await WebSourceLocator.answer(of: task, within: WebSourceLocator.commitWait)
            if case .found(let info) = outcome { element?.component = info }
            web = (outcome, browser)
        }
        // v0.3 R17: fix or reference, and the project root, from signals; touches the disk.
        // v0.4 R33: remember HEAD so Verify can diff against it later.
        // specs/library.md R202: a local page has no project folder of its own; its dev server's folder is its project.
        let url = locked.context.source.url
        let (decision, head, devServer) = await Task.detached { () -> (ModeDecision, String?, String?) in
            let decision = ModeInference.infer(signals)
            let devServer = decision.mode == .fix ? url.flatMap(WebSourceLocator.devServerRoot(for:)) : nil
            return (decision, decision.projectRoot.flatMap(GitFacts.head(at:)), devServer)
        }.value
        var source = locked.context.source
        source.projectRoot = decision.projectRoot
        source.gitCommit = head
        source.devServerRoot = devServer
        var capture = Capture(
            id: id,
            createdAt: FileStore.isoTimestamp(date: createdAt),
            mode: decision.mode,
            image: ImageInfo(path: "", widthPt: image.widthPt, heightPt: image.heightPt, scale: image.scale, crop: Frame(image.crop)),
            source: source,
            element: element,
            note: note,
            elements: locked.elements,
            nearby: locked.nearby,
            round: round
        )
        // v0.8 R58: elements that did not fit the one image get their own, written first so the sidecar can name them.
        var targets = locked.targets
        if targets != nil {
            for (offset, task) in locked.extraCrops.enumerated() {
                let extra = try await task.value
                let url = try store.writeExtraImage(png: extra.png, capture: capture, index: offset + 2)
                targets?[offset + 1].imagePath = url.path(percentEncoded: false)
            }
        }
        capture.targets = targets
        // v0.2 R14: text in the image when nothing has an identifier.
        let hasIdentifier = element?.identifier != nil || (locked.elements?.contains { $0.identifier != nil } ?? false)
            || (targets?.contains { $0.element.identifier != nil || $0.element.dom?.id != nil } ?? false)
        if !hasIdentifier, let lines = try? await TextRecognizer.lines(inPNG: image.png), !lines.isEmpty {
            capture.ocr = lines.joined(separator: "\n")
        }
        // specs/source-hints.md R157, R163: in a fix capture, look the element's strings up in the project, which has
        // been read since the click.
        if decision.mode == .fix, let corpusTask = locked.corpus,
           let read = await WebSourceLocator.answer(of: corpusTask, within: SourceHints.commitWait), let corpus = read {
            let subject = capture
            let neighbors = locked.neighborLabels
            capture = await Task.detached {
                SourceHints.annotate(subject, corpus: corpus, neighbors: neighbors)
            }.value
        }
        let written = try store.write(png: image.png, capture: capture)
        return Made(capture: written, png: image.png, web: web)
    }
}
