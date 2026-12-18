import SwiftUI

/// The Apple TV look: near-black content under a translucent sidebar, white for emphasis, colour only for
/// meaning (live is red, a like is pink).
enum Theme {
    static let background = Color(white: 0.07)
    static let surface = Color.white.opacity(0.07)
    static let surfaceHover = Color.white.opacity(0.12)
    static let hairline = Color.white.opacity(0.08)
    static let secondary = Color.white.opacity(0.55)
    static let live = Color(red: 1.0, green: 0.23, blue: 0.19)
    static let like = Color.pink
    static let new = Color.blue
    /// The app icon's two colours: its teal ribbon and the deep blue behind it.
    static let teal = Color(red: 0.25, green: 0.9, blue: 0.8)
    static let deepBlue = Color(red: 0.1, green: 0.24, blue: 0.85)
    static let brand = LinearGradient(colors: [teal, deepBlue], startPoint: .topLeading, endPoint: .bottomTrailing)
    /// The horizontal margin every page lines up on.
    static let margin: CGFloat = 40
}

struct Avatar: View {
    let url: URL?
    var size: CGFloat = 36

    var body: some View {
        AsyncImage(url: url) { $0.resizable().aspectRatio(contentMode: .fill) } placeholder: {
            Image(systemName: "person.fill").foregroundStyle(Theme.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Theme.surface)
        }
        .frame(width: size, height: size)
        .clipShape(.circle)
        .accessibilityHidden(true)
    }
}

/// Apple TV's focus lift, on pointer hover: a little larger, with a soft shadow under it.
struct HoverLift: ViewModifier {
    @State private var hovering = false
    @AppStorage(Pref.hoverAnimation) private var enabled = true

    func body(content: Content) -> some View {
        content
            .scaleEffect(hovering ? 1.05 : 1)
            .shadow(color: .black.opacity(hovering ? 0.6 : 0.25), radius: hovering ? 22 : 8, y: hovering ? 14 : 4)
            .animation(.spring(duration: 0.3, bounce: 0.25), value: hovering)
            .onHover { hovering = enabled && $0 }
            .zIndex(hovering ? 1 : 0)
    }
}

/// A capsule button: white with dark text (the main action), outlined, or quiet glass.
struct PillButtonStyle: ButtonStyle {
    enum Kind { case filled, outlined, quiet }
    var kind: Kind = .quiet

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .padding(.horizontal, 18)
            .frame(height: 36)
            .foregroundStyle(kind == .filled ? .black : .white)
            .background {
                switch kind {
                case .filled: Capsule().fill(.white)
                case .outlined: Capsule().strokeBorder(.white.opacity(0.7), lineWidth: 1.2)
                case .quiet: Color.clear.glass(in: Capsule(), interactive: true)
                }
            }
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
            .contentShape(Capsule())
    }
}

extension View {
    func hoverLift() -> some View { modifier(HoverLift()) }

    /// Liquid Glass in `shape` (macOS 26); `interactive` glass answers the pointer and press. A material
    /// before macOS 26, solid when glass is switched off or Reduce Transparency is on.
    func glass(in shape: some Shape, interactive: Bool = false, tint: Color? = nil) -> some View {
        modifier(GlassSurface(shape: shape, interactive: interactive, tint: tint))
    }

    /// A bar over the top of this view that its pages scroll on under, blurred. On macOS 26 a safe-area bar,
    /// so the system draws its soft scroll-edge blur there too; before that, an inset.
    @ViewBuilder func topBar(@ViewBuilder _ bar: () -> some View) -> some View {
        if #available(macOS 26, *) {
            safeAreaBar(edge: .top, spacing: 0) { bar().background { TopBarGlass() } }
                .scrollEdgeEffectStyle(.soft, for: .top)
        } else {
            safeAreaInset(edge: .top, spacing: 0) { bar().background { TopBarGlass() } }
        }
    }

    /// A page's backdrop: see-through to the window's glass, so the desktop's colours drift under it.
    func pageBackground() -> some View { modifier(PageBackground()) }
}

/// Whether glass is in use: the setting, unless Reduce Transparency is on.
struct GlassEnabled: DynamicProperty {
    @AppStorage(Pref.liquidGlass) private var setting = true
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    var on: Bool { setting && !reduceTransparency }
}

/// Internal, with its own init: Xcode 26.0's compiler made the synthesized init of a private struct
/// inaccessible to the `glass(in:)` extension beside it, and the release build failed.
struct GlassSurface<S: Shape>: ViewModifier {
    let shape: S
    let interactive: Bool
    let tint: Color?
    var glass = GlassEnabled()

    init(shape: S, interactive: Bool, tint: Color?) {
        self.shape = shape
        self.interactive = interactive
        self.tint = tint
    }

    func body(content: Content) -> some View {
        if #available(macOS 26, *), glass.on {
            content.glassEffect(Glass.regular.tint(tint).interactive(interactive), in: shape)
        } else {
            content
                .background((tint ?? .clear).opacity(0.5), in: shape)
                .background(glass.on ? AnyShapeStyle(.ultraThinMaterial) : AnyShapeStyle(Color(white: 0.16)), in: shape)
                .overlay(shape.stroke(.white.opacity(0.12)))
        }
    }
}

/// Frosted glass behind the top bar, clear at its bottom edge so the page fades in under it, not cut off.
private struct TopBarGlass: View {
    var glass = GlassEnabled()

    var body: some View {
        Rectangle()
            .fill(glass.on ? AnyShapeStyle(.ultraThinMaterial) : AnyShapeStyle(Theme.background))
            .overlay(alignment: .top) { Rectangle().fill(.white.opacity(0.04)).frame(height: 1) }
            .mask {
                LinearGradient(stops: [.init(color: .black, location: 0),
                                       .init(color: .black.opacity(0.7), location: 0.55),
                                       .init(color: .clear, location: 1)],
                               startPoint: .top, endPoint: .bottom)
            }
            .padding(.bottom, -16)   // the fade runs a little past the bar
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

private struct PageBackground: ViewModifier {
    var glass = GlassEnabled()

    func body(content: Content) -> some View {
        // Fills the column: a page narrower than it would otherwise leave a band of a different tint.
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.background.opacity(glass.on ? 0.72 : 1))
    }
}

/// The main window's backdrop: the desktop behind it, blurred, under the pages' tint; solid with glass off.
struct WindowGlass: ViewModifier {
    var glass = GlassEnabled()

    func body(content: Content) -> some View {
        if #available(macOS 26, *) {
            content
                .containerBackground(glass.on ? AnyShapeStyle(.ultraThinMaterial) : AnyShapeStyle(Theme.background),
                                     for: .window)
                .scrollEdgeEffectStyle(.soft, for: .top)
        } else {
            content.containerBackground(glass.on ? AnyShapeStyle(.ultraThinMaterial) : AnyShapeStyle(Theme.background),
                                        for: .window)
        }
    }
}
