import ScurryCore
import SwiftUI

enum Page: String, CaseIterable, Identifiable {
    case home = "Home", buttons = "Buttons", scrolling = "Scrolling", pointer = "Pointer", apps = "Apps", privacy = "Privacy", support = "Support", author = "Author"
    var id: Self { self }
    /// In the navbar.
    static let main: [Page] = [.home, .buttons, .scrolling, .pointer, .apps]
    /// In the footer.
    static let more: [Page] = [.privacy, .support, .author]
    /// Its key in the View menu, with Command.
    var number: Int { (Self.main + Self.more).firstIndex(of: self)! + 1 }
    var symbol: String {
        switch self {
        case .home: "house.fill"
        case .buttons: "computermouse.fill"
        case .scrolling: "scroll.fill"
        case .pointer: "cursorarrow.motionlines"
        case .apps: "square.grid.2x2.fill"
        case .privacy: "hand.raised.fill"
        case .support: "heart.fill"
        case .author: "person.crop.circle.fill"
        }
    }
}

struct RootView: View {
    @EnvironmentObject var model: AppModel
    @Local var page = Page.home
    @Local var profileID: UUID? = nil
    @Local var selectedButton = 3
    @Namespace private var pill
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        GeometryReader { g in layout(UIScale(window: g.size, zoom: model.textSize.rawValue)) }.ignoresSafeArea()
            // Colours follow this setting, and are only chosen when something is drawn.
            .id(contrast)
    }

    private func layout(_ scale: UIScale) -> some View {
        let k = scale.layout, side = scale.isCompact ? 26 * k : 40 * k
        return VStack(spacing: 0) {
            if model.showsGuide { GuideView() } else {
            navbar(scale.text)
            ScrollView {
                content.padding(.init(top: 26 * k, leading: side, bottom: 30 * k, trailing: side))
                    .frame(maxWidth: 1000 * k, alignment: .topLeading).frame(maxWidth: .infinity)
            }
            .mask { edgeFade }
            .id(page)
            .transition(reduceMotion ? .opacity : .opacity.combined(with: .offset(y: 14)))
            footer(scale.text)
            }
        }
        .foregroundStyle(.white)
        .tint(Theme.accent)
        .face(.body)
        .controlSize(scale.zoom > 1.3 ? .extraLarge : k >= 1.2 ? .large : .regular)
        .background(backdrop(k))
        .environment(\.uiScale, scale)
        .onChange(of: model.requestedPage) { _, p in if let p { page = p; model.requestedPage = nil } }
        .onAppear { if let p = model.requestedPage { page = p; model.requestedPage = nil } }
        .sheet(item: $model.review) { ReviewSheet(review: $0) }
        .alert("Scurry", isPresented: Binding(get: { model.message != nil }, set: { if !$0 { model.message = nil } })) {
            Button("OK") {}
        } message: { Text(model.message ?? "") }
    }

    /// Scrolled content fades out before it reaches the navbar and footer.
    private var edgeFade: some View {
        VStack(spacing: 0) {
            LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: 18)
            Color.black
            LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: 18)
        }
    }

    /// Static on purpose: nothing here redraws while you are not interacting.
    private func backdrop(_ k: CGFloat) -> some View {
        ZStack {
            Theme.base
            RadialGradient(colors: [Theme.accent.opacity(0.50), .clear], center: .topTrailing, startRadius: 0, endRadius: 560 * k)
            RadialGradient(colors: [Theme.accent.opacity(0.30), .clear], center: .bottomLeading, startRadius: 0, endRadius: 460 * k)
            RadialGradient(colors: [Theme.accent.opacity(0.20), .clear], center: .init(x: 0.95, y: 1.05), startRadius: 0, endRadius: 420 * k)
        }
    }

    private func go(_ p: Page) { withAnimation(reduceMotion ? nil : .spring(duration: 0.4, bounce: 0.28)) { page = p } }

    /// The pages people set things up on. In a window it sits below the title bar, where macOS would take clicks as window drags.
    private func navbar(_ k: CGFloat) -> some View {
        HStack(spacing: 2) {
            ForEach(Page.main) { p in
                Button { go(p) } label: {
                    HStack(spacing: 7 * k) {
                        Image(systemName: p.symbol).symbolEffect(.bounce, options: .speed(1.4), value: page == p)
                        Text(p.rawValue)
                    }
                    .face(.system(size: 13, weight: .bold))
                    .padding(.horizontal, 13 * k).frame(height: 30 * k)
                    .background { if page == p { Capsule().fill(Theme.fill).matchedGeometryEffect(id: "pill", in: pill) } }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(page == p ? .isSelected : []).help("\(p.rawValue), ⌘\(p.number)")
            }
        }
        .padding(4)
        .glass(Capsule())
        .padding(.top, model.isFullScreen ? 18 : 32)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .contain).accessibilityLabel("Pages")
    }

    private func footer(_ k: CGFloat) -> some View {
        HStack(spacing: 22 * k) {
            Label(model.status.shortTitle, systemImage: model.status.symbol).help(model.status.title).foregroundStyle(Color.secondaryText)
            VersionLabel(updates: model.updates)
            Spacer()
            ForEach(Page.more) { p in
                Button { go(p) } label: {
                    Label(p.rawValue, systemImage: p.symbol).fontWeight(page == p ? .bold : .medium)
                        .foregroundStyle(page == p ? .white : Color.secondaryText)
                        .frame(height: 40 * k)
                        .overlay(alignment: .top) { if page == p { Capsule().fill(Theme.accent).frame(height: 3).matchedGeometryEffect(id: "mark", in: pill) } }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(page == p ? .isSelected : [])
            }
        }
        .face(.callout)
        .padding(.horizontal, 24 * k)
        .overlay(alignment: .top) { Rectangle().fill(.white.opacity(0.14)).frame(height: 1) }
    }

    @ViewBuilder private var content: some View {
        switch page {
        case .home: HomePage(page: $page, selectedButton: $selectedButton)
        case .buttons: ButtonsPage(profileID: $profileID, selected: $selectedButton)
        case .scrolling: ScrollingPage(profileID: $profileID)
        case .pointer: PointerPage()
        case .apps: AppsPage(page: $page, profileID: $profileID)
        case .privacy: PrivacyPage()
        case .support: SupportPage()
        case .author: AuthorPage()
        }
    }
}

/// Appears once a mouse has settings of its own.
struct MousePicker: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        if !model.config.mice.isEmpty {
            Picker("Mouse", selection: $model.editedMouse) {
                Text("Every mouse").tag(MouseID?.none)
                ForEach(model.config.mice, id: \.mouse) { Text($0.name).tag(MouseID?.some($0.mouse)) }
            }.fixedSize().accessibilityLabel("Mouse")
        }
    }
}

extension AppModel {
    var editedMouseName: String? { editedMouse.flatMap { m in config.mice.first { $0.mouse == m }?.name } }
    /// When these settings apply. nil if it's always.
    func scope(_ p: Profile, app: String) -> String? {
        let parts = [p.bundleID == nil ? nil : "while \(p.name) \(app)", p.mouse == nil ? nil : editedMouseName.map { "with \($0)" }].compactMap { $0 }
        return parts.isEmpty ? nil : "Only \(parts.joined(separator: " "))."
    }
}

struct ProfilePicker: View {
    @EnvironmentObject var model: AppModel
    @Binding var profileID: UUID?
    var body: some View {
        if !model.config.appProfiles.isEmpty || !model.config.mice.isEmpty {
            HStack(spacing: 18) {
                if !model.config.appProfiles.isEmpty {
                    Picker("Settings for", selection: $profileID) {
                        Text("All apps").tag(UUID?.none)
                        ForEach(model.config.appProfiles) { Text($0.name).tag(UUID?.some($0.id)) }
                    }.fixedSize().accessibilityLabel("Settings for")
                }
                MousePicker()
            }
        }
    }
}
