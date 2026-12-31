import Foundation

/// What the cat is allowed to pounce on. Stored in UserDefaults.
enum Blocklist {
    static let defaultSites = [
        "instagram.com", "tiktok.com", "x.com", "twitter.com", "facebook.com", "reddit.com", "snapchat.com",
        "youtube.com", "youtu.be", "netflix.com", "twitch.tv", "hulu.com", "disneyplus.com",
    ]
    static let defaultApps = ["com.valvesoftware.steam"]

    static var sites: [String] {
        get { UserDefaults.standard.stringArray(forKey: "sites") ?? defaultSites }
        set { UserDefaults.standard.set(newValue, forKey: "sites") }
    }
    static var apps: [String] {
        get { UserDefaults.standard.stringArray(forKey: "apps") ?? defaultApps }
        set { UserDefaults.standard.set(newValue, forKey: "apps") }
    }

    /// "https://www.Reddit.com/r/all/" -> "reddit.com/r/all". Nil if it isn't a usable site.
    static func normalize(_ input: String) -> String? {
        var s = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if !s.contains("://") { s = "https://" + s }
        guard let c = URLComponents(string: s), c.scheme == "https" || c.scheme == "http",
              var host = c.host?.lowercased(), host.contains(".") else { return nil }
        if host.hasPrefix("www.") { host.removeFirst(4) }
        var path = c.path
        while path.hasSuffix("/") { path.removeLast() }
        return host + path
    }

    /// The blocklist entry covering this URL: same domain or a subdomain, and inside its path if it has one.
    static func match(url: String, in sites: [String]) -> String? {
        guard let page = normalize(url) else { return nil }
        let (host, path) = split(page)
        return sites.first {
            let (blockedHost, blockedPath) = split($0)
            return (host == blockedHost || host.hasSuffix("." + blockedHost))
                && (blockedPath.isEmpty || path == blockedPath || path.hasPrefix(blockedPath + "/"))
        }
    }

    /// Entries that are really the same place, so allowing one allows the other.
    static func family(_ entry: String) -> String {
        ["twitter.com": "x.com", "youtu.be": "youtube.com"][entry] ?? entry
    }

    /// Also covers helper processes: Steam's window belongs to com.valvesoftware.steam.helper.
    static func match(app bundleID: String, in apps: [String]) -> String? {
        apps.first { bundleID == $0 || bundleID.hasPrefix($0 + ".") }
    }

    private static func split(_ s: String) -> (String, String) {
        guard let i = s.firstIndex(of: "/") else { return (s, "") }
        return (String(s[..<i]), String(s[i...]))
    }
}
