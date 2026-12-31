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
    @Local var history: [ApprovalRecord] = []
    @Local var problem: String? = nil

    var body: some View {
        let request = TextCode.decodeRequest(text)
        PageStack {
            PageHeader(title: "Admin", subtitle: "Only you can see this page. It uses the private key on this Mac.")
            VStack(alignment: .leading, spacing: 16) {
                Text("Approve someone").face(.title3.bold())
                HStack(spacing: 12) {
                    InputField(prompt: "Request code you were sent", text: $text, symbol: "number", isCode: true)
                    Button("Paste", systemImage: "doc.on.clipboard") { withAnimation(.smooth) { text = NSPasteboard.general.string(forType: .string) ?? "" } }
                        .buttonStyle(PillButtonStyle(prominent: request == nil))
                }
                if let request {
                    HStack(spacing: 14) {
                        Image(systemName: "person.crop.circle.badge.questionmark").face(.system(size: 30)).foregroundStyle(Theme.accent)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(request.name).face(.title3.bold())
                            Text(request.device).face(.caption.mono()).foregroundStyle(Color.secondaryText)
                        }
                        Spacer()
                        durationPicker
                        Button("Approve", systemImage: "checkmark") { approve(request) }.buttonStyle(PillButtonStyle(prominent: true))
                    }.transition(.opacity)
                } else if !text.isEmpty {
                    Label("There is no valid request code in that text.", systemImage: "exclamationmark.triangle.fill").foregroundStyle(.yellow)
                }
                if let latest {
                    HStack {
                        Label("\(latest.license.name) is approved. Send back the approval code.", systemImage: "checkmark.seal.fill")
                        Spacer()
                        if let mail = Links.email(to: "", subject: "Your Scurry approval", body: "Hi \(latest.license.name),\n\nYour Mac is approved. In Scurry, open Approval, copy the code below and click Paste approval code.\n\n\(latest.code)") {
                            Button("Email code", systemImage: "envelope.fill") { openURL(mail) }.buttonStyle(PillButtonStyle())
                        }
                        CopyButton(title: "Copy approval code", text: latest.code, prominent: true)
                    }.transition(.move(edge: .top).combined(with: .opacity))
                }
                if let problem { Label(problem, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.yellow) }
            }.card().reveal(1)

            Text("Approved Macs").face(.headline).padding(.top, 4)
            if history.isEmpty { Text("Nobody yet.").foregroundStyle(Color.secondaryText) }
            ForEach(history) { r in
                HStack(spacing: 14) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(r.license.name).face(.headline)
                        Text(status(r.license)).face(.caption).foregroundStyle(r.license.isCurrent(at: Date()) ? Color.secondaryText : .yellow)
                    }
                    Spacer()
                    CopyButton(title: "Copy code", text: r.code)
                    Button("Renew", systemImage: "arrow.clockwise") {
                        if let q = ApprovalRequest(name: r.license.name, device: r.license.device) { withAnimation(.smooth) { latest = nil; text = TextCode.encode(q) } }
                    }.buttonStyle(PillButtonStyle())
                }.card().reveal(2)
            }
            VStack(alignment: .leading, spacing: 12) {
                Text("Where requests are emailed").face(.title3.bold())
                InputField(prompt: "Your email address", text: $contact, symbol: "envelope.fill")
                    .onChange(of: contact) { _, new in OwnerVault().contact = new }
                Text("People see this address when they click Email request. It's added to the app the next time you build it, and is never in the source code.").face(.caption).foregroundStyle(Color.secondaryText)
            }.card().reveal(3)
            Text("An approval can't be withdrawn before it ends, so choose a short period if you're unsure.").face(.caption).foregroundStyle(Color.secondaryText)
        }
        .onAppear(perform: reload)
    }

    private var durationPicker: some View {
        Picker("Approve for", selection: $days) {
            Text("30 days").tag(30); Text("90 days").tag(90); Text("1 year").tag(365); Text("Forever").tag(0)
        }.fixedSize()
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
