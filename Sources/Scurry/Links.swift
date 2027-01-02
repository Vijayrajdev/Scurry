import ScurryCore
import Foundation

/// Addresses and contact details used by the app.
enum Links {
    static let copyright = "© 2026 Vijay Raj. MIT licence."
    static let website = URL(string: "https://vijayraj.vercel.app")!
    static let github = URL(string: "https://github.com/Vijayrajdev")!
    static let linkedIn = URL(string: "https://www.linkedin.com/in/vijay-raj-02/")!
    /// Where people get Scurry. Fixed here, so nothing that comes from the internet can choose where a button leads.
    static let download = URL(string: "https://github.com/Vijayrajdev/Scurry/releases/latest")!
    static let latestVersion = URL(string: "https://api.github.com/repos/Vijayrajdev/Scurry/releases/latest")!
    /// For feedback. Added at build time, so it is never in the source.
    /// Without it, emails open with the recipient left blank.
    static var contact: String? { (Bundle.main.object(forInfoDictionaryKey: "ScurryAdminContact") as? String).flatMap { $0.contains("@") ? $0 : nil } }
    /// Coffee money, by UPI. The same ID QueryForge uses.
    static let upi = "9150199456@yescred"

    static func email(to: String? = contact, subject: String, body: String) -> URL? {
        var c = URLComponents(); c.scheme = "mailto"; c.path = to ?? ""
        c.queryItems = [URLQueryItem(name: "subject", value: subject), URLQueryItem(name: "body", value: body)]
        // Mail apps would otherwise show a bare "+" literally or as a space.
        c.percentEncodedQuery = c.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        return c.url
    }
    static func upiPayment(_ rupees: Int) -> String {
        "upi://pay?pa=\(upi)&pn=Vijay%20Raj&cu=INR&tn=Support%20Scurry" + (rupees > 0 ? "&am=\(rupees).00" : "")
    }
}
