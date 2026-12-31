import Foundation
import ScurryCore

/// The only networking in Scurry. Used when someone sends an approval request, while that
/// request is waiting, and by the owner's Admin page. Nothing else ever connects.
struct Mailbox: Sendable {
    enum Failure: LocalizedError {
        case tooMany, full, refused, unavailable
        var errorDescription: String? {
            switch self {
            case .tooMany: "Too many tries. Wait an hour, then try again."
            case .full: "The admin's mailbox is full. Try again later."
            case .refused: "The mailbox didn't accept that. Check that your Mac's clock is right."
            case .unavailable: "The mailbox can't be reached. Check your connection and try again."
            }
        }
    }
    let url: URL
    private static let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.httpShouldSetCookies = false; c.urlCache = nil; c.timeoutIntervalForRequest = 15
        return URLSession(configuration: c)
    }()

    private struct Message: Encodable { var type: String; var id: String?; var blob: String? }
    private struct Answer: Decodable { var blob: String? }
    private struct Inbox: Decodable { struct Item: Decodable { var id: String; var blob: String }; var requests: [Item] }

    func send(id: String, blob: String) async throws { _ = try await post(Message(type: "request", id: id, blob: blob)) }

    /// The sealed answer, or nil while the owner has not decided.
    func check(id: String) async throws -> String? {
        try JSONDecoder().decode(Answer.self, from: await post(Message(type: "check", id: id))).blob
    }
    func inbox(_ vault: OwnerVault) async throws -> [IncomingRequest] {
        try JSONDecoder().decode(Inbox.self, from: await post(Message(type: "list"), as: vault)).requests.compactMap { vault.open(id: $0.id, blob: $0.blob) }
    }
    /// A nil blob removes the request without an answer.
    func answer(id: String, blob: String?, as vault: OwnerVault) async throws {
        let body = try JSONSerialization.data(withJSONObject: ["type": "answer", "id": id, "blob": blob as Any? ?? NSNull()])
        _ = try await post(body, as: vault)
    }

    private func post(_ message: Message, as vault: OwnerVault? = nil) async throws -> Data { try await post(JSONEncoder().encode(message), as: vault) }
    private func post(_ body: Data, as vault: OwnerVault?) async throws -> Data {
        var r = URLRequest(url: url)
        r.httpMethod = "POST"; r.httpBody = body
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let vault {
            let time = Int(Date().timeIntervalSince1970)
            r.setValue(String(time), forHTTPHeaderField: "x-scurry-time")
            r.setValue(try vault.signature(for: body, time: time), forHTTPHeaderField: "x-scurry-signature")
        }
        guard let (data, response) = try? await Self.session.data(for: r), let status = (response as? HTTPURLResponse)?.statusCode else { throw Failure.unavailable }
        switch status {
        case 200: return data
        case 429: throw Failure.tooMany
        case 503: throw Failure.full
        case 400, 403, 409, 413: throw Failure.refused
        default: throw Failure.unavailable
        }
    }
}
