import AppKit
import ScurryCore
import SwiftUI

func copyText(_ s: String) {
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(s, forType: .string)
}

/// Copies text and confirms it for a moment.
struct CopyButton: View {
    var title: String, text: String, prominent = false
    @Local var copied = false
    var body: some View {
        Button(copied ? "Copied" : title, systemImage: copied ? "checkmark" : "doc.on.doc") {
            copyText(text)
            withAnimation(.smooth) { copied = true }
            Task { try? await Task.sleep(for: .seconds(2)); withAnimation(.smooth) { copied = false } }
        }.buttonStyle(PillButtonStyle(prominent: prominent))
    }
}

/// Shown only on a Mac that holds the owner's private key.
struct AdminPage: View {
    @EnvironmentObject var model: AppModel
    @Local var text = ""
    @Local var days = 365
    @Local var latest: ApprovalRecord? = nil
    @Local var history: [ApprovalRecord] = []
    @Local var problem: String? = nil

    var body: some View {
        let request = TextCode.decodeRequest(text)
        VStack(alignment: .leading, spacing: 16) {
            PageHeader(title: "Admin", subtitle: "Only you can see this page. It uses the private key on this Mac.")
            VStack(alignment: .leading, spacing: 12) {
                Text("Approve someone").font(.headline)
                HStack {
                    TextField("Paste the request code you were sent", text: $text).textFieldStyle(.roundedBorder)
                    Button("Paste") { text = NSPasteboard.general.string(forType: .string) ?? "" }
                }
                if let request {
                    HStack(spacing: 14) {
                        Image(systemName: "person.crop.circle.badge.questionmark").font(.system(size: 30)).foregroundStyle(Theme.accent)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(request.name).font(.title3.bold())
                            Text(request.device).font(.system(.caption, design: .monospaced)).foregroundStyle(Color.secondaryText)
                        }
                        Spacer()
                        Picker("For", selection: $days) {
                            Text("30 days").tag(30); Text("90 days").tag(90); Text("1 year").tag(365); Text("Forever").tag(0)
                        }.fixedSize()
                        Button("Approve", systemImage: "checkmark") { approve(request) }.buttonStyle(PillButtonStyle(prominent: true))
                    }.transition(.opacity)
                } else if !text.isEmpty {
                    Label("There is no valid request code in that text.", systemImage: "exclamationmark.triangle.fill").foregroundStyle(.yellow)
                }
                if let latest {
                    HStack {
                        Label("\(latest.license.name) is approved. Send back the approval code.", systemImage: "checkmark.seal.fill")
                        Spacer()
                        CopyButton(title: "Copy approval code", text: latest.code, prominent: true)
                    }.transition(.move(edge: .top).combined(with: .opacity))
                }
                if let problem { Label(problem, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.yellow) }
            }.card()

            Text("Approved Macs").font(.headline).padding(.top, 4)
            if history.isEmpty { Text("Nobody yet.").foregroundStyle(Color.secondaryText) }
            ForEach(history) { r in
                HStack(spacing: 14) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(r.license.name).font(.headline)
                        Text(status(r.license)).font(.caption).foregroundStyle(r.license.isCurrent(at: Date()) ? Color.secondaryText : .yellow)
                    }
                    Spacer()
                    CopyButton(title: "Copy code", text: r.code)
                    Button("Renew", systemImage: "arrow.clockwise") {
                        if let q = ApprovalRequest(name: r.license.name, device: r.license.device) { withAnimation(.smooth) { latest = nil; text = TextCode.encode(q) } }
                    }.buttonStyle(PillButtonStyle())
                }.card()
            }
            Text("An approval can't be withdrawn before it ends, so choose a short period if you're unsure.").font(.caption).foregroundStyle(Color.secondaryText)
        }
        .onAppear(perform: reload)
    }

    private func approve(_ request: ApprovalRequest) {
        do {
            let record = try OwnerVault().approve(request, days: days == 0 ? nil : days).record
            withAnimation(.spring(duration: 0.45, bounce: 0.25)) { latest = record; text = ""; problem = nil }
            reload()
        } catch { problem = error.localizedDescription }
    }
    private func reload() {
        do { let h = try OwnerVault().history(); withAnimation(.smooth) { history = h } } catch { problem = error.localizedDescription }
    }
    private func status(_ l: License) -> String {
        guard let e = l.expires else { return "Does not expire" }
        return (l.isCurrent(at: Date()) ? "Until " : "Expired ") + Date(timeIntervalSince1970: TimeInterval(e)).formatted(date: .abbreviated, time: .omitted)
    }
}

struct SupportPage: View {
    enum Kind: String, CaseIterable { case idea = "Idea", problem = "Problem", other = "Other" }
    @Environment(\.openURL) private var openURL
    @Local var kind = Kind.idea
    @Local var message = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            PageHeader(title: "Support", subtitle: "Share an idea, report a problem or say thanks.")
            VStack(alignment: .leading, spacing: 12) {
                Text("Send feedback").font(.headline)
                Picker("Type", selection: $kind) { ForEach(Kind.allCases, id: \.self) { Text($0.rawValue) } }.pickerStyle(.segmented).labelsHidden()
                TextEditor(text: $message).font(.body).scrollContentBackground(.hidden).padding(8).frame(height: 120)
                    .background(.black.opacity(0.22), in: RoundedRectangle(cornerRadius: 12)).accessibilityLabel("Your feedback")
                Text("Adds \(details). Nothing is sent until you post it yourself.").font(.caption).foregroundStyle(Color.secondaryText)
                HStack {
                    if let url = issueURL { Button("Continue on GitHub", systemImage: "arrow.up.right") { openURL(url) }.buttonStyle(PillButtonStyle(prominent: true)) }
                    CopyButton(title: "Copy feedback", text: "\(kind.rawValue): \(message)\n\n\(details)")
                }.disabled(message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }.card()
            HStack(spacing: 20) {
                CoinSpin {
                    Image(systemName: "cup.and.saucer.fill").font(.system(size: 38)).foregroundStyle(.white)
                        .frame(width: 88, height: 88).background(Theme.accent, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                }.accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 6) {
                    Text("Buy me a coffee").font(.system(size: 24, weight: .heavy, design: .rounded))
                    Text("Scurry is free. If it makes your day smoother, a coffee is a lovely way to say thanks.")
                        .foregroundStyle(Color.secondaryText).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                if let coffee = Links.coffee {
                    Button("Buy a coffee", systemImage: "heart.fill") { openURL(coffee) }.buttonStyle(PillButtonStyle(prominent: true))
                } else {
                    Text("Link coming soon").foregroundStyle(Color.secondaryText)
                }
            }.card()
        }
    }
    private var details: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "development"
        let os = ProcessInfo.processInfo.operatingSystemVersion
        return "Scurry \(v), macOS \(os.majorVersion).\(os.minorVersion)"
    }
    private var issueURL: URL? {
        // Long messages are cut so the address stays within what browsers and GitHub accept.
        Links.feedback?.appending(queryItems: [URLQueryItem(name: "title", value: "\(kind.rawValue): \(message.prefix(60))"),
                                               URLQueryItem(name: "body", value: "\(message.prefix(4000))\n\n\(details)")])
    }
}
