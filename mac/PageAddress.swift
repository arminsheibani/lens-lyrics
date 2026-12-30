import Foundation

// The glasses page: ours by default, or someone's own copy.
enum PageAddress {
    static let shared = "https://lens-lyrics.vercel.app/"

    /// The username in whatever was typed: a name, an @name or a link to a GitHub profile.
    static func username(_ typed: String) -> String? {
        var text = typed.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if text.hasPrefix("@") { text.removeFirst() }
        for start in ["https://", "www."] where text.hasPrefix(start) { text.removeFirst(start.count) }
        if text.hasPrefix("github.com/") { text = String(text.dropFirst("github.com/".count).prefix { !"/?#".contains($0) }) }
        // Letters, numbers and single hyphens. Anything with a dot is an address instead.
        let valid = text.count <= 39 && text.range(of: "^[a-z0-9](-?[a-z0-9])*$", options: .regularExpression) != nil
        return valid ? text : nil
    }

    /// Accepts a GitHub username, or a full address for copies with another name or host.
    static func from(_ typed: String) -> String? {
        if let name = username(typed) { return "https://\(name).github.io/lens-lyrics/" }
        var text = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.contains(".") else { return nil }
        if !text.contains("://") { text = "https://" + text }
        text = String(text.prefix { $0 != "#" && $0 != "?" })
        if !text.hasSuffix("/") { text += "/" }
        guard let url = URL(string: text), url.scheme?.lowercased() == "https", url.host?.contains(".") == true else { return nil }
        return text
    }

    /// Checks the page is really there. Calls back on the main queue with the address, or what went wrong.
    static func check(_ typed: String, done: @escaping (String?, String?) -> Void) {
        guard let address = from(typed), let url = URL(string: address) else {
            return DispatchQueue.main.async { done(nil, "That isn’t a GitHub username or a page address.") }
        }
        let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
        URLSession.shared.dataTask(with: request) { data, response, _ in
            let body = data.flatMap { String(data: $0, encoding: .utf8) } ?? ""
            DispatchQueue.main.async {
                if body.contains("<title>Lens Lyrics</title>") { done(address, nil) }
                else if response == nil { done(nil, "Couldn’t reach \(address). Check your internet and try again.") }
                else { done(nil, "Lens Lyrics isn’t at \(address) yet. A new page can take a few minutes.") }
            }
        }.resume()
    }
}
