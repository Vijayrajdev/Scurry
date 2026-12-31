import CryptoKit
import Foundation

/// What someone sends the owner to ask for approval. Contains a name and a device code, nothing else.
public struct ApprovalRequest: Codable, Equatable, Sendable {
    public var name: String
    public var device: String
    public init?(name: String, device: String) {
        let clean = name.components(separatedBy: .controlCharacters).joined(separator: " ").trimmingCharacters(in: .whitespaces)
        guard !clean.isEmpty, DeviceCode.isWellFormed(device) else { return nil }
        self.name = String(clean.prefix(60)); self.device = device
    }
}

/// Codes that survive being pasted into a chat or an email, surrounding words included.
public enum TextCode {
    static let request = "SCURRY-REQUEST:", approval = "SCURRY-APPROVAL:"

    public static func encode(_ r: ApprovalRequest) -> String {
        request + ((try? JSONEncoder().encode(r)) ?? Data()).base64EncodedString()
    }
    public static func encode(license: Data) -> String { approval + license.base64EncodedString() }

    public static func decodeRequest(_ text: String) -> ApprovalRequest? {
        guard let data = payload(request, in: text), let r = try? JSONDecoder().decode(ApprovalRequest.self, from: data) else { return nil }
        // Rebuilt through the checking initializer: the text came from someone else.
        return ApprovalRequest(name: r.name, device: r.device)
    }
    public static func decodeLicense(_ text: String) -> Data? { payload(approval, in: text) }

    private static func payload(_ prefix: String, in text: String) -> Data? {
        guard text.utf8.count < 65_536, let start = text.range(of: prefix)?.upperBound else { return nil }
        let code = text[start...].prefix { $0.isASCII && ($0.isLetter || $0.isNumber || "+/=".contains($0)) }
        return Data(base64Encoded: String(code))
    }
}

public struct ApprovalRecord: Codable, Equatable, Identifiable, Sendable {
    public var id: String { license.id }
    public var license: License
    public var code: String
}

/// The owner's private key and approval history, kept in a folder outside the repository.
public struct OwnerVault {
    public enum Problem: LocalizedError {
        case noKey, keyExists, badHistory
        public var errorDescription: String? {
            switch self {
            case .noKey: "The owner key was not found."
            case .keyExists: "A key already exists. Replacing it would invalidate every licence you issued."
            case .badHistory: "The approval history file is damaged, so nothing was approved."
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
        let record = ApprovalRecord(license: license, code: TextCode.encode(license: file))
        try PrivateFile.write(JSONEncoder.pretty.encode([record] + past), to: historyURL)
        return (record, file)
    }
}
