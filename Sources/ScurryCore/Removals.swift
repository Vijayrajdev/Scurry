import CryptoKit
import Foundation

/// Approvals the owner has ended early. The published copy is public, so it holds licence IDs, which are
/// random, and never names or device codes.
public struct RemovalList: Codable, Equatable, Sendable {
    /// Seconds since 1970, always rising, so an old copy can't replace a newer one.
    public var issued: Int
    public var ids: Set<String>
    public init(issued: Int, ids: Set<String>) { self.issued = issued; self.ids = ids }

    private static let context = Data("Scurry-Removals-v1\n".utf8)

    public func signed(with key: Curve25519.Signing.PrivateKey) throws -> Data {
        let payload = try JSONEncoder().encode(self)
        return try JSONEncoder().encode(LicenseCodec.Envelope(payload: payload, signature: key.signature(for: Self.context + payload)))
    }
    /// nil unless the owner signed it.
    public static func verified(_ data: Data, publicKey: String) -> RemovalList? {
        guard data.count < 1_000_000, let env = try? JSONDecoder().decode(LicenseCodec.Envelope.self, from: data),
              let raw = Data(base64Encoded: publicKey), let key = try? Curve25519.Signing.PublicKey(rawRepresentation: raw),
              key.isValidSignature(env.signature, for: context + env.payload) else { return nil }
        return try? JSONDecoder().decode(RemovalList.self, from: env.payload)
    }
}

/// Decides whether an approval still stands, from the newest list seen and when it was last checked.
public enum RemovalPolicy {
    /// How long Scurry keeps working without reaching the list. Without a limit, blocking the check would undo a removal.
    public static let offlineDays = 14
    public static func problem(for license: License, list: RemovalList?, lastCheck: Date, now: Date) -> LicenseError? {
        if let list, list.ids.contains(license.id) { return .removed }
        return abs(now.timeIntervalSince(lastCheck)) > Double(offlineDays) * 86_400 ? .needsCheck : nil
    }
}

/// Everyone approved on one Mac, however many times the approval was renewed.
public struct ApprovedPerson: Identifiable, Equatable, Sendable {
    public var id: String { record.license.device }
    /// The newest approval.
    public var record: ApprovalRecord
    public var licenseIDs: [String]
    public var isRemoved: Bool

    public static func list(_ history: [ApprovalRecord], removed: Set<String>) -> [ApprovedPerson] {
        var order: [String] = [], groups: [String: [ApprovalRecord]] = [:]
        for r in history { if groups[r.license.device] == nil { order.append(r.license.device) }; groups[r.license.device, default: []].append(r) }
        return order.map { d in
            let all = groups[d]!, newest = all.max { $0.license.issued < $1.license.issued }!
            return ApprovedPerson(record: newest, licenseIDs: all.map(\.id), isRemoved: removed.contains(newest.id))
        }
    }
}
