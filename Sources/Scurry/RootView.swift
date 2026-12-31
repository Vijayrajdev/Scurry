import ScurryCore
import SwiftUI

enum Page: String, CaseIterable, Identifiable {
    case home = "Home", buttons = "Buttons", scrolling = "Scrolling", apps = "Apps", approval = "Approval", admin = "Admin", support = "Support", author = "Author"
    var id: Self { self }
    var symbol: String {
        switch self {
        case .home: "house.fill"
        case .buttons: "computermouse.fill"
        case .scrolling: "scroll.fill"
        case .apps: "square.grid.2x2.fill"
        case .approval: "checkmark.seal.fill"
        case .admin: "key.fill"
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

    var body: some View {
        HStack(spacing: 0) {
            if !model.hidesSidebar { sidebar.transition(.move(edge: .leading).combined(with: .opacity)) }
            ScrollView {
                content.padding(.init(top: 44, leading: 12, bottom: 28, trailing: 28))
                    .frame(maxWidth: 820, alignment: .topLeading).frame(maxWidth: .infinity)
            }
            .id(page)
            .transition(reduceMotion ? .opacity : .opacity.combined(with: .offset(y: 14)))
        }
        .foregroundStyle(.white)
        .tint(Theme.accent)
        .background(backdrop)
        .ignoresSafeArea()
        .onChange(of: model.requestedPage) { _, p in if let p { page = p; model.requestedPage = nil } }
        .onAppear { if let p = model.requestedPage { page = p; model.requestedPage = nil } }
        .alert("Scurry", isPresented: Binding(get: { model.message != nil }, set: { if !$0 { model.message = nil } })) {
            Button("OK") {}
        } message: { Text(model.message ?? "") }
    }

    /// Static on purpose: nothing here redraws while you are not interacting.
    private var backdrop: some View {
        ZStack {
            Theme.base
            RadialGradient(colors: [Theme.accent.opacity(0.50), .clear], center: .topTrailing, startRadius: 0, endRadius: 560)
            RadialGradient(colors: [Theme.accent.opacity(0.30), .clear], center: .bottomLeading, startRadius: 0, endRadius: 460)
            RadialGradient(colors: [Theme.accent.opacity(0.20), .clear], center: .init(x: 0.95, y: 1.05), startRadius: 0, endRadius: 420)
        }
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 9) {
                Image(systemName: "computermouse.fill").font(.system(size: 16, weight: .bold)).foregroundStyle(.white)
                    .frame(width: 32, height: 32).background(Theme.accent, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                Text("Scurry").font(.system(size: 17, weight: .heavy, design: .rounded))
            }.padding(.leading, 8).padding(.bottom, 16)
            ForEach(Page.allCases.filter { $0 != .admin || model.isOwner }) { p in
                Button { withAnimation(reduceMotion ? nil : .spring(duration: 0.4, bounce: 0.28)) { page = p } } label: {
                    HStack(spacing: 10) { Image(systemName: p.symbol).frame(width: 20).foregroundStyle(page == p ? Theme.accent : .white); Text(p.rawValue) }
                        .font(.system(size: 14, weight: page == p ? .bold : .medium))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 12).padding(.vertical, 10)
                        .background {
                            if page == p {
                                Capsule().fill(Theme.surface.opacity(0.55)).overlay(Capsule().stroke(.white.opacity(0.22)))
                                    .matchedGeometryEffect(id: "pill", in: pill)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(page == p ? .isSelected : [])
            }
            Spacer()
            Label(model.status.title, systemImage: model.status.symbol).font(.caption)
                .foregroundStyle(Color.secondaryText).padding(.horizontal, 10)
        }
        .padding(.init(top: 44, leading: 10, bottom: 14, trailing: 10))
        .frame(width: 196)
        .glass(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .padding(10)
    }

    @ViewBuilder private var content: some View {
        switch page {
        case .home: HomePage(page: $page, selectedButton: $selectedButton)
        case .buttons: ButtonsPage(profileID: $profileID, selected: $selectedButton)
        case .scrolling: ScrollingPage(profileID: $profileID)
        case .apps: AppsPage(page: $page, profileID: $profileID)
        case .approval: ApprovalPage()
        case .admin: if model.isOwner { AdminPage() }
        case .support: SupportPage()
        case .author: AuthorPage()
        }
    }
}

struct ProfilePicker: View {
    @EnvironmentObject var model: AppModel
    @Binding var profileID: UUID?
    var body: some View {
        if !model.config.appProfiles.isEmpty {
            Picker("Settings for", selection: $profileID) {
                Text("All apps").tag(UUID?.none)
                ForEach(model.config.appProfiles) { Text($0.name).tag(UUID?.some($0.id)) }
            }.fixedSize()
        }
    }
}
