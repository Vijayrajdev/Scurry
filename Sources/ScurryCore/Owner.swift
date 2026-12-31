import CryptoKit
import Foundation

/// What someone sends the owner to ask for approval: a name, a device code and, if they like, an address for the reply.
public struct ApprovalRequest: Codable, Equatable, Sendable {
    public var name: String
    public var device: String
    public var email: String?
    public init?(name: String, device: String, email: String? = nil) {
        let clean = name.components(separatedBy: .controlCharacters).joined(separator: " ").trimmingCharacters(in: .whitespaces)
        guard !clean.isEmpty, DeviceCode.isWellFormed(device) else { return nil }
        self.name = String(clean.prefix(60)); self.device = device
        self.email = email.map { $0.trimmingCharacters(in: .whitespaces) }.flatMap { Self.isEmail($0) ? $0 : nil }
    }
    public static func isEmail(_ s: String) -> Bool {
        s.range(of: "^[A-Za-z0-9._%+'-]{1,64}@[A-Za-z0-9-]{1,63}([.][A-Za-z0-9-]{1,63}){1,6}$", options: .regularExpression) != nil
    }
}

/// Codes and links that survive being pasted into a chat or an email, surrounding words included.
public enum TextCode {
    static let request = "SCURRY-REQUEST:", approval = "SCURRY-APPROVAL:"

    public static func encode(_ r: ApprovalRequest) -> String {
        request + ((try? JSONEncoder().encode(r)) ?? Data()).base64EncodedString()
    }
    public static func encode(license: Data) -> String { approval + license.base64EncodedString() }

    /// A web page that hands the code to Scurry. Browsers never send the part after # to the website.
    static let page = "https://vijayrajdev.github.io/Scurry/"
    public static func link(_ r: ApprovalRequest) -> String { page + "#request=" + urlSafe((try? JSONEncoder().encode(r)) ?? Data()) }
    public static func link(license: Data) -> String { page + "#approval=" + urlSafe(license) }
    private static func urlSafe(_ d: Data) -> String {
        d.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }

    public static func decodeRequest(_ text: String) -> ApprovalRequest? {
        guard let data = payload([request, "#request=", "scurry://request/"], in: text), let r = try? JSONDecoder().decode(ApprovalRequest.self, from: data) else { return nil }
        // Rebuilt through the checking initializer: the text came from someone else.
        return ApprovalRequest(name: r.name, device: r.device, email: r.email)
    }
    public static func decodeLicense(_ text: String) -> Data? { payload([approval, "#approval=", "scurry://approval/"], in: text) }

    private static func payload(_ prefixes: [String], in text: String) -> Data? {
        guard text.utf8.count < 65_536, let start = prefixes.lazy.compactMap({ text.range(of: $0)?.upperBound }).first else { return nil }
        var code = text[start...].prefix { $0.isASCII && ($0.isLetter || $0.isNumber || "+/-_".contains($0)) }
            .replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        code += String(repeating: "=", count: (4 - code.count % 4) % 4)
        return Data(base64Encoded: code)
    }
}

public struct ApprovalRecord: Codable, Equatable, Identifiable, Sendable {
    public var id: String { license.id }
    public var license: License
    public var code: String
    /// Where to send the reply. Kept only on the owner's Mac.
    public var email: String?
    /// Opens Scurry on the approved Mac.
    public var link: String? { TextCode.decodeLicense(code).map(TextCode.link(license:)) }
}

/// The owner's private key and approval history, kept in a folder outside the repository.
public struct OwnerVault {
    public enum Problem: LocalizedError {
        case noKey, keyExists, badHistory, badRemovals
        public var errorDescription: String? {
            switch self {
            case .noKey: "The owner key was not found."
            case .keyExists: "A key already exists. Replacing it would invalidate every licence you issued."
            case .badHistory: "The approval history file is damaged, so nothing was approved."
            case .badRemovals: "The list of removed people is damaged, so nothing was changed."
            }
        }
    }
    let folder: URL
    var keyURL: URL { folder.appendingPathComponent("license.key") }
    var historyURL: URL { folder.appendingPathComponent("approvals.json") }
    public init(folder: URL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".scurry-keys")) { self.folder = folder }

    /// Where approval requests are emailed. Builds include it; it stays out of the repository.
    public var contact: String {
        get { (try? String(contentsOf: folder.appendingPathComponent("contact.txt"), encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "" }
        nonmutating set { try? PrivateFile.write(Data(newValue.trimmingCharacters(in: .whitespacesAndNewlines).utf8), to: folder.appendingPathComponent("contact.txt")) }
    }

    func key() throws -> Curve25519.Signing.PrivateKey {
        guard let raw = try? Data(contentsOf: keyURL), let k = try? Curve25519.Signing.PrivateKey(rawRepresentation: raw) else { throw Problem.noKey }
        return k
    }
    public func createKey() throws {
        if FileManager.default.fileExists(atPath: keyURL.path) { throw Problem.keyExists }
        try PrivateFile.write(Curve25519.Signing.PrivateKey().rawRepresentation, to: keyURL)
    }
    public func publicKey() throws -> String { try key().publicKey.rawRepresentation.base64EncodedString() }

    public func history() throws -> [ApprovalRecord] {
        guard let data = try? Data(contentsOf: historyURL) else { return [] }
        guard let list = try? JSONDecoder().decode([ApprovalRecord].self, from: data) else { throw Problem.badHistory }
        return list
    }

    /// days == nil means it never expires.
    @discardableResult
    public func approve(_ request: ApprovalRequest, days: Int?, now: Date = Date()) throws -> (record: ApprovalRecord, file: Data) {
        let past = try history()
        let license = License(name: request.name, device: request.device, issued: now, expires: days.map { now.addingTimeInterval(Double($0) * 86_400) })
        let file = try LicenseCodec.sign(license, with: key())
        let record = ApprovalRecord(license: license, code: TextCode.encode(license: file), email: request.email)
        try PrivateFile.write(JSONEncoder.pretty.encode([record] + past), to: historyURL)
        return (record, file)
    }

    // MARK: Ending approvals early

    struct Removals: Codable { var issued = 0, ids: Set<String> = [], isPublished = false }
    var removalsURL: URL { folder.appendingPathComponent("removed.json") }
    func removals() throws -> Removals {
        guard let data = try? Data(contentsOf: removalsURL) else { return Removals(isPublished: true) }
        guard let r = try? JSONDecoder().decode(Removals.self, from: data) else { throw Problem.badRemovals }
        return r
    }
    public func removedIDs() throws -> Set<String> { try removals().ids }
    /// False while the newest change is only on this Mac.
    public func removalsArePublished() throws -> Bool { try removals().isPublished }

    public func setRemoved(_ removed: Bool, licenses: [String]) throws {
        var r = try removals()
        if removed { r.ids.formUnion(licenses) } else { r.ids.subtract(licenses) }
        r.issued += 1; r.isPublished = false
        try PrivateFile.write(JSONEncoder.pretty.encode(r), to: removalsURL)
    }
    /// The signed list to publish. Its number always rises, even if the clock was set back.
    public func signedRemovals(now: Date = Date()) throws -> (data: Data, issued: Int) {
        var r = try removals()
        r.issued = max(Int(now.timeIntervalSince1970), r.issued + 1)
        r.isPublished = false
        try PrivateFile.write(JSONEncoder.pretty.encode(r), to: removalsURL)
        return (try RemovalList(issued: r.issued, ids: r.ids).signed(with: key()), r.issued)
    }
    /// Ignored if something changed while the list was on its way.
    public func markPublished(issued: Int) throws {
        var r = try removals()
        guard r.issued == issued, !r.isPublished else { return }
        r.isPublished = true
        try PrivateFile.write(JSONEncoder.pretty.encode(r), to: removalsURL)
    }
}
