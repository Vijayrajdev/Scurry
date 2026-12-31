import Foundation
import ScurryCore

// Owner-only tool. The private key stays in ~/.scurry-keys and is never printed.
let vault = OwnerVault()

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8)); exit(1)
}
func option(_ name: String) -> String? {
    let a = CommandLine.arguments
    guard let i = a.firstIndex(of: name), i + 1 < a.count else { return nil }
    return a[i + 1]
}

do {
    switch CommandLine.arguments.dropFirst().first {
    case "keygen":
        try vault.createKey()
        try vault.createMailboxKey()
    case "mailbox-keygen":
        try vault.createMailboxKey()
    case "mailbox-key":
        print(try vault.mailboxPublicKey())
    case "public-key":
        print(try vault.publicKey())
    case "device":
        print(DeviceCode.current() ?? "unavailable")
    case "issue":
        guard let name = option("--name"), let device = option("--device")?.uppercased(), let out = option("--out")
        else { fail("Usage: scurry-license issue --name NAME --device CODE --out FILE [--days 365 | --forever]") }
        guard let request = ApprovalRequest(name: name, device: device) else { fail("That name or device code is not valid. Copy the code from the app's Approval page.") }
        var days: Int?
        if !CommandLine.arguments.contains("--forever") {
            guard let n = Int(option("--days") ?? "365"), (1...3650).contains(n) else { fail("--days must be between 1 and 3650") }
            days = n
        }
        if FileManager.default.fileExists(atPath: out) { fail("\(out) already exists.") }
        try vault.approve(request, days: days).file.write(to: URL(fileURLWithPath: out), options: .atomic)
        print("Licence for \(request.name) written to \(out)" + (days.map { ", valid for \($0) days" } ?? ", never expires"))
    default:
        print("Usage: scurry-license keygen | mailbox-keygen | public-key | mailbox-key | device | issue --name NAME --device CODE --out FILE [--days N | --forever]")
    }
} catch { fail("Error: \(error.localizedDescription)") }
