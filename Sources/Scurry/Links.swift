import Foundation

/// Addresses and contact details used by the app.
enum Links {
    static let github = URL(string: "https://github.com/Vijayrajdev")!
    static let linkedIn = URL(string: "https://www.linkedin.com/in/vijay-raj-02/")!
    /// Set at build time from SCURRY_ADMIN_EMAIL, so it is never in the source. Without it, email buttons are hidden.
    static let adminContact = (Bundle.main.object(forInfoDictionaryKey: "ScurryAdminContact") as? String).flatMap { $0.contains("@") ? $0 : nil }
    /// The approval mailbox, once deployed: https://YOUR-PROJECT.vercel.app/api/mailbox
    /// While this is nil the app offers copy (and email, if set) instead.
    static let mailbox: URL? = nil
    /// Coffee money, by UPI. The same ID QueryForge uses.
    static let upi = "9150199456@yescred"

    static func email(subject: String, body: String) -> URL? {
        guard let adminContact else { return nil }
        var c = URLComponents(); c.scheme = "mailto"; c.path = adminContact
        c.queryItems = [URLQueryItem(name: "subject", value: subject), URLQueryItem(name: "body", value: body)]
        // Mail apps would otherwise show a bare "+" literally or as a space.
        c.percentEncodedQuery = c.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        return c.url
    }
    static func upiPayment(_ rupees: Int) -> String {
        "upi://pay?pa=\(upi)&pn=Vijay%20Raj&cu=INR&tn=Support%20Scurry" + (rupees > 0 ? "&am=\(rupees).00" : "")
    }
}
