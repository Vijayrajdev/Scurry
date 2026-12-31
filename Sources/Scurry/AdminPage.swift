import AppKit
import CoreImage.CIFilterBuiltins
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
    @Environment(\.openURL) private var openURL
    @Local var contact = OwnerVault().contact
    @EnvironmentObject var model: AppModel
    @Local var text = ""
    @Local var days = 365
    @Local var latest: ApprovalRecord? = nil
    @Local var people: [ApprovedPerson] = []
    @Local var problem: String? = nil
    @Local var removing: ApprovedPerson? = nil
    @Local var isPublished = true
    @Local var isPublishing = false

    var body: some View {
        let request = TextCode.decodeRequest(text)
        PageStack {
            PageHeader(title: "Admin", subtitle: "Only you can see this page. It uses the private key on this Mac.")
            VStack(alignment: .leading, spacing: 16) {
                Text("Approve someone").face(.title3.bold())
                if request == nil { Text("Click the link in their email and their request appears here.").foregroundStyle(Color.secondaryText) }
                HStack(spacing: 12) {
                    InputField(prompt: "Or paste their message", text: $text, symbol: "number", isCode: true)
                    Button("Paste", systemImage: "doc.on.clipboard") { withAnimation(.smooth) { text = NSPasteboard.general.string(forType: .string) ?? "" } }
                        .buttonStyle(PillButtonStyle(prominent: request == nil))
                }
                if let request {
                    HStack(spacing: 14) {
                        Image(systemName: "person.crop.circle.badge.questionmark").face(.system(size: 30)).foregroundStyle(Theme.accent)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(request.name).face(.title3.bold())
                            Text(request.email ?? "No reply address").face(.callout).foregroundStyle(Color.secondaryText)
                            Text(request.device).face(.caption.mono()).foregroundStyle(Color.secondaryText)
                        }
                        Spacer()
                        durationPicker
                        Button(request.email == nil ? "Approve" : "Approve and email", systemImage: "checkmark") { approve(request) }.buttonStyle(PillButtonStyle(prominent: true))
                    }.transition(.opacity)
                } else if !text.isEmpty {
                    Label("There is no valid request in that text.", systemImage: "exclamationmark.triangle.fill").foregroundStyle(.yellow)
                }
                if let latest {
                    HStack {
                        Label("\(latest.license.name) is approved once they open your link.", systemImage: "checkmark.seal.fill")
                        Spacer()
                        reply(latest, prominent: true)
                    }.transition(.move(edge: .top).combined(with: .opacity))
                }
                if let problem { Label(problem, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.yellow).fixedSize(horizontal: false, vertical: true) }
            }.card().reveal(1)

            HStack {
                Text("People").face(.headline)
                Text("\(people.filter { !$0.isRemoved && $0.record.license.isCurrent(at: Date()) }.count) can use Scurry").foregroundStyle(Color.secondaryText)
                Spacer()
                if isPublishing { ProgressView().controlSize(.small); Text("Updating…").foregroundStyle(Color.secondaryText) }
                else if !isPublished {
                    Label("Your last change hasn't reached other Macs.", systemImage: "exclamationmark.triangle.fill").foregroundStyle(.yellow)
                    Button("Try again", systemImage: "arrow.clockwise") { publish() }.buttonStyle(PillButtonStyle(prominent: true))
                }
            }.padding(.top, 4)
            if people.isEmpty { Text("Nobody yet.").foregroundStyle(Color.secondaryText) }
            ForEach(people) { p in row(p) }
            Text("Someone you remove loses Scurry within about an hour if they're online, or after \(RemovalPolicy.offlineDays) days if they stay offline. Versions before 1.3 don't check, so ask people to update.")
                .face(.caption).foregroundStyle(Color.secondaryText).fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 12) {
                Text("Where requests are emailed").face(.title3.bold())
                InputField(prompt: "Your email address", text: $contact, symbol: "envelope.fill")
                    .onChange(of: contact) { _, new in OwnerVault().contact = new }
                Text("People see this address when they click Email request. It's added to the app the next time you build it, and is never in the source code.").face(.caption).foregroundStyle(Color.secondaryText)
            }.card().reveal(3)
        }
        .onAppear { reload(); takeRequest() }
        .onChange(of: model.openedRequest) { _, _ in takeRequest() }
        .confirmationDialog("Remove \(removing?.record.license.name ?? "")?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), presenting: removing) { p in
            Button("Remove", role: .destructive) { setRemoved(true, p) }
        } message: { _ in Text("Scurry will stop working on their Mac. You can allow them again at any time.") }
    }

    private func row(_ p: ApprovedPerson) -> some View {
        let l = p.record.license, isCurrent = l.isCurrent(at: Date()), isMine = l.device == model.deviceCode
        return HStack(spacing: 14) {
            Circle().fill(p.isRemoved || !isCurrent ? Color.white.opacity(0.3) : Theme.accent).frame(width: 10, height: 10).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(isMine ? "\(l.name) (this Mac)" : l.name).face(.headline)
                Text([p.isRemoved ? "Removed" : status(l), p.record.email].compactMap { $0 }.joined(separator: ", ")).face(.caption)
                    .foregroundStyle(isCurrent && !p.isRemoved ? Color.secondaryText : .yellow)
            }
            Spacer()
            if p.isRemoved {
                Button("Allow again", systemImage: "arrow.uturn.backward") { setRemoved(false, p) }.buttonStyle(PillButtonStyle())
            } else {
                if isCurrent { reply(p.record, prominent: false) }
                Button("Renew", systemImage: "arrow.clockwise") {
                    if let q = ApprovalRequest(name: l.name, device: l.device, email: p.record.email) { withAnimation(.smooth) { latest = nil; text = TextCode.encode(q) } }
                }.buttonStyle(PillButtonStyle())
                if isCurrent && !isMine { Button("Remove", systemImage: "person.fill.xmark") { removing = p }.buttonStyle(PillButtonStyle()) }
            }
        }.disabled(isPublishing).card().reveal(2)
    }

    @ViewBuilder private func reply(_ r: ApprovalRecord, prominent: Bool) -> some View {
        if prominent, let mail = mail(r) { Button("Email link", systemImage: "envelope.fill") { openURL(mail) }.buttonStyle(PillButtonStyle()) }
        if let link = r.link { CopyButton(title: "Copy link", text: link, prominent: prominent) }
    }
    private func mail(_ r: ApprovalRecord) -> URL? {
        guard let link = r.link else { return nil }
        return Links.email(to: r.email ?? "", subject: "Your Scurry approval", body: "Hi \(r.license.name),\n\nYour Mac is approved. Click this link on that Mac to finish:\n\(link)\n\nIf it doesn't open Scurry, copy this whole message. In Scurry, open Approval and click Paste approval.")
    }

    private var durationPicker: some View {
        Picker("Approve for", selection: $days) {
            Text("30 days").tag(30); Text("90 days").tag(90); Text("1 year").tag(365); Text("Forever").tag(0)
        }.fixedSize()
    }

    private func takeRequest() {
        guard let r = model.openedRequest else { return }
        model.openedRequest = nil
        withAnimation(.smooth) { text = r; latest = nil }
    }
    private func approve(_ request: ApprovalRequest) {
        do {
            let record = try OwnerVault().approve(request, days: days == 0 ? nil : days).record
            withAnimation(.spring(duration: 0.45, bounce: 0.25)) { latest = record; text = ""; problem = nil }
            reload()
            if record.email != nil, let mail = mail(record) { openURL(mail) }
        } catch { problem = error.localizedDescription }
    }
    private func setRemoved(_ removed: Bool, _ p: ApprovedPerson) {
        do { try OwnerVault().setRemoved(removed, licenses: p.licenseIDs); reload(); publish() } catch { problem = error.localizedDescription }
    }
    private func publish() {
        guard !isPublishing else { return }
        isPublishing = true; problem = nil
        Task {
            do { try await RemovalFeed.publish() } catch { problem = error.localizedDescription }
            isPublishing = false; reload()
        }
    }
    private func reload() {
        do {
            let v = OwnerVault(), removed = try v.removedIDs(), list = ApprovedPerson.list(try v.history(), removed: removed)
            let done = try v.removalsArePublished()
            withAnimation(.smooth) { people = list; isPublished = done }
        } catch { problem = error.localizedDescription }
    }
    private func status(_ l: License) -> String {
        guard let e = l.expires else { return "Approved, doesn't expire" }
        return (l.isCurrent(at: Date()) ? "Approved until " : "Expired ") + Date(timeIntervalSince1970: TimeInterval(e)).formatted(date: .abbreviated, time: .omitted)
    }
}

struct SupportPage: View {
    enum Kind: String, CaseIterable { case idea = "Idea", problem = "Problem", other = "Other" }
    @Environment(\.openURL) private var openURL
    @Local var kind = Kind.idea
    @Local var message = ""
    @Local var rupees = 99

    var body: some View {
        PageStack {
            PageHeader(title: "Support", subtitle: "Share an idea, report a problem or say thanks.")
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("Send feedback").face(.title3.bold())
                    Spacer()
                    Picker("Type", selection: $kind) { ForEach(Kind.allCases, id: \.self) { Text($0.rawValue) } }.pickerStyle(.segmented).labelsHidden().fixedSize()
                }
                NoteField(label: "Your feedback", text: $message, height: 110)
                HStack(spacing: 12) {
                    if let mail = Links.email(subject: "Scurry feedback: \(kind.rawValue)", body: "\(message.prefix(6000))\n\n\(details)") {
                        Button("Email feedback", systemImage: "envelope.fill") { openURL(mail) }.buttonStyle(PillButtonStyle(prominent: true))
                    }
                    CopyButton(title: "Copy feedback", text: "\(kind.rawValue): \(message)\n\n\(details)")
                    Spacer()
                    Text("Adds \(details)").face(.caption).foregroundStyle(Color.secondaryText)
                }.disabled(message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }.card().reveal(1)
            HStack(alignment: .center, spacing: 28) {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 12) {
                        CoinSpin { Image(systemName: "cup.and.saucer.fill").face(.system(size: 20, weight: .bold)).sized(width: 48, height: 48).background(Theme.accent, in: Circle()) }.accessibilityHidden(true)
                        Text("Buy me a coffee").face(.system(size: 26, weight: .heavy))
                    }
                    Text("Scurry is free. If it makes your day smoother, scan the code with any UPI app to say thanks.")
                        .foregroundStyle(Color.secondaryText).fixedSize(horizontal: false, vertical: true)
                    Picker("Amount", selection: $rupees) {
                        Text("₹49").tag(49); Text("₹99").tag(99); Text("₹199").tag(199); Text("Any").tag(0)
                    }.pickerStyle(.segmented).fixedSize()
                    HStack(spacing: 12) {
                        Text(Links.upi).face(.body.mono()).textSelection(.enabled)
                        CopyButton(title: "Copy UPI ID", text: Links.upi)
                    }
                }
                Spacer(minLength: 0)
                if let qr = qrCode(Links.upiPayment(rupees)) {
                    Image(nsImage: qr).interpolation(.none).resizable().sized(width: 168, height: 168).padding(12)
                        .background(.white, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                        .accessibilityLabel("UPI payment QR code for \(Links.upi)")
                }
            }.card().reveal(2)
        }
    }
    private var details: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "development"
        let os = ProcessInfo.processInfo.operatingSystemVersion
        return "Scurry \(v), macOS \(os.majorVersion).\(os.minorVersion)"
    }
}

/// Drawn on this Mac; nothing is looked up online.
func qrCode(_ text: String) -> NSImage? {
    let f = CIFilter.qrCodeGenerator()
    f.message = Data(text.utf8); f.correctionLevel = "M"
    guard let out = f.outputImage, let cg = CIContext().createCGImage(out, from: out.extent) else { return nil }
    return NSImage(cgImage: cg, size: out.extent.size)
}
