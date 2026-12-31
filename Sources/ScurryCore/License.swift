import CryptoKit
import Foundation
import IOKit

public struct License: Codable, Equatable, Sendable {
    public var id: String
    public var name: String
    public var device: String
    public var issued: Int
    /// nil = never expires.
    public var expires: Int?
    public init(id: String = UUID().uuidString, name: String, device: String, issued: Date, expires: Date?) {
        self.id = id; self.name = name; self.device = device
        self.issued = Int(issued.timeIntervalSince1970)
        self.expires = expires.map { Int($0.timeIntervalSince1970) }
    }
    public func isCurrent(at now: Date) -> Bool {
        let t = Int(now.timeIntervalSince1970)
        // One day of slack for clocks that run slightly behind.
        return t >= issued - 86_400 && expires.map { t < $0 } ?? true
    }
}

public enum LicenseError: Error, Equatable, Sendable {
    case unreadable, badSignature, wrongDevice, expired
    /// The owner ended it early, or that couldn't be checked for too long.
    case removed, needsCheck
}

/// Offline approval: an Ed25519 signature over a licence that names one Mac.
public enum LicenseCodec {
    struct Envelope: Codable { var payload: Data; var signature: Data }
    private static let context = Data("Scurry-License-v1\n".utf8)

    public static func sign(_ license: License, with key: Curve25519.Signing.PrivateKey) throws -> Data {
        // Compact, because it travels inside a link.
        let payload = try JSONEncoder().encode(license)
        return try JSONEncoder().encode(Envelope(payload: payload, signature: key.signature(for: context + payload)))
    }

    public static func verify(_ data: Data, publicKey: String, device: String, now: Date) -> Result<License, LicenseError> {
        guard data.count < 16_384, let env = try? JSONDecoder().decode(Envelope.self, from: data) else { return .failure(.unreadable) }
        guard let raw = Data(base64Encoded: publicKey),
              let key = try? Curve25519.Signing.PublicKey(rawRepresentation: raw),
              key.isValidSignature(env.signature, for: context + env.payload) else { return .failure(.badSignature) }
        guard let license = try? JSONDecoder().decode(License.self, from: env.payload) else { return .failure(.unreadable) }
        guard license.device == device else { return .failure(.wrongDevice) }
        guard license.isCurrent(at: now) else { return .failure(.expired) }
        return .success(license)
    }
}

public enum DeviceCode {
    /// A one-way code for this Mac. The hardware UUID itself is never shown or stored.
    public static func current() -> String? {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPlatformExpertDevice"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        let uuid = IORegistryEntryCreateCFProperty(service, "IOPlatformUUID" as CFString, kCFAllocatorDefault, 0)?
            .takeRetainedValue() as? String
        return uuid.map(make)
    }

    public static func make(from uuid: String) -> String {
        let hex = SHA256.hash(data: Data("Scurry-device-v1:\(uuid)".utf8)).prefix(16).map { String(format: "%02X", $0) }
        return stride(from: 0, to: 16, by: 2).map { hex[$0] + hex[$0 + 1] }.joined(separator: "-")
    }

    public static func isWellFormed(_ s: String) -> Bool {
        s.range(of: "^([0-9A-F]{4}-){7}[0-9A-F]{4}$", options: .regularExpression) != nil
    }
}
