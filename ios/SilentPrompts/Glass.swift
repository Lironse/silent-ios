import SwiftUI

/// The look shared by Silent's screens: Liquid Glass for controls on iOS 26 and later, a frosted material with a lit edge on
/// iOS 18. Glass is only for things you press and for the pill; text and settings rows stay on plain backgrounds.
enum Look {
    static let accent = Color(red: 0.2, green: 0.5, blue: 1)   // links, icons
    static let button = Color(red: 0, green: 0.4, blue: 0.8)   // behind white words: 5.6 : 1, the brighter blue is only 3.7
}

extension PillState.Kind {
    /// The state's colour, used by the pill's badge and by the light behind the app's screen.
    var tint: UIColor {
        switch self {
        case .waiting: return UIColor(red: 0.42, green: 0.48, blue: 0.62, alpha: 1)
        case .listening, .reading: return UIColor(red: 0.2, green: 0.5, blue: 1, alpha: 1)
        case .done: return UIColor(red: 0.16, green: 0.72, blue: 0.42, alpha: 1)
        case .problem: return UIColor(red: 0.95, green: 0.52, blue: 0.12, alpha: 1)
        }
    }
}

extension View {
    /// A piece of glass behind the view.
    @ViewBuilder func glassSurface<S: InsettableShape>(in shape: S) -> some View {
        if #available(iOS 26.0, *) { glassEffect(.regular, in: shape) } else { frosted(in: shape) }
    }

    private func frosted<S: InsettableShape>(in shape: S) -> some View {
        background(.ultraThinMaterial, in: shape)
            .overlay { shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.35), .white.opacity(0.06)], startPoint: .top, endPoint: .bottom)) }
            .shadow(color: .black.opacity(0.35), radius: 14, y: 6)
    }

    /// The one main action on a screen.
    @ViewBuilder func mainButton() -> some View {
        if #available(iOS 26.0, *) {
            buttonStyle(.glassProminent).buttonBorderShape(.capsule).controlSize(.extraLarge).tint(Look.button)
        } else {
            buttonStyle(.borderedProminent).buttonBorderShape(.capsule).controlSize(.large).tint(Look.button)
        }
    }

    /// A round icon button next to the main action.
    @ViewBuilder func roundButton() -> some View {
        if #available(iOS 26.0, *) {
            buttonStyle(.glass).buttonBorderShape(.circle).controlSize(.extraLarge)
        } else {
            buttonStyle(FrostedCircle())
        }
    }
}

private struct FrostedCircle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(width: 50, height: 50)
            .background(.ultraThinMaterial, in: Circle())
            .overlay { Circle().strokeBorder(.white.opacity(0.18)) }
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .animation(.snappy(duration: 0.2), value: configuration.isPressed)
    }
}

/// Buttons that sit side by side: on iOS 26 their glass is drawn together and can flow from one into the other.
struct GlassRow<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        if #available(iOS 26.0, *) {
            GlassEffectContainer(spacing: 12) { HStack(spacing: 14) { content } }
        } else {
            HStack(spacing: 14) { content }
        }
    }
}

/// Dark, slow-changing light behind the app's screen, in the colour of what the pill is doing. Glass needs something behind
/// it to bend; on plain black it is invisible.
struct Backdrop: View {
    var kind: PillState.Kind
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        let c = Color(uiColor: kind.tint), base = Color(red: 0.02, green: 0.025, blue: 0.05)
        MeshGradient(width: 3, height: 3,
                     points: [[0, 0], [0.5, 0], [1, 0], [0, 0.42], [0.62, 0.36], [1, 0.5], [0, 1], [0.5, 1], [1, 1]],
                     colors: [c.mix(with: base, by: 0.35), c.mix(with: base, by: 0.55), c.mix(with: .purple, by: 0.35).mix(with: base, by: 0.5),
                              c.mix(with: base, by: 0.8), c.mix(with: base, by: 0.88), base,
                              base, base, c.mix(with: base, by: 0.72)])
            .animation(still ? nil : .smooth(duration: 0.8), value: kind)
            .ignoresSafeArea()
    }
}
