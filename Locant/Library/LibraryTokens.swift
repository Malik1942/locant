import AppKit
import SwiftUI

/// specs/library.md R195–R197: the Library is Locant's own room and carries the brand, so its values are ours. They sit
/// apart from `DesignTokens`, whose rule ("Nothing here is a value of our own") stands for Point.
enum LibraryTokens {
    // MARK: Color (R197: the site's values in docs/brand.md; R196: Locant Blue)

    static let ground = dynamic(light: 0xF5F5F7, dark: 0x000000)
    static let surface = dynamic(light: 0xFFFFFF, dark: 0x1C1C1E)
    static let ink = dynamic(light: 0x1D1D1F, dark: 0xF5F5F7)
    static let secondary = dynamic(light: 0x6E6E73, dark: 0xA1A1A6)
    static let hairline = dynamic(light: 0xD2D2D7, dark: 0x3A3A3C)
    /// The one you point at: the corners and the picked number. The ends of the icon's light and dark gradients, fixed,
    /// never the system accent (Malik, Dec 20). Nothing else in the window is blue.
    static let blue = dynamic(light: 0x0060DF, dark: 0x1F86F0)
    /// A control that holds a choice, and the choice in it (R196.4).
    static let track = dynamic(light: 0xE2E2E6, dark: 0x2B2B2D)
    static let chosen = dynamic(light: 0xFFFFFF, dark: 0x545456)

    // MARK: The corners (R196.1): the icon's two selection corners

    static let cornerArm: CGFloat = 20
    static let cornerStroke: CGFloat = 2.5
    /// How far outside the picture the corners stand.
    static let cornerOutset: CGFloat = 6
    /// How strong they are where a click would put them (R192).
    static let cornerPointed: Double = 0.45
    /// The bend: 4.5 pt outside and 2 pt inside (Malik, Dec 17), so the stroke's middle bends at 3.25 pt.
    static let cornerBend: CGFloat = 3.25

    // MARK: Type (R197)

    /// The page title and the stage numbers, in `display`.
    static let title: CGFloat = 22
    /// The element's name on its page, in `display`.
    static let elementName: CGFloat = 15
    /// The site's display weight and tracking.
    static func display(_ size: CGFloat) -> Font { .system(size: size, weight: .semibold) }
    static func tracking(_ size: CGFloat) -> CGFloat { -0.022 * size }
    /// What you read: notes, and the controls. Medium where it leads: a row's first line, days, version numbers.
    static let body = Font.system(size: 13)
    static let lead = Font.system(size: 13, weight: .medium)
    /// The rest, in the secondary color: names under a note, pages, counts, dates, and times.
    static let small = Font.system(size: 11)
    /// Source lines only.
    static let mono = Font.system(size: 11, design: .monospaced)

    // MARK: Layout

    static let windowSize = NSSize(width: 1200, height: 760)
    static let windowMinimum = NSSize(width: 760, height: 480)
    /// The unified title bar's height: the element page's top bar fills it, beside the traffic lights.
    static let titleBar: CGFloat = 52
    /// Every control of the window's top row is as tall as a `ChoiceTrack`: a choice and the track's edge around it.
    static let control: CGFloat = 34
    static let trackEdge: CGFloat = 3
    static let choice: CGFloat = control - 2 * trackEdge
    static let infoColumn: CGFloat = 288
    /// The labels in it: as wide as the widest, Simulator, so the values start in one place on every page.
    static let infoLabel: CGFloat = 58
    /// The info column hides below this window width.
    static let infoColumnMinimumWindow: CGFloat = 960
    /// The ground left and right of the stage's pictures.
    static let stageMargin: CGFloat = 44
    static let railWidth: CGFloat = 120
    static let railDot: CGFloat = 7
    /// The rail's hairline and the ground on both sides of it.
    static let railGap: CGFloat = 40
    /// Where the list's pictures start, and the project filter above them.
    static let listLeading: CGFloat = railWidth + railGap
    static let pictureRadius: CGFloat = 8
    /// A small picture's corners: less on a lower one, which would look like a button.
    static func radius(_ height: CGFloat) -> CGFloat { min(max(height * 0.12, 3), pictureRadius) }
    /// How tall a small picture is; its width follows its proportions (R261). A version in a row of the list, one in the
    /// element page's strip, and one in the line of elements with one version.
    static let rowPicture: CGFloat = 88
    static let stripPicture: CGFloat = 54
    static let singlePicture: CGFloat = 42
    /// The narrowest and the widest small picture, and the lowest a wide one gets, as parts of its line's height (R261).
    static let tileNarrowest: CGFloat = 0.6
    static let tileWidest: CGFloat = 2.75
    static let tileLowest: CGFloat = 0.4
    /// The least width the count or note after those pictures takes; with less left, it gets a line of its own (R262).
    static let singlesText: CGFloat = 240
    /// That line's height: a note's, also while the smaller count stands there, so nothing below moves (R262).
    static let singlesLine: CGFloat = 16

    /// Slide's grip, and its size when the pointer is within `slideReach` of the line or holds it (R192).
    static let slideGrip = CGSize(width: 5, height: 40)
    static let slideGripGrown = CGSize(width: 7, height: 48)
    static let slideReach: CGFloat = 14
    /// How long the line takes to go out at each end.
    static let slideFade: CGFloat = 28

    // MARK: Motion (R196.1: the corners move as the overlay's outline does)

    static let hover = Animation.spring(response: 0.32, dampingFraction: 1.0)
    /// R192: how far the strip's corners swell when their side of the stage is selected. Out and back takes as long as
    /// `hover`, so they are home as the stage's corners arrive.
    static let cornerSwell: CGFloat = 4

    private static func dynamic(light: UInt32, dark: UInt32) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let hex = appearance.bestMatch(from: [.darkAqua, .vibrantDark, .accessibilityHighContrastDarkAqua]) != nil ? dark : light
            return NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                           blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
        })
    }
}

/// R196.1: the icon's two selection corners, top left and bottom right, around a picture of `size`, standing
/// `LibraryTokens.cornerOutset` outside it.
struct SelectionCorners: Shape {
    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: -LibraryTokens.cornerOutset, dy: -LibraryTokens.cornerOutset)
        let arm = LibraryTokens.cornerArm, bend = LibraryTokens.cornerBend
        // Slide can leave less of a picture than an arm is long.
        let across = min(arm, r.width)
        var path = Path()
        path.move(to: CGPoint(x: r.minX, y: r.minY + arm))
        path.addLine(to: CGPoint(x: r.minX, y: r.minY + bend))
        path.addQuadCurve(to: CGPoint(x: r.minX + bend, y: r.minY), control: CGPoint(x: r.minX, y: r.minY))
        path.addLine(to: CGPoint(x: r.minX + across, y: r.minY))
        path.move(to: CGPoint(x: r.maxX, y: r.maxY - arm))
        path.addLine(to: CGPoint(x: r.maxX, y: r.maxY - bend))
        path.addQuadCurve(to: CGPoint(x: r.maxX - bend, y: r.maxY), control: CGPoint(x: r.maxX, y: r.maxY))
        path.addLine(to: CGPoint(x: r.maxX - across, y: r.maxY))
        return path
    }
}

/// R196.4: controls float on the ball's material, glass on macOS 26 and the HUD material on macOS 15.
struct LibraryGlass: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 26.0, *) {
            content.glassEffect(.regular, in: Capsule())
        } else {
            content.background(HUDMaterial().clipShape(Capsule()))
        }
    }
}

/// R196.4: a control that holds a choice stands out from the ground by itself. As glass it was 1.03 to 1 on the light ground,
/// and its choices read as loose words.
struct ChoiceTrack: ViewModifier {
    func body(content: Content) -> some View {
        content.padding(LibraryTokens.trackEdge).background(LibraryTokens.track, in: Capsule())
    }
}

/// The choice in a `ChoiceTrack`, raised a little.
struct ChosenCapsule: View {
    var body: some View {
        Capsule().fill(LibraryTokens.chosen).shadow(color: .black.opacity(0.14), radius: 2, y: 1)
    }
}

/// R261: a faint line inside a picture's edge, so a white one ends on the light ground and a black one on the dark.
struct PictureEdge: ViewModifier {
    let radius: CGFloat
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        content.overlay {
            RoundedRectangle(cornerRadius: radius)
                .strokeBorder(contrast == .increased ? LibraryTokens.ink : scheme == .dark ? .white.opacity(0.16) : .black.opacity(0.08), lineWidth: 0.5)
                .allowsHitTesting(false)
        }
    }
}

private struct HUDMaterial: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .hudWindow
        view.blendingMode = .withinWindow
        view.state = .active
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}

extension View {
    func libraryGlass() -> some View { modifier(LibraryGlass()) }
    func choiceTrack() -> some View { modifier(ChoiceTrack()) }

    /// A menu whose label is drawn as given, in the ink of the buttons beside it; the borderless style draws it grayer.
    func libraryMenu() -> some View { menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize() }
}

extension LibraryIndex.Pick {
    /// R196.3: the color of a version's number, the same wherever it stands on the element's page: blue is the picked one, gray the
    /// one compared with it.
    func color(of number: Int) -> Color {
        number == picked ? LibraryTokens.blue : number == compared ? LibraryTokens.secondary : LibraryTokens.ink
    }
}
