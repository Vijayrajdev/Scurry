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

struct SupportPage: View {
    enum Kind: String, CaseIterable { case idea = "Idea", problem = "Problem", other = "Other" }
    @Environment(\.openURL) private var openURL
    @Local var kind = Kind.idea
    @Local var message = ""
    @Local var rupees = 99
    @Local var confirmsRemoval = false
    @EnvironmentObject var model: AppModel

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
                    Spacer(minLength: 0)
                    Text("Adds \(details)").face(.caption).foregroundStyle(Color.secondaryText)
                }.disabled(message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }.card().reveal(1)
            Beside(alignment: .center, spacing: 24) {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 12) {
                        CoinSpin { Image(systemName: "cup.and.saucer.fill").face(.system(size: 20, weight: .bold)).sized(width: 48, height: 48).background(Theme.accent, in: Circle()) }.accessibilityHidden(true)
                        Text("Buy me a coffee").face(.system(size: 26, weight: .heavy))
                    }
                    Text("Scurry is free. If it makes your day smoother, scan the code with any UPI app to say thanks.")
                        .foregroundStyle(Color.secondaryText).fixedSize(horizontal: false, vertical: true)
                    Picker("Amount", selection: $rupees) {
                        Text("₹49").tag(49); Text("₹99").tag(99); Text("₹199").tag(199); Text("Any").tag(0)
                    }.pickerStyle(.segmented).fixedSize().accessibilityLabel("Amount")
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
            VersionCard(updates: model.updates).reveal(3)
            BackupCard().reveal(3)
            Beside(alignment: .center, spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Start again, or say goodbye").face(.title3.bold())
                    Text("See the setup guide again, or clear what Scurry has saved before you delete the app.").foregroundStyle(Color.secondaryText).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                HStack(spacing: 12) {
                Button("Setup guide", systemImage: "sparkles") { withAnimation(.smooth) { model.showsGuide = true } }.buttonStyle(PillButtonStyle())
                Button("Remove Scurry's data…", systemImage: "trash") { confirmsRemoval = true }.buttonStyle(PillButtonStyle())
                }
            }.card().reveal(3)
        }
        .alert("Remove Scurry's data?", isPresented: $confirmsRemoval) {
            Button("Remove and Quit", role: .destructive) { model.removeData() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This deletes your settings, gestures and macros, and stops Scurry opening at login. You can't undo it.\n\nScurry then quits and shows itself in Finder, so you can drag it to the Trash. If it's still listed in Accessibility settings, remove it there with the − button.")
        }
    }
    private var details: String {
        let os = ProcessInfo.processInfo.operatingSystemVersion
        return "Scurry \(UpdateChecker.current), macOS \(os.majorVersion).\(os.minorVersion)"
    }
}

/// Drawn on this Mac; nothing is looked up online.
func qrCode(_ text: String) -> NSImage? {
    let f = CIFilter.qrCodeGenerator()
    f.message = Data(text.utf8); f.correctionLevel = "M"
    guard let out = f.outputImage, let cg = CIContext().createCGImage(out, from: out.extent) else { return nil }
    return NSImage(cgImage: cg, size: out.extent.size)
}
