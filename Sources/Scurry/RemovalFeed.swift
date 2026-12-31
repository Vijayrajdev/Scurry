import Foundation
import ScurryCore

/// The signed list of approvals the owner has ended. This is Scurry's only use of the internet:
/// it downloads one public file and sends nothing about the person or their Mac.
enum RemovalFeed {
    private static let repo = "Vijayrajdev/Scurry", branch = "gh-pages", file = "removed.json"
    private static let url = URL(string: "https://raw.githubusercontent.com/\(repo)/\(branch)/\(file)")!
    private static let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.httpCookieStorage = nil; c.urlCache = nil; c.timeoutIntervalForRequest = 20; c.timeoutIntervalForResource = 40
        c.httpAdditionalHeaders = ["User-Agent": "Scurry"]
        return URLSession(configuration: c)
    }()

    static func download() async -> Data? {
        guard let (data, response) = try? await session.data(from: url), (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return data
    }

    // MARK: Owner only

    struct Failure: LocalizedError { var errorDescription: String? }

    /// Signs the current list and posts it with GitHub's own command line tool, which is already signed in on the owner's Mac.
    static func publish() async throws {
        try await Task.detached(priority: .userInitiated) {
            let vault = OwnerVault(), list = try vault.signedRemovals()
            let path = "repos/\(repo)/contents/\(file)"
            let sha = try gh(["api", "\(path)?ref=\(branch)", "--jq", ".sha"])
            _ = try gh(["api", "-X", "PUT", path, "-f", "message=Update the removed list", "-f", "branch=\(branch)", "-f", "sha=\(sha)",
                        "-f", "content=\(list.data.base64EncodedString())",
                        // A public address, so GitHub doesn't fill in a personal one.
                        "-f", "committer[name]=Scurry", "-f", "committer[email]=87898460+Vijayrajdev@users.noreply.github.com"])
            try vault.markPublished(issued: list.issued)
        }.value
    }
    private static func gh(_ arguments: [String]) throws -> String {
        guard let tool = ["/opt/homebrew/bin/gh", "/usr/local/bin/gh"].first(where: FileManager.default.isExecutableFile(atPath:)) else {
            throw Failure(errorDescription: "GitHub's command line tool (gh) isn't installed on this Mac.")
        }
        let p = Process(), out = Pipe(), err = Pipe()
        p.executableURL = URL(fileURLWithPath: tool); p.arguments = arguments
        p.standardOutput = out; p.standardError = err; p.standardInput = FileHandle.nullDevice
        p.environment = ProcessInfo.processInfo.environment.merging(["GH_PROMPT_DISABLED": "1", "NO_COLOR": "1"]) { $1 }
        try p.run()
        let text = String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        let problem = String(decoding: err.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        p.waitUntilExit()
        guard p.terminationStatus == 0 else { throw Failure(errorDescription: "GitHub didn't accept the change: \(problem.trimmingCharacters(in: .whitespacesAndNewlines).prefix(200))") }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
