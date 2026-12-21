import AppKit
import ScreenCaptureKit
import os

/// The cropped PNG plus what the sidecar needs to describe it.
struct CroppedImage: Sendable {
    var png: Data
    var widthPt: Double
    var heightPt: Double
    var scale: Double
    /// The rectangle actually captured, in global screen points.
    var crop: CGRect
}

extension CroppedImage {
    /// specs/capture-shapes.md R134: the pixels as a `PixelGrid` over `crop`, to read what is drawn inside a frame.
    func grid() -> PixelGrid? {
        NSBitmapImageRep(data: png)?.cgImage.flatMap { PixelGrid(image: $0, frame: crop, scale: CGFloat(scale), generation: 0) }
    }

    /// The part of the image inside `rect` (global points, out to whole points), as a crop of its own with the same
    /// pixels a crop of that rectangle takes; nil when none of it is inside. An iteration's after-image is cut
    /// around the outline found in the crop just taken (R134), with no second capture.
    func cut(to rect: CGRect) -> CroppedImage? {
        let visible = rect.intersection(crop).integral
        guard !visible.isEmpty, let image = NSBitmapImageRep(data: png)?.cgImage else { return nil }
        let pixels = Geometry.pixelRect(visible, inDisplay: crop, scale: CGFloat(scale))
            .intersection(CGRect(x: 0, y: 0, width: image.width, height: image.height))
        guard !pixels.isEmpty, let cropped = image.cropping(to: pixels) else { return nil }
        let rep = NSBitmapImageRep(cgImage: cropped)
        rep.size = NSSize(width: visible.width, height: visible.height) // marks the PNG as @scale
        guard let png = rep.representation(using: .png, properties: [:]) else { return nil }
        return CroppedImage(png: png, widthPt: visible.width, heightPt: visible.height, scale: scale, crop: visible)
    }
}

enum ScreenCaptureFailure: Error {
    case noDisplay
    /// specs/capture-recovery.md R109: ScreenCaptureKit lists no displays while the Mac has some.
    case serviceStuck
    case cropOutsideImage
    case pngEncodingFailed
    /// specs/library.md R205: the window is gone, minimized, or on another Space.
    case windowNotOnScreen
    /// One of Locant's own windows, which a capture never shows.
    case ownWindow
}

/// R4: crop at click time through ScreenCaptureKit. Every call goes through a filter that excludes
/// Locant's own windows, so Locant never appears in its own captures.
enum ScreenCapture {
    static func hasPermission() -> Bool { CGPreflightScreenCaptureAccess() }

    /// Shows the system prompt once. Returns the current state; a fresh grant needs a relaunch to apply.
    @discardableResult
    static func requestPermission() -> Bool { CGRequestScreenCaptureAccess() }

    /// R109: replayd, the process behind ScreenCaptureKit, can go stale (seen after a sleep and a
    /// monitor reconnect) and list windows but no displays, though the Mac has some.
    static func isServiceStuck(captureDisplays: Int, activeDisplays: Int) -> Bool {
        captureDisplays == 0 && activeDisplays > 0
    }

    /// CoreGraphics' count of active displays; needs no permission.
    static func activeDisplayCount() -> Int {
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(0, nil, &count) == .success else { return 0 }
        return Int(count)
    }

    /// Every capture asks here first, so an empty display list always says why.
    private static func shareableContent() async throws -> SCShareableContent {
        #if DEBUG
        if await StuckSimulation.isActive { throw ScreenCaptureFailure.serviceStuck }
        #endif
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard content.displays.isEmpty else { return content }
        throw isServiceStuck(captureDisplays: 0, activeDisplays: activeDisplayCount())
            ? ScreenCaptureFailure.serviceStuck
            : ScreenCaptureFailure.noDisplay
    }

    /// R112: how many displays ScreenCaptureKit lists now; 0 when it lists none or fails.
    static func capturableDisplayCount() async -> Int {
        (try? await shareableContent().displays.count) ?? 0
    }

    /// The whole display containing `point`, own windows excluded, with its frame and scale.
    static func displayImage(containing point: CGPoint) async throws -> (image: CGImage, frame: CGRect, scale: CGFloat) {
        let content = try await shareableContent()
        guard let display = content.displays.first(where: { $0.frame.contains(point) }) ?? content.displays.first else {
            throw ScreenCaptureFailure.noDisplay
        }
        let (image, scale) = try await fullImage(of: display, in: content)
        return (image, display.frame, scale)
    }

    /// specs/capture-shapes.md R126: `rect` (global points) from the display holding its center, own
    /// windows excluded, at the display's scale unless that would exceed `maxSamples` samples. `frame`
    /// is the part of `rect` on that display.
    static func regionImage(_ rect: CGRect, maxSamples: Int) async throws -> (image: CGImage, frame: CGRect, scale: CGFloat) {
        let content = try await shareableContent()
        let center = CGPoint(x: rect.midX, y: rect.midY)
        guard let display = content.displays.first(where: { $0.frame.contains(center) }) ?? content.displays.first else {
            throw ScreenCaptureFailure.noDisplay
        }
        let visible = rect.intersection(display.frame).integral
        guard !visible.isEmpty else { throw ScreenCaptureFailure.cropOutsideImage }
        let ownPID = ProcessInfo.processInfo.processIdentifier
        let ownWindows = content.windows.filter { $0.owningApplication?.processID == ownPID }
        let filter = SCContentFilter(display: display, excludingWindows: ownWindows)
        let scale = Geometry.sampleScale(native: CGFloat(filter.pointPixelScale), size: visible.size, maxSamples: maxSamples)
        let configuration = SCStreamConfiguration()
        configuration.sourceRect = Geometry.displayLocalRect(visible, inDisplay: display.frame)
        configuration.width = Int((visible.width * scale).rounded())
        configuration.height = Int((visible.height * scale).rounded())
        configuration.showsCursor = false
        configuration.captureResolution = .best
        let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: configuration)
        return (image, visible, scale)
    }

    /// specs/library.md R205: the window with `windowID` alone, as its app draws it, so no window on top of it can get in.
    /// Its frame (global points) and scale come with it; `crop(_:from:display:scale:)` cuts from it as from a display.
    /// A window that is minimized or on another Space is not listed, and fails. A window of Locant's own fails too: this
    /// filter holds one window and so cannot exclude ours, and a Debug build shares the installed app's bundle ID.
    static func windowImage(_ windowID: CGWindowID) async throws -> (image: CGImage, frame: CGRect, scale: CGFloat) {
        let content = try await shareableContent()
        guard let window = content.windows.first(where: { $0.windowID == windowID }), window.isOnScreen else {
            throw ScreenCaptureFailure.windowNotOnScreen
        }
        guard window.owningApplication?.processID != ProcessInfo.processInfo.processIdentifier else {
            throw ScreenCaptureFailure.ownWindow
        }
        let filter = SCContentFilter(desktopIndependentWindow: window)
        let scale = CGFloat(filter.pointPixelScale)
        let configuration = SCStreamConfiguration()
        configuration.width = Int((window.frame.width * scale).rounded())
        configuration.height = Int((window.frame.height * scale).rounded())
        configuration.showsCursor = false
        configuration.scalesToFit = false
        configuration.captureResolution = .best
        configuration.ignoreShadowsSingleWindow = true
        let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: configuration)
        return (image, window.frame, scale)
    }

    /// Captures `rect` (global screen points) from the display that contains its center.
    static func crop(_ rect: CGRect) async throws -> CroppedImage {
        let content = try await shareableContent()
        let center = CGPoint(x: rect.midX, y: rect.midY)
        guard let display = content.displays.first(where: { $0.frame.contains(center) }) ?? content.displays.first else {
            throw ScreenCaptureFailure.noDisplay
        }
        // Capture the whole display, then crop with the tested pixel math. A few extra milliseconds
        // buys a crop that cannot drift from the coordinates the sidecar records.
        let (full, scale) = try await fullImage(of: display, in: content)
        return try crop(rect, from: full, display: display.frame, scale: scale)
    }

    /// specs/frozen-screen.md R120: `rect` (global screen points) cut from `full`, the image of the
    /// display at `display` (global screen points) at `scale`. Pure; live and frozen crops share it.
    static func crop(_ rect: CGRect, from full: CGImage, display: CGRect, scale: CGFloat) throws -> CroppedImage {
        let visible = rect.intersection(display).integral
        let pixels = Geometry.pixelRect(visible, inDisplay: display, scale: scale)
            .intersection(CGRect(x: 0, y: 0, width: full.width, height: full.height))
        guard !pixels.isEmpty, let cropped = full.cropping(to: pixels) else {
            throw ScreenCaptureFailure.cropOutsideImage
        }

        let rep = NSBitmapImageRep(cgImage: cropped)
        rep.size = NSSize(width: visible.width, height: visible.height) // marks the PNG as @scale
        guard let png = rep.representation(using: .png, properties: [:]) else {
            throw ScreenCaptureFailure.pngEncodingFailed
        }
        return CroppedImage(png: png, widthPt: visible.width, heightPt: visible.height, scale: Double(scale), crop: visible)
    }

    /// R119: every display, own windows excluded, at once. The displays and windows are listed once
    /// and each display is then read in a task of its own. Listing them once per display instead
    /// cost 40 to 60 ms on a Mac with two displays, and nothing of the overlay shows until this returns.
    static func freeze() async throws -> FrozenScreen {
        let content = try await shareableContent()
        let requests = content.displays.map { request(for: $0, in: content) }
        let shots = try await withThrowingTaskGroup(of: FrozenScreen.Shot.self) { group in
            for request in requests {
                group.addTask {
                    let image = try await SCScreenshotManager.captureImage(contentFilter: request.filter, configuration: request.configuration)
                    return FrozenScreen.Shot(display: request.frame, scale: request.scale, image: image)
                }
            }
            var shots: [FrozenScreen.Shot] = []
            for try await shot in group { shots.append(shot) }
            return shots
        }
        return FrozenScreen(shots: shots)
    }

    /// R119: the freeze, or nil when it fails or has not answered within `limit`. The overlay waits
    /// on it before it opens, and must not wait on a capture that never returns.
    static func freeze(within limit: Duration) async -> FrozenScreen? {
        let pending = OSAllocatedUnfairLock<CheckedContinuation<FrozenScreen?, Never>?>(initialState: nil)
        return await withCheckedContinuation { continuation in
            pending.withLock { $0 = continuation }
            let finish: @Sendable (FrozenScreen?) -> Void = { frozen in
                pending.withLock { waiting in
                    waiting?.resume(returning: frozen)
                    waiting = nil
                }
            }
            Task { finish(try? await freeze()) }
            Task {
                try? await Task.sleep(for: limit)
                finish(nil)
            }
        }
    }

    /// One display at full resolution, every window of Locant's left out, without the cursor.
    private static func fullImage(of display: SCDisplay, in content: SCShareableContent) async throws -> (image: CGImage, scale: CGFloat) {
        let request = request(for: display, in: content)
        let image = try await SCScreenshotManager.captureImage(contentFilter: request.filter, configuration: request.configuration)
        return (image, request.scale)
    }

    /// What `fullImage` asks ScreenCaptureKit for. ScreenCaptureKit's objects are not Sendable; a
    /// request is made in one place, handed to the one task that runs it, and not touched again.
    private struct DisplayRequest: @unchecked Sendable {
        let filter: SCContentFilter
        let configuration: SCStreamConfiguration
        /// The display's frame, global screen points.
        let frame: CGRect
        let scale: CGFloat
    }

    private static func request(for display: SCDisplay, in content: SCShareableContent) -> DisplayRequest {
        let ownPID = ProcessInfo.processInfo.processIdentifier
        let ownWindows = content.windows.filter { $0.owningApplication?.processID == ownPID }
        let filter = SCContentFilter(display: display, excludingWindows: ownWindows)
        let scale = CGFloat(filter.pointPixelScale)
        let configuration = SCStreamConfiguration()
        configuration.width = Int((CGFloat(display.width) * scale).rounded())
        configuration.height = Int((CGFloat(display.height) * scale).rounded())
        configuration.showsCursor = false
        configuration.scalesToFit = false
        configuration.captureResolution = .best
        return DisplayRequest(filter: filter, configuration: configuration, frame: display.frame, scale: scale)
    }
}

/// specs/frozen-screen.md R119: every display as it was when an action began, Locant's own
/// windows left out. The overlay shows it under the dim, and crops are cut from it (R120).
struct FrozenScreen: Sendable {
    struct Shot: Sendable {
        /// The display's frame, global screen points.
        var display: CGRect
        var scale: CGFloat
        var image: CGImage
    }

    var shots: [Shot]

    /// The shot of the display that holds `point`.
    func shot(containing point: CGPoint) -> Shot? {
        shots.first { $0.display.contains(point) }
    }

    /// R120: `rect` cut from the display that holds its center; nil when no shot does, and the
    /// crop is then taken live.
    func crop(_ rect: CGRect) throws -> CroppedImage? {
        guard let shot = shot(containing: CGPoint(x: rect.midX, y: rect.midY)) else { return nil }
        return try ScreenCapture.crop(rect, from: shot.image, display: shot.display, scale: shot.scale)
    }

    /// specs/capture-shapes.md R126: hover's screen sample of `rect` while the screen is frozen, the pixels the
    /// user sees. The part of `rect` on the display whose shot holds its center, cut from that shot at its
    /// scale, lowered with `Geometry.sampleScale` past `maxSamples` as a live sample is
    /// (`ScreenCapture.regionImage`). Nil when no shot holds the center, and the sample is then taken live. Pure.
    func sample(_ rect: CGRect, maxSamples: Int) -> (image: CGImage, frame: CGRect, scale: CGFloat)? {
        guard let shot = shot(containing: CGPoint(x: rect.midX, y: rect.midY)) else { return nil }
        let visible = rect.intersection(shot.display).integral
        guard !visible.isEmpty else { return nil }
        let pixels = Geometry.pixelRect(visible, inDisplay: shot.display, scale: shot.scale)
            .intersection(CGRect(x: 0, y: 0, width: shot.image.width, height: shot.image.height))
        guard !pixels.isEmpty, let cut = shot.image.cropping(to: pixels) else { return nil }
        let scale = Geometry.sampleScale(native: shot.scale, size: visible.size, maxSamples: maxSamples)
        guard scale < shot.scale else { return (cut, visible, shot.scale) }
        let width = Int((visible.width * scale).rounded()), height = Int((visible.height * scale).rounded())
        guard width > 0, height > 0, let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        context.interpolationQuality = .high
        context.draw(cut, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let lowered = context.makeImage() else { return nil }
        return (lowered, visible, scale)
    }
}

#if DEBUG
/// R114: `-simulateStuckCapture once|always` makes every capture throw
/// `.serviceStuck` without asking ScreenCaptureKit. `once` ends at the first restart (R112);
/// `always` lasts until quit. Debug builds only. Read from the launch arguments alone, so a
/// persisted default can never turn it on.
@MainActor
enum StuckSimulation {
    private static let mode = UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain)["simulateStuckCapture"] as? String
    private static var restarted = false

    static var isActive: Bool {
        switch mode {
        case "always": true
        case "once": !restarted
        default: false
        }
    }

    static func noteRestart() { restarted = true }
}
#endif
