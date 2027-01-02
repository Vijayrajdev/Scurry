import SwiftUI
import ScurryCore

/// Depths: deep electric purple, pure white and neon magenta. On a dark Mac the window is purple with white
/// words. On a light Mac it's white with purple words.
enum Theme {
    static let purple = Color(red: 0x35 / 255, green: 0, blue: 0x6F / 255)
    /// What windows are filled with.
    static let base = pair(light: .white, dark: NSColor(srgbRed: 0x35 / 255, green: 0, blue: 0x6F / 255, alpha: 1))
    static let accent = Color(red: 0xF0 / 255, green: 0, blue: 0xD8 / 255)
    /// The accent behind words: a little deeper, so white text on it is easy to read.
    static var fill: Color { strong ? Color(red: 0xA0 / 255, green: 0, blue: 0x90 / 255) : Color(red: 0xCF / 255, green: 0, blue: 0xBA / 255) }
    /// Increase contrast is on in System Settings. The window is drawn again when that changes.
    static var strong: Bool { NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast }
    /// Behind things that sit a little above the page, such as an unselected choice.
    static let raised = pair(light: ink(0.055), dark: NSColor.white.withAlphaComponent(0.09))
    /// Behind a whole section.
    static let panel = pair(light: NSColor.white.withAlphaComponent(0.72), dark: NSColor(srgbRed: 0x1E / 255, green: 0, blue: 0x45 / 255, alpha: 0.38))
    /// The light in the corners of a window.
    static let glow = pair(light: NSColor(srgbRed: 0xF0 / 255, green: 0, blue: 0xD8 / 255, alpha: 0.17), dark: NSColor(srgbRed: 0xF0 / 255, green: 0, blue: 0xD8 / 255, alpha: 0.46))
    /// Behind things that sit a little below it, such as a text field.
    static let well = pair(light: ink(0.045), dark: NSColor.black.withAlphaComponent(0.24))
    static var line: Color { pair(light: ink(strong ? 0.7 : 0.13), dark: NSColor.white.withAlphaComponent(strong ? 0.7 : 0.15)) }

    private static func ink(_ a: CGFloat) -> NSColor { NSColor(srgbRed: 0x35 / 255, green: 0, blue: 0x6F / 255, alpha: a) }
    /// A colour that follows the Mac's light or dark setting by itself.
    static func pair(light: NSColor, dark: NSColor) -> Color {
        Color(nsColor: NSColor(name: nil) { $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light })
    }
}

extension ShapeStyle where Self == Color {
    /// Words and symbols.
    static var ink: Color { Theme.pair(light: NSColor(srgbRed: 0x35 / 255, green: 0, blue: 0x6F / 255, alpha: 1), dark: .white) }
}

/// How much larger than the standard window the layout is drawn. 1 at 1040 x 740 and below.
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
        let fit = min(window.width / 1040, window.height / 740) / zoom
        let grown = min(max((fit * 40).rounded(.down) / 40, 1), 1.75)
        self.zoom = zoom
        layout = grown * zoom
        text = (1 + (grown - 1) * 0.7) * zoom
        isCompact = window.width / layout < 860
    }
}

enum TextSize: Double, CaseIterable {
    case standard = 1, large = 1.2, larger = 1.4
    var title: String { switch self { case .standard: L("Standard"); case .large: L("Large"); case .larger: L("Larger") } }
    /// The smallest window everything still fits in.
    var smallestWindow: CGSize { CGSize(width: 720 * rawValue, height: 540 * rawValue) }
}

private struct UIScaleKey: EnvironmentKey { static let defaultValue = UIScale() }
extension EnvironmentValues { var uiScale: UIScale { get { self[UIScaleKey.self] } set { self[UIScaleKey.self] = newValue } } }

/// A typeface that follows UIScale. The named sizes are the macOS text styles.
struct Face {
    var size: CGFloat, weight: Font.Weight = .regular, design: Font.Design = .default, isPoster = false
    static let caption = Face(size: 11), callout = Face(size: 12), body = Face(size: 13), headline = Face(size: 13, weight: .bold), title3 = Face(size: 15)
    static func system(size: CGFloat, weight: Font.Weight = .regular) -> Face { Face(size: size, weight: weight) }
    /// SF Pro in its compressed width, for Scurry's own name.
    static func poster(_ size: CGFloat) -> Face { Face(size: size, weight: .black, isPoster: true) }
    /// The large title at the top of a page, in the letters of Scurry's own name.
    static let title = poster(46)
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
    var spacing: CGFloat = 24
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
        let across = scale.isCompact && items.count > 3 ? 2 : max(items.count, 1)
        Grid(horizontalSpacing: 14, verticalSpacing: 14) {
            ForEach(Array(stride(from: 0, to: items.count, by: across)), id: \.self) { i in
                GridRow { ForEach(items[i..<min(i + across, items.count)], id: \.self) { tile($0) } }
            }
        }
    }
}

extension Color { static var secondaryText: Color { Theme.strong ? .ink : Theme.pair(light: NSColor(srgbRed: 0x35 / 255, green: 0, blue: 0x6F / 255, alpha: 0.72), dark: NSColor.white.withAlphaComponent(0.78)) } }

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
            content.background(shape.fill(.ultraThinMaterial)).background(shape.fill(tint ?? .clear)).overlay(shape.stroke(Theme.line))
        }
    }
}

extension View {
    func glass<S: Shape>(_ shape: S, tint: Color? = nil, interactive: Bool = false) -> some View {
        modifier(GlassSurface(shape: shape, tint: tint, interactive: interactive))
    }
    func card() -> some View { modifier(Card()) }
}

/// Scurry's two tones: purple that melts into magenta, or white that melts into pink, from opposite corners.
/// It never moves, so it costs nothing once it's drawn.
struct Backdrop: View {
    /// How far the light reaches, as a part of the larger side.
    var reach: CGFloat = 0.8
    var body: some View {
        GeometryReader { g in
            let r = max(g.size.width, g.size.height) * reach
            ZStack {
                Theme.base
                if !Theme.strong {
                    RadialGradient(colors: [Theme.glow, Theme.glow.opacity(0)], center: .topTrailing, startRadius: 0, endRadius: r)
                    RadialGradient(colors: [Theme.glow.opacity(0.75), Theme.glow.opacity(0)], center: .bottomLeading, startRadius: 0, endRadius: r * 0.8)
                }
            }
        }.accessibilityHidden(true)
    }
}

/// One section of a page: a quiet panel that lets the colour behind it through. It isn't Liquid Glass, which
/// Apple keeps for controls and navigation.
struct Card: ViewModifier {
    @Environment(\.uiScale) private var scale
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 18 * scale.layout, style: .continuous)
        content.frame(maxWidth: .infinity, alignment: .leading).padding(20 * scale.layout)
            .background(Theme.panel, in: shape).overlay(shape.strokeBorder(Theme.line.opacity(Theme.strong ? 1 : 0.6), lineWidth: 1))
    }
}

/// The standard Mac button, in Liquid Glass where macOS has it.
struct PillButtonStyle: PrimitiveButtonStyle {
    var prominent = false
    func makeBody(configuration: Configuration) -> some View {
        if #available(macOS 26, *) {
            if prominent { Button(configuration).buttonStyle(.glassProminent).tint(Theme.fill).controlSize(.large) } else { Button(configuration).buttonStyle(.glass).tint(Color?.none).controlSize(.large) }
        } else {
            if prominent { Button(configuration).buttonStyle(.borderedProminent).tint(Theme.fill).controlSize(.large) } else { Button(configuration).buttonStyle(.bordered).controlSize(.large) }
        }
    }
}

extension View {
    /// For pop-up menus and small buttons: words in the page's own colour, which is easier to read than the accent.
    func quiet() -> some View { tint(Theme.pair(light: NSColor(Theme.purple), dark: .white)) }
    /// A menu as wide as the room it gets, so menus below each other line up.
    @ViewBuilder func wide() -> some View { if #available(macOS 26, *) { buttonSizing(.flexible) } else { self } }
    /// A menu that looks like the buttons beside it. macOS draws menus with a fill of their own, so this one is plain on glass.
    func pillMenu() -> some View { menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize().glass(Capsule(), interactive: true) }
    func pillLabel() -> some View { padding(.horizontal, 12).frame(height: 28).contentShape(Capsule()) }
}

/// Answers the pointer quietly: a little brighter under it, a little smaller while pressed.
struct TileButtonStyle: ButtonStyle {
    @Local var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.brightness(hovering ? 0.05 : 0)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1)
            .animation(.smooth(duration: 0.18), value: hovering)
            .animation(.smooth(duration: 0.15), value: configuration.isPressed)
            .onHover { hovering = $0 }
    }
}

private struct PageKey: EnvironmentKey { static let defaultValue: Binding<Page>? = nil }
extension EnvironmentValues { var page: Binding<Page>? { get { self[PageKey.self] } set { self[PageKey.self] = newValue } } }

/// The page's name, and a switch to the pages that belong with it.
struct PageHeader: View {
    var title: String, subtitle: String
    /// Tamil and Hindi letters reach further below the line.
    private static let gap: CGFloat = Words.areTall ? 10 : 2
    @Environment(\.page) private var page
    @Environment(\.uiScale) private var scale
    var body: some View {
        if let page, page.wrappedValue.siblings.count > 1 {
            // Side by side, or one above the other when the names are too long for that.
            ViewThatFits(in: .horizontal) {
                if !scale.isCompact { HStack(spacing: 16) { words; tabs(page) } }
                VStack(alignment: .leading, spacing: 16) { words; tabs(page) }
            }
        } else { words }
    }
    private var words: some View {
        VStack(alignment: .leading, spacing: Self.gap) {
            Text(title).face(.title).lineLimit(1).fixedSize()
            Text(subtitle).face(.system(size: 14)).foregroundStyle(Color.secondaryText).fixedSize(horizontal: false, vertical: true)
                .frame(idealWidth: 220, maxWidth: .infinity, alignment: .leading)
        }.accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
    }
    private func tabs(_ page: Binding<Page>) -> some View {
        Picker("Show", selection: page) { ForEach(page.wrappedValue.siblings) { Text($0.title).tag($0) } }
            .pickerStyle(.segmented).labelsHidden().fixedSize().controlSize(.large)
    }
}

/// A roomy text field in the app's own style, as tall as the buttons beside it.
struct InputField: View {
    var prompt: String
    @Binding var text: String
    var symbol: String
    @FocusState private var focused: Bool
    @Environment(\.uiScale) private var scale
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        HStack(spacing: 10 * scale.text) {
            Image(systemName: symbol).face(.system(size: 14, weight: .bold)).foregroundStyle(focused ? .ink : Color.secondaryText).accessibilityHidden(true)
            TextField(prompt, text: $text, prompt: Text(prompt).foregroundStyle(Color.secondaryText))
                .textFieldStyle(.plain).face(.system(size: 14)).lineLimit(1).focused($focused)
            if !text.isEmpty {
                Button("Clear", systemImage: "xmark.circle.fill") { text = "" }
                    .labelStyle(.iconOnly).buttonStyle(.plain).foregroundStyle(Color.secondaryText).transition(.opacity)
            }
        }
        .padding(.horizontal, 14 * scale.text).frame(height: 36 * scale.text)
        .background(Theme.well, in: shape)
        .overlay(shape.strokeBorder(focused ? Theme.accent : Theme.line, lineWidth: focused ? 2 : 1))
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
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        TextEditor(text: $text).face(.system(size: 14)).scrollContentBackground(.hidden).focused($focused)
            .padding(.horizontal, 9).padding(.vertical, 11).sized(height: height)
            .background(Theme.well, in: shape)
            .overlay(shape.strokeBorder(focused ? Theme.accent : Theme.line, lineWidth: focused ? 2 : 1))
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

/// Moves a level by exactly one percent.
struct FineStep: View {
    var label: String, value: Double, up: Bool, set: (Double) -> Void
    var body: some View {
        Button { set(LevelStep.next(value, up: up, percent: 1)) } label: {
            Image(systemName: up ? "plus" : "minus").face(.system(size: 11, weight: .bold)).sized(width: 24, height: 24)
                .background(Theme.raised, in: Circle()).contentShape(Circle())
        }
        .buttonStyle(.plain).buttonRepeatBehavior(.enabled).disabled(up ? value >= 1 : value <= 0)
        .accessibilityLabel(up ? L("Raise \(label) by 1 percent") : L("Lower \(label) by 1 percent"))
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

extension View {
    /// Sections used to arrive one after another. Apple's pages are simply there, so now these are too.
    func reveal(_ order: Int) -> some View { self }
}

/// One of several options. The highlight slides to whichever is chosen.
struct ChoiceTile: View {
    var title: String, detail: String, symbol: String, isOn: Bool
    var namespace: Namespace.ID
    var action: () -> Void
    @Environment(\.uiScale) private var scale
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        Button { withAnimation(.smooth(duration: 0.28)) { action() } } label: {
            HStack(spacing: 12) {
                Image(systemName: symbol).face(.system(size: 17, weight: .medium)).sized(width: 24).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).face(.headline).lineLimit(1)
                    Text(detail).face(.callout).foregroundStyle(isOn ? .white : Color.secondaryText).lineLimit(1).minimumScaleFactor(0.85)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 14 * scale.layout).sized(height: 58).foregroundStyle(isOn ? .white : .ink)
            .background {
                shape.fill(Theme.raised)
                if isOn { shape.fill(Theme.fill).matchedGeometryEffect(id: "choice", in: namespace) }
            }
            .overlay { if Theme.strong { shape.strokeBorder(.ink, lineWidth: isOn ? 2 : 1) } }
            .contentShape(shape)
        }
        .buttonStyle(TileButtonStyle()).accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// Scroll bars stay out of sight, unless someone has told macOS always to show them.
enum ScrollBars {
    static let areShown = UserDefaults.standard.string(forKey: "AppleShowScrollBars") == "Always"
    static var visibility: ScrollIndicatorVisibility { areShown ? .visible : .never }
    @MainActor static var room: CGFloat { areShown ? NSScroller.scrollerWidth(for: .regular, scrollerStyle: .legacy) : 0 }
}
