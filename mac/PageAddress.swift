import Foundation

// Works out where someone's copy of the glasses page lives.
enum PageAddress {
    enum Stage: Equatable {
        case ready(String)              // the page is live
        case needsCopy(String)          // username has no public copy yet
        case needsPage(String)          // the copy is there, its page isn't
        case notFound(String)           // a full address that isn't Lens Lyrics
        case notAName, offline
    }

    static let repo = ProcessInfo.processInfo.environment["LENS_LYRICS_REPO"] ?? "lens-lyrics"   // tests use another
    static let owner = "arminsheibani"

    static let signUp = URL(string: "https://github.com/signup")!
    static let copyForm = URL(string: "https://github.com/new?template_owner=\(owner)&template_name=lens-lyrics&name=lens-lyrics&visibility=public")!
    static func pageSettings(_ name: String) -> URL { URL(string: "https://github.com/\(name)/\(repo)/settings/pages")! }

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
        if let name = username(typed) { return "https://\(name).github.io/\(repo)/" }
        var text = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.contains(".") else { return nil }
        if !text.contains("://") { text = "https://" + text }
        text = String(text.prefix { $0 != "#" && $0 != "?" })
        if !text.hasSuffix("/") { text += "/" }
        guard let url = URL(string: text), url.scheme?.lowercased() == "https", url.host?.contains(".") == true else { return nil }
        return text
    }

    /// Works out how far someone has got. Calls back on the main queue.
    static func check(_ typed: String, done: @escaping (Stage) -> Void) {
        func finish(_ stage: Stage) { DispatchQueue.main.async { done(stage) } }
        guard let address = from(typed), let url = URL(string: address) else { return finish(.notAName) }
        load(url) { status, body in
            if body.contains("<title>Lens Lyrics</title>") { return finish(.ready(address)) }
            guard status != nil else { return finish(.offline) }
            guard let name = username(typed) else { return finish(.notFound(address)) }
            load(URL(string: "https://github.com/\(name)/\(repo)")!) { status, _ in
                switch status {
                case 200: finish(.needsPage(name))
                case 404: finish(.needsCopy(name))
                default: finish(.offline)
                }
            }
        }
    }

    private static func load(_ url: URL, done: @escaping (Int?, String) -> Void) {
        let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
        URLSession.shared.dataTask(with: request) { data, response, _ in
            done((response as? HTTPURLResponse)?.statusCode, data.flatMap { String(data: $0, encoding: .utf8) } ?? "")
        }.resume()
    }
}
