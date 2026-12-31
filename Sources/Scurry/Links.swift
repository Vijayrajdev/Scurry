import Foundation

/// Addresses the app can open in the browser. Leave one nil and its button explains that it is not set up.
enum Links {
    static let github = URL(string: "https://github.com/Vijayrajdev")!
    static let linkedIn = URL(string: "https://www.linkedin.com/in/vijay-raj-02/")!
    /// People need access to the private repository to post here; everyone can use Copy instead.
    static let feedback = URL(string: "https://github.com/Vijayrajdev/Scurry/issues/new")
    /// For example https://buymeacoffee.com/your-name
    static let coffee: URL? = nil
}
