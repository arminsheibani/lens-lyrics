import Foundation

// Works out where someone's copy of the glasses page lives.
enum PageAddress {
    enum Problem: Error, Equatable { case notAName, notFound(String), offline }

    /// Accepts a GitHub username, or a full address for copies with another name or host.
    static func from(_ typed: String) -> String? {
        var text = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("@") { text.removeFirst() }
        if text.lowercased().hasPrefix("http://") { return nil }

        // A profile link, github.com/name, is an easy thing to paste.
        let bare = text.replacingOccurrences(of: "https://", with: "", options: [.caseInsensitive, .anchored])
            .replacingOccurrences(of: "www.", with: "", options: [.caseInsensitive, .anchored])
        if bare.lowercased().hasPrefix("github.com/") {
            text = String(bare.dropFirst("github.com/".count).prefix { $0 != "/" && $0 != "?" && $0 != "#" })
        }
        // Usernames are letters, numbers and single hyphens, so anything with a dot is an address.
        if text.range(of: "^[A-Za-z0-9](-?[A-Za-z0-9])*$", options: .regularExpression) != nil, text.count <= 39 {
            return "https://\(text.lowercased()).github.io/lens-lyrics/"
        }
        guard text.contains(".") else { return nil }
        if !text.contains("://") { text = "https://" + text }
        text = String(text.prefix { $0 != "#" && $0 != "?" })
        if !text.hasSuffix("/") { text += "/" }
        guard let url = URL(string: text), url.scheme?.lowercased() == "https", url.host?.contains(".") == true else { return nil }
        return text
    }

    /// Finds the page and checks it really is Lens Lyrics. Calls back on the main queue.
    static func find(_ typed: String, done: @escaping (Result<String, Problem>) -> Void) {
        guard let address = from(typed), let url = URL(string: address) else { return done(.failure(.notAName)) }
        let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
        URLSession.shared.dataTask(with: request) { data, response, _ in
            let found = data.flatMap { String(data: $0, encoding: .utf8) }?.contains("<title>Lens Lyrics</title>") ?? false
            DispatchQueue.main.async {
                done(found ? .success(address) : .failure(response == nil ? .offline : .notFound(address)))
            }
        }.resume()
    }
}
