import CryptoKit
import Foundation

/// End-to-end encryption between someone asking for approval and the owner (HPKE).
/// The mailbox in between only ever holds the sealed form.
public enum Sealed {
    private static let suite = HPKE.Ciphersuite.Curve25519_SHA256_ChachaPoly
    struct Box: Codable { var key: Data; var text: Data }
    struct Request: Codable { var request: ApprovalRequest; var replyKey: Data }

    static func seal(_ data: Data, to publicKey: Data, purpose: String) throws -> String {
        var sender = try HPKE.Sender(recipientKey: Curve25519.KeyAgreement.PublicKey(rawRepresentation: publicKey), ciphersuite: suite, info: Data(purpose.utf8))
        let text = try sender.seal(data)
        return try JSONEncoder().encode(Box(key: sender.encapsulatedKey, text: text)).base64EncodedString()
    }
    static func open(_ blob: String, with key: Curve25519.KeyAgreement.PrivateKey, purpose: String) throws -> Data {
        guard let raw = Data(base64Encoded: blob) else { throw CocoaError(.coderInvalidValue) }
        let box = try JSONDecoder().decode(Box.self, from: raw)
        var recipient = try HPKE.Recipient(privateKey: key, ciphersuite: suite, info: Data(purpose.utf8), encapsulatedKey: box.key)
        return try recipient.open(box.text)
    }
    static let toOwner = "Scurry-request-v1", toRequester = "Scurry-answer-v1"
}

/// A request that has been sent and is waiting for an answer. Saved so it survives a restart.
public struct PendingRequest: Codable, Equatable, Sendable {
    /// Random, so nobody else can ask for this answer.
    public var id: String
    public var sent: Date
    var replyKey: Data

    public static func make(_ request: ApprovalRequest, ownerKey: String, now: Date = Date()) throws -> (pending: PendingRequest, blob: String) {
        guard let owner = Data(base64Encoded: ownerKey) else { throw CocoaError(.coderInvalidValue) }
        let key = Curve25519.KeyAgreement.PrivateKey()
        let id = SymmetricKey(size: .bits128).withUnsafeBytes { $0.map { String(format: "%02x", $0) }.joined() }
        let body = try JSONEncoder().encode(Sealed.Request(request: request, replyKey: key.publicKey.rawRepresentation))
        return (PendingRequest(id: id, sent: now, replyKey: key.rawRepresentation), try Sealed.seal(body, to: owner, purpose: Sealed.toOwner))
    }
    /// The licence file inside an answer.
    public func open(_ blob: String) throws -> Data {
        try Sealed.open(blob, with: .init(rawRepresentation: replyKey), purpose: Sealed.toRequester)
    }
}

/// A request as the owner sees it.
public struct IncomingRequest: Identifiable, Equatable, Sendable {
    public var id: String
    public var request: ApprovalRequest
    var replyKey: Data
    public func seal(license: Data) throws -> String { try Sealed.seal(license, to: replyKey, purpose: Sealed.toRequester) }
}

extension OwnerVault {
    var mailboxKeyURL: URL { folder.appendingPathComponent("mailbox.key") }
    private func mailboxKey() throws -> Curve25519.KeyAgreement.PrivateKey {
        guard let raw = try? Data(contentsOf: mailboxKeyURL), let k = try? Curve25519.KeyAgreement.PrivateKey(rawRepresentation: raw) else { throw Problem.noKey }
        return k
    }
    public func createMailboxKey() throws {
        if FileManager.default.fileExists(atPath: mailboxKeyURL.path) { throw Problem.keyExists }
        try PrivateFile.write(Curve25519.KeyAgreement.PrivateKey().rawRepresentation, to: mailboxKeyURL)
    }
    public func mailboxPublicKey() throws -> String { try mailboxKey().publicKey.rawRepresentation.base64EncodedString() }

    /// nil if the message was not made for this owner or holds an invalid request.
    public func open(id: String, blob: String) -> IncomingRequest? {
        guard let key = try? mailboxKey(), let data = try? Sealed.open(blob, with: key, purpose: Sealed.toOwner),
              let body = try? JSONDecoder().decode(Sealed.Request.self, from: data),
              let request = ApprovalRequest(name: body.request.name, device: body.request.device) else { return nil }
        return IncomingRequest(id: id, request: request, replyKey: body.replyKey)
    }

    /// Proves to the mailbox that a call comes from the owner.
    public func signature(for body: Data, time: Int) throws -> String {
        let hash = SHA256.hash(data: body).map { String(format: "%02x", $0) }.joined()
        return try key().signature(for: Data("Scurry-mailbox-v1\n\(time)\n\(hash)".utf8)).base64EncodedString()
    }
}
