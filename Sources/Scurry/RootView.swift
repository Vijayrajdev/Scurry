import ScurryCore
import SwiftUI

enum Page: String, CaseIterable, Identifiable {
    case home = "Home", buttons = "Buttons", scrolling = "Scrolling", pointer = "Pointer", keys = "Keys", shortcuts = "Shortcuts", scurryKey = "Scurry key"
    case displays = "Displays", apps = "Apps", general = "General", privacy = "Privacy", support = "Support", author = "Author"
    var id: Self { self }

    /// The five places in the toolbar.
    enum Area: String, CaseIterable, Identifiable {
        case home = "Home", mouse = "Mouse", keyboard = "Keyboard", displays = "Displays", apps = "Apps"
        var id: Self { self }
        var pages: [Page] {
            switch self {
            case .home: [.home]
            case .mouse: [.buttons, .scrolling, .pointer]
            case .keyboard: [.keys, .shortcuts, .scurryKey]
            case .displays: [.displays]
            case .apps: [.apps]
            }
        }
    }
    /// nil for the pages in the footer.
    var area: Area? { Area.allCases.first { $0.pages.contains(self) } }
    var siblings: [Page] { area?.pages ?? [] }
    static let main = Area.allCases.flatMap(\.pages)
    static let footer: [Page] = [.general, .privacy, .support, .author]
    /// Its key in the View menu, with Command.
    var number: Int? { Self.main.firstIndex(of: self).map { $0 + 1 } }
    var symbol: String {
        switch self {
        case .home: "house"
        case .buttons: "computermouse"
        case .scrolling: "scroll"
        case .pointer: "cursorarrow.motionlines"
        case .keys: "keyboard"
        case .shortcuts: "command"
        case .scurryKey: "capslock"
        case .displays: "display"
        case .apps: "square.grid.2x2"
        case .general: "gearshape"
        case .privacy: "hand.raised"
        case .support: "heart"
        case .author: "person.crop.circle"
        }
    }
}

struct RootView: View {
    @EnvironmentObject var model: AppModel
    @Local var page = Page.home
    /// Where someone was in each area, so coming back returns there.
    @Local var last: [Page.Area: Page] = [:]
    @Local var profileID: UUID? = nil
    @Local var selectedButton = 3
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        GeometryReader { g in layout(UIScale(window: g.size, zoom: model.textSize.rawValue)) }
            // Colours follow this setting, and are only chosen when something is drawn.
            .id(contrast)
            // In full screen, macOS moves the toolbar to a grey strip of its own. Drawn here instead, the page goes up to the edge.
            .safeAreaInset(edge: .top, spacing: 0) {
                if model.isFullScreen, !model.showsGuide { areas.controlSize(.large).fixedSize().padding(4).glass(Capsule()).frame(maxWidth: .infinity).frame(height: 52) }
            }
            .background { Backdrop().ignoresSafeArea() }
            .toolbar { if !model.showsGuide, !model.isFullScreen { toolbar } }
            .toolbar(model.isFullScreen ? .hidden : .automatic, for: .windowToolbar)
    }

    private var area: Binding<Page.Area?> {
        Binding(get: { page.area }, set: { if let a = $0 { go(last[a] ?? a.pages[0]) } })
    }
    /// The standard Mac toolbar, which macOS draws in Liquid Glass.
    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .principal) { areas }
    }
    private var areas: some View {
        Picker("Pages", selection: area) { ForEach(Page.Area.allCases) { Text($0.rawValue).tag(Page.Area?.some($0)) } }
            .pickerStyle(.segmented).labelsHidden()
    }

    private func layout(_ scale: UIScale) -> some View {
        let k = scale.layout, side = (scale.isCompact ? 28 : 40) * k
        return VStack(spacing: 0) {
            if model.showsGuide { GuideView(keyboards: model.keyboards, displays: model.displays) } else if page == .home {
                // The room fills the whole window, behind the toolbar too.
                HomePage(page: Binding(get: { page }, set: go), displays: model.displays, keyboards: model.keyboards)
            } else if page == .author { AuthorPage() } else {
                ScrollView {
                    content.padding(.init(top: 20 * k, leading: side, bottom: 36 * k, trailing: side))
                        .frame(maxWidth: 940 * k, alignment: .topLeading).frame(maxWidth: .infinity)
                }
                .id(page)
            }
            if !model.showsGuide { Footer(page: Binding(get: { page }, set: go), updates: model.updates) }
        }
        .foregroundStyle(.ink)
        .tint(Theme.accent)
        .face(.body)
        .controlSize(scale.zoom > 1.3 ? .extraLarge : k >= 1.2 ? .large : .regular)
        // With a mouse, macOS would show bars that take up room on long pages only, so every page would start somewhere else.
        .scrollIndicators(.never)
        .environment(\.uiScale, scale)
        .environment(\.page, Binding(get: { page }, set: go))
        .onChange(of: model.requestedPage) { _, p in if let p { go(p); model.requestedPage = nil } }
        .onAppear { if let p = model.requestedPage { page = p; model.requestedPage = nil } }
        .sheet(item: $model.review) { ReviewSheet(review: $0) }
        .modifier(KeyCheck(keyboards: model.keyboards))
        .alert("Scurry", isPresented: Binding(get: { model.message != nil }, set: { if !$0 { model.message = nil } })) {
            Button("OK") {}
        } message: { Text(model.message ?? "") }
    }

    private func go(_ p: Page) {
        if let a = p.area { last[a] = p }
        // At once, as in System Settings: a fade would show two pages through each other.
        page = p
    }

    @ViewBuilder private var content: some View {
        let page = Binding(get: { self.page }, set: go)
        switch self.page {
        case .home, .author: EmptyView()
        case .buttons: ButtonsPage(profileID: $profileID, selected: $selectedButton)
        case .scrolling: ScrollingPage(profileID: $profileID)
        case .pointer: PointerPage()
        case .keys: KeysPage(keyboards: model.keyboards)
        case .shortcuts: ShortcutsPage(keyboards: model.keyboards)
        case .scurryKey: ScurryKeyPage(keyboards: model.keyboards)
        case .displays: DisplaysPage(displays: model.displays)
        case .apps: AppsPage(page: page, profileID: $profileID)
        case .general: GeneralPage()
        case .privacy: PrivacyPage()
        case .support: SupportPage()
        }
    }
}

/// Scurry's switch, its version and the pages about Scurry itself, along the bottom of every page.
struct Footer: View {
    @EnvironmentObject var model: AppModel
    @Binding var page: Page
    @ObservedObject var updates: UpdateChecker
    @Environment(\.uiScale) private var scale
    private var canPause: Bool { model.status == .active || model.status == .paused }

    var body: some View {
        let k = scale.layout
        HStack(spacing: 10 * k) {
            Toggle("Scurry", isOn: Binding(get: { !model.isPaused }, set: { on in withAnimation(.smooth) { model.isPaused = !on } }))
                .toggleStyle(.switch).labelsHidden().controlSize(.small).disabled(!canPause)
                .help(model.isPaused ? "Resume Scurry" : "Pause Scurry. Your mouse, keyboards and displays go back to how macOS has them.")
            Text(model.status.title).fontWeight(.semibold).contentTransition(.opacity).lineLimit(1).accessibilityHidden(canPause)
            VersionLabel(updates: updates).lineLimit(1).padding(.leading, 6 * k)
            Spacer(minLength: 8)
            HStack(spacing: 2 * k) {
                ForEach(Page.footer) { p in
                    Button { page = p } label: {
                        // As wide as its bold letters, so its neighbours stay where they are.
                        Text(p.rawValue).fontWeight(.semibold).hidden().overlay { Text(p.rawValue).fontWeight(page == p ? .semibold : .regular).fixedSize() }.foregroundStyle(page == p ? .ink : Color.secondaryText)
                            .padding(.horizontal, 12 * k).padding(.vertical, 6 * k)
                            .background(page == p ? Theme.raised : .clear, in: Capsule()).contentShape(Capsule())
                    }.buttonStyle(TileButtonStyle()).accessibilityAddTraits(page == p ? .isSelected : [])
                }
            }.padding(.trailing, -12 * k)
        }
        .face(.callout)
        .padding(.horizontal, (scale.isCompact ? 28 : 40) * k).frame(maxWidth: 940 * k).frame(maxWidth: .infinity).frame(height: 46 * k)
        .overlay(alignment: .top) { Rectangle().fill(Theme.line).frame(height: 1) }
        .background(Theme.panel)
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
            }.fixedSize().quiet().accessibilityLabel("Mouse")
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
                    }.fixedSize().quiet().accessibilityLabel("Settings for")
                }
                MousePicker()
            }
        }
    }
}
