import SwiftUI

/// Depths: Deep Electric Purple base, Pure White surface, Neon Magenta Pink accent.
enum Theme {
    static let base = Color(red: 0x35 / 255, green: 0, blue: 0x6F / 255)
    static let accent = Color(red: 0xF0 / 255, green: 0, blue: 0xD8 / 255)
    /// Text is white, so the white surface is only ever a light frost.
    static let surface = Color.white.opacity(0.35)
}

extension Font {
    /// Poster headline: SF Pro in its compressed width.
    static func poster(_ size: CGFloat) -> Font { .system(size: size, weight: .black).width(.compressed) }
}

extension Color { static let secondaryText = Color.white.opacity(0.78) }

/// `@State` is a macro in the current SDK and its plugin ships only with full Xcode.
/// This wraps the same storage so the project builds with the Command Line Tools alone.
@propertyWrapper struct Local<Value>: DynamicProperty {
    private var storage: State<Value>
    init(wrappedValue: Value) { storage = State(initialValue: wrappedValue) }
    var wrappedValue: Value { get { storage.wrappedValue } nonmutating set { storage.wrappedValue = newValue } }
    var projectedValue: Binding<Value> { storage.projectedValue }
}

struct GlassSurface<S: Shape>: ViewModifier {
    var shape: S, tint: Color?, interactive: Bool
    func body(content: Content) -> some View {
        if #available(macOS 26, *) {
            content.glassEffect(.regular.tint(tint).interactive(interactive), in: shape)
        } else {
            content.background(shape.fill(.ultraThinMaterial)).background(shape.fill(tint ?? .clear))
                .overlay(shape.stroke(.white.opacity(0.12)))
        }
    }
}

extension View {
    func glass<S: Shape>(_ shape: S, tint: Color? = nil, interactive: Bool = false) -> some View {
        modifier(GlassSurface(shape: shape, tint: tint, interactive: interactive))
    }
    func card() -> some View { modifier(Card()) }
}

/// Content sits on a plain fill. Apple reserves Liquid Glass for controls and navigation.
struct Card: ViewModifier {
    @Environment(\.colorSchemeContrast) private var contrast
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous), strong = contrast == .increased
        content.padding(22).frame(maxWidth: .infinity, alignment: .leading)
            .background(strong ? AnyShapeStyle(.black.opacity(0.45)) : AnyShapeStyle(.white.opacity(0.08)), in: shape)
            .overlay(shape.stroke(.white.opacity(strong ? 0.7 : 0.14)))
    }
}

struct PillButtonStyle: ButtonStyle {
    var prominent = false
    @Environment(\.isEnabled) private var isEnabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size: 14, weight: .bold)).foregroundStyle(.white)
            .padding(.horizontal, 16).padding(.vertical, 9)
            .contentShape(Capsule())
            .background { if prominent { Capsule().fill(Theme.accent) } }
            .glass(Capsule(), tint: prominent ? Theme.accent : Theme.surface.opacity(0.35), interactive: isEnabled)
            .opacity(isEnabled ? 1 : 0.45)
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.spring(duration: 0.25, bounce: 0.35), value: configuration.isPressed)
    }
}

/// Lifts and brightens slightly under the pointer.
struct TileButtonStyle: ButtonStyle {
    @Local var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.brightness(hovering ? 0.07 : 0)
            .scaleEffect(reduceMotion ? 1 : configuration.isPressed ? 0.97 : hovering ? 1.02 : 1)
            .animation(.spring(duration: 0.3, bounce: 0.35), value: hovering)
            .animation(.spring(duration: 0.2), value: configuration.isPressed)
            .onHover { hovering = $0 }
    }
}

struct PageHeader: View {
    var title: String, subtitle: String
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).textCase(.uppercase).font(.poster(84)).frame(height: 74)
            Text(subtitle).font(.title3).foregroundStyle(Color.secondaryText)
        }.accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader).reveal(0)
    }
}

struct SliderRow: View {
    var title: String, low: String, high: String
    @Binding var value: Double
    var range: ClosedRange<Double>
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
            HStack {
                Text(low).font(.caption).foregroundStyle(Color.secondaryText)
                Slider(value: $value, in: range).accessibilityLabel(title)
                Text(high).font(.caption).foregroundStyle(Color.secondaryText)
            }
        }
    }
}

/// A switch with its label on the left and the control on the right edge.
struct TrailingSwitchStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack {
            configuration.label.accessibilityHidden(true)
            Spacer(minLength: 12)
            Toggle(isOn: configuration.$isOn) { configuration.label }.labelsHidden().toggleStyle(.switch)
        }
    }
}

/// Sections glide into place one after another when a page opens.
struct Reveal: ViewModifier {
    var order: Int
    @Local var shown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func body(content: Content) -> some View {
        content.opacity(shown ? 1 : 0).offset(y: shown || reduceMotion ? 0 : 22).scaleEffect(shown || reduceMotion ? 1 : 0.985, anchor: .top)
            .onAppear { withAnimation(.spring(duration: 0.5, bounce: 0.18).delay(Double(order) * 0.05)) { shown = true } }
    }
}
extension View { func reveal(_ order: Int) -> some View { modifier(Reveal(order: order)) } }

/// One of several options. The highlight slides to whichever is chosen.
struct ChoiceTile: View {
    var title: String, detail: String, symbol: String, isOn: Bool
    var namespace: Namespace.ID
    var action: () -> Void
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        Button { withAnimation(.spring(duration: 0.42, bounce: 0.26)) { action() } } label: {
            VStack(alignment: .leading, spacing: 10) {
                Image(systemName: symbol).font(.system(size: 22, weight: .bold)).frame(height: 26).symbolEffect(.bounce, value: isOn)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(size: 15, weight: .bold)).lineLimit(1)
                    Text(detail).font(.callout).foregroundStyle(.white.opacity(isOn ? 0.95 : 0.74)).lineLimit(1).minimumScaleFactor(0.85)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading).padding(16)
            .background {
                shape.fill(.white.opacity(0.08))
                if isOn { shape.fill(Theme.accent).matchedGeometryEffect(id: "choice", in: namespace) }
            }
            .contentShape(shape)
        }
        .buttonStyle(TileButtonStyle()).accessibilityAddTraits(isOn ? .isSelected : [])
    }
}
