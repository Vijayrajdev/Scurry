import SwiftUI

/// Depths: Deep Electric Purple base, Pure White surface, Neon Magenta Pink accent.
enum Theme {
    static let base = Color(red: 0x35 / 255, green: 0, blue: 0x6F / 255)
    static let accent = Color(red: 0xF0 / 255, green: 0, blue: 0xD8 / 255)
    /// The accent behind words: a little deeper, so white text on it is easy to read.
    static var fill: Color { strong ? Color(red: 0xA0 / 255, green: 0, blue: 0x90 / 255) : Color(red: 0xCF / 255, green: 0, blue: 0xBA / 255) }
    /// Increase contrast is on in System Settings. The window is drawn again when that changes.
    static var strong: Bool { NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast }
    /// Text is white, so the white surface is only ever a light frost.
    static let surface = Color.white.opacity(0.35)
}

/// How much larger than the standard window the layout is drawn. 1 at 1120 x 805 and below.
struct UIScale: Equatable {
    var layout: CGFloat = 1
    /// Reading text grows more gently than pictures and headlines.
    var text: CGFloat = 1
    /// The chosen text size on its own, for sheets and small windows.
    var zoom: CGFloat = 1
    /// Too narrow for things to sit side by side.
    var isCompact = false
    init(zoom: CGFloat = 1) { self.zoom = zoom; layout = zoom; text = zoom }
    init(window: CGSize, zoom: CGFloat) {
        // Small steps, so resizing a window doesn't lay everything out again for every pixel.
        let fit = min(window.width / 1120, window.height / 805) / zoom
        let grown = min(max((fit * 40).rounded(.down) / 40, 1), 1.75)
        self.zoom = zoom
        layout = grown * zoom
        text = (1 + (grown - 1) * 0.7) * zoom
        isCompact = window.width / layout < 960
    }
}

enum TextSize: Double, CaseIterable {
    case standard = 1, large = 1.2, larger = 1.4
    var title: String { switch self { case .standard: "Standard"; case .large: "Large"; case .larger: "Larger" } }
    /// The smallest window everything still fits in.
    var smallestWindow: CGSize { CGSize(width: 720 * rawValue, height: 540 * rawValue) }
}

private struct UIScaleKey: EnvironmentKey { static let defaultValue = UIScale() }
extension EnvironmentValues { var uiScale: UIScale { get { self[UIScaleKey.self] } set { self[UIScaleKey.self] = newValue } } }

/// A typeface that follows UIScale. The named sizes are the macOS text styles.
struct Face {
    var size: CGFloat, weight: Font.Weight = .regular, design: Font.Design = .default, isPoster = false
    static let caption = Face(size: 10), callout = Face(size: 12), body = Face(size: 13), headline = Face(size: 13, weight: .bold), title3 = Face(size: 15)
    static func system(size: CGFloat, weight: Font.Weight = .regular) -> Face { Face(size: size, weight: weight) }
    /// Poster headline: SF Pro in its compressed width.
    static func poster(_ size: CGFloat) -> Face { Face(size: size, weight: .black, isPoster: true) }
    func weight(_ w: Font.Weight) -> Face { var f = self; f.weight = w; return f }
    func bold() -> Face { weight(.bold) }
    func mono() -> Face { var f = self; f.design = .monospaced; return f }
    func font(_ s: UIScale) -> Font {
        isPoster ? .system(size: size * s.layout, weight: weight).width(.compressed) : .system(size: size * s.text, weight: weight, design: design)
    }
}
private struct FaceModifier: ViewModifier {
    var face: Face
    @Environment(\.uiScale) private var scale
    func body(content: Content) -> some View { content.font(face.font(scale)) }
}
private struct SizedModifier: ViewModifier {
    var width: CGFloat?, height: CGFloat?
    @Environment(\.uiScale) private var scale
    func body(content: Content) -> some View { content.frame(width: width.map { $0 * scale.layout }, height: height.map { $0 * scale.layout }) }
}
extension View {
    func face(_ f: Face) -> some View { modifier(FaceModifier(face: f)) }
    /// A fixed frame that follows UIScale.
    func sized(width: CGFloat? = nil, height: CGFloat? = nil) -> some View { modifier(SizedModifier(width: width, height: height)) }
}

/// The column every page is built from.
struct PageStack<Content: View>: View {
    var spacing: CGFloat = 28
    @ViewBuilder var content: Content
    @Environment(\.uiScale) private var scale
    var body: some View { VStack(alignment: .leading, spacing: spacing * scale.layout) { content } }
}

/// Side by side, or one above the other when there isn't room.
struct Beside<Content: View>: View {
    var alignment: VerticalAlignment = .top, spacing: CGFloat = 18
    @ViewBuilder var content: Content
    @Environment(\.uiScale) private var scale
    var body: some View {
        let layout = scale.isCompact ? AnyLayout(VStackLayout(alignment: .leading, spacing: spacing)) : AnyLayout(HStackLayout(alignment: alignment, spacing: spacing))
        layout { content }
    }
}

/// Four choices in a row, or in two rows when there isn't room.
struct ChoiceGrid<Item: Hashable, Tile: View>: View {
    var items: [Item]
    @ViewBuilder var tile: (Item) -> Tile
    @Environment(\.uiScale) private var scale
    var body: some View {
        let across = scale.isCompact ? 2 : max(items.count, 1)
        Grid(horizontalSpacing: 14, verticalSpacing: 14) {
            ForEach(Array(stride(from: 0, to: items.count, by: across)), id: \.self) { i in
                GridRow { ForEach(items[i..<min(i + across, items.count)], id: \.self) { tile($0) } }
            }
        }
    }
}

extension Color { static var secondaryText: Color { .white.opacity(Theme.strong ? 1 : 0.82) } }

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
    @Environment(\.uiScale) private var scale
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous), strong = contrast == .increased
        content.padding(22 * scale.layout).frame(maxWidth: .infinity, alignment: .leading)
            .background(strong ? AnyShapeStyle(.black.opacity(0.45)) : AnyShapeStyle(.white.opacity(0.08)), in: shape)
            .overlay(shape.stroke(.white.opacity(strong ? 0.7 : 0.14)))
    }
}

struct PillButtonStyle: ButtonStyle {
    var prominent = false
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.uiScale) private var scale
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.face(.system(size: 14, weight: .bold)).foregroundStyle(.white)
            .padding(.horizontal, 16 * scale.text).padding(.vertical, 9 * scale.text)
            .contentShape(Capsule())
            .background { if prominent { Capsule().fill(Theme.fill) } }
            .glass(Capsule(), tint: prominent ? Theme.fill : Theme.surface.opacity(0.35), interactive: isEnabled)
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
            Text(title).textCase(.uppercase).face(.poster(84)).sized(height: 74)
            Text(subtitle).face(.title3).foregroundStyle(Color.secondaryText)
        }.accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader).reveal(0)
    }
}

/// A roomy text field in the app's own style, as tall as the buttons beside it.
struct InputField: View {
    var prompt: String
    @Binding var text: String
    var symbol: String
    @FocusState private var focused: Bool
    @Environment(\.uiScale) private var scale
    @Environment(\.colorSchemeContrast) private var contrast
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        HStack(spacing: 10 * scale.text) {
            Image(systemName: symbol).face(.system(size: 14, weight: .bold)).foregroundStyle(focused ? .white : Color.secondaryText).accessibilityHidden(true)
            TextField(prompt, text: $text, prompt: Text(prompt).foregroundStyle(Color.secondaryText))
                .textFieldStyle(.plain).face(.system(size: 14)).lineLimit(1).focused($focused)
            if !text.isEmpty {
                Button("Clear", systemImage: "xmark.circle.fill") { text = "" }
                    .labelStyle(.iconOnly).buttonStyle(.plain).foregroundStyle(Color.secondaryText).transition(.opacity)
            }
        }
        .padding(.horizontal, 14 * scale.text).frame(height: 44 * scale.text)
        .background(.black.opacity(0.24), in: shape)
        .overlay(shape.strokeBorder(focused ? Theme.accent : .white.opacity(contrast == .increased ? 0.7 : 0.18), lineWidth: focused ? 2 : 1))
        .contentShape(shape).onTapGesture { focused = true }
        .animation(.smooth(duration: 0.2), value: focused)
    }
}

/// The same field for several lines of text.
struct NoteField: View {
    var label: String
    @Binding var text: String
    var height: CGFloat
    @FocusState private var focused: Bool
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        TextEditor(text: $text).face(.system(size: 14)).scrollContentBackground(.hidden).focused($focused)
            .padding(.horizontal, 9).padding(.vertical, 11).sized(height: height)
            .background(.black.opacity(0.24), in: shape)
            .overlay(shape.strokeBorder(focused ? Theme.accent : .white.opacity(0.18), lineWidth: focused ? 2 : 1))
            .animation(.smooth(duration: 0.2), value: focused).accessibilityLabel(label)
    }
}

struct SliderRow: View {
    var title: String, low: String, high: String
    @Binding var value: Double
    var range: ClosedRange<Double>
    /// How VoiceOver reads the value.
    var spoken: (Double) -> String = { $0.formatted(.percent.precision(.fractionLength(0))) }
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
            HStack {
                Text(low).face(.caption).foregroundStyle(Color.secondaryText)
                Slider(value: $value, in: range).accessibilityLabel(title).accessibilityValue(spoken(value))
                Text(high).face(.caption).foregroundStyle(Color.secondaryText)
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
    @Environment(\.uiScale) private var scale
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        Button { withAnimation(.spring(duration: 0.42, bounce: 0.26)) { action() } } label: {
            VStack(alignment: .leading, spacing: 10) {
                Image(systemName: symbol).face(.system(size: 22, weight: .bold)).sized(height: 26).symbolEffect(.bounce, value: isOn)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).face(.system(size: 15, weight: .bold)).lineLimit(1)
                    Text(detail).face(.callout).foregroundStyle(isOn ? .white : Color.secondaryText).lineLimit(1).minimumScaleFactor(0.85)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading).padding(16 * scale.layout)
            .background {
                shape.fill(.white.opacity(0.08))
                if isOn { shape.fill(Theme.fill).matchedGeometryEffect(id: "choice", in: namespace) }
            }
            .overlay { if Theme.strong { shape.strokeBorder(.white.opacity(isOn ? 1 : 0.6), lineWidth: isOn ? 2 : 1) } }
            .contentShape(shape)
        }
        .buttonStyle(TileButtonStyle()).accessibilityAddTraits(isOn ? .isSelected : [])
    }
}
