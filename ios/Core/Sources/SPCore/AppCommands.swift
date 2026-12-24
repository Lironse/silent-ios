import Foundation

/// "open instagram" -> the URL scheme to open. Port of web/launch.js + the "open" verb of web/commands.js;
/// keep the two app lists the same (docs/phrases_open_apps.txt is generated from the JS one).
struct AppTarget: Equatable {
    let name: String
    let scheme: String
    var label: String { "Open " + name.prefix(1).uppercased() + name.dropFirst() }
}

enum AppCommands {
    static let apps: [(name: String, scheme: String, aliases: [String])] = [
        ("instagram", "instagram://app", ["insta", "ig"]),
        ("whatsapp", "whatsapp://", ["whats app"]),
        ("spotify", "spotify://", []),
        ("youtube", "youtube://", ["you tube"]),
        ("tiktok", "tiktok://", ["tik tok"]),
        ("snapchat", "snapchat://", ["snap"]),
        ("facebook", "fb://", []),
        ("messenger", "fb-messenger://", []),
        ("twitter", "twitter://", ["x"]),
        ("telegram", "tg://", []),
        ("discord", "discord://", []),
        ("reddit", "reddit://", []),
        ("linkedin", "linkedin://", []),
        ("netflix", "nflx://", []),
        ("maps", "maps://", ["apple maps"]),
        ("waze", "waze://", []),
        ("gmail", "googlegmail://", []),
        ("chrome", "googlechrome://", []),
        ("messages", "sms:", ["texts", "imessage"]),
        ("mail", "message://", ["email"]),
        ("calendar", "calshow://", []),
        ("music", "music://", []),
        ("photos", "photos-redirect://", []),
        ("shortcuts", "shortcuts://", []),
    ]

    /// Bundle ids, for opening an app from behind another one, where links are refused (AppOpener.swift).
    static let bundles = [
        "instagram": "com.burbn.instagram", "whatsapp": "net.whatsapp.WhatsApp", "spotify": "com.spotify.client",
        "youtube": "com.google.ios.youtube", "tiktok": "com.zhiliaoapp.musically", "snapchat": "com.toyopagroup.picaboo",
        "facebook": "com.facebook.Facebook", "messenger": "com.facebook.Messenger", "twitter": "com.atebits.Tweetie2",
        "telegram": "ph.telegra.Telegraph", "discord": "com.hammerandchisel.discord", "reddit": "com.reddit.Reddit",
        "linkedin": "com.linkedin.LinkedIn", "netflix": "com.netflix.Netflix", "maps": "com.apple.Maps",
        "waze": "com.waze.iphone", "gmail": "com.google.Gmail", "chrome": "com.google.chrome.ios",
        "messages": "com.apple.MobileSMS", "mail": "com.apple.mobilemail", "calendar": "com.apple.mobilecal",
        "music": "com.apple.Music", "photos": "com.apple.mobileslideshow", "shortcuts": "com.apple.shortcuts",
    ]

    static let verbs = ["open", "launch"]
    static let filler: Set<String> = ["a", "an", "the", "to", "that", "please", "me", "my", "up", "for", "about", "of"]

    /// One "open <app>" phrase per app, for the server's phrase list (POST /api/phrases).
    static var phrases: [String] { apps.map { "open " + $0.name } }

    static func lev(_ a: String, _ b: String) -> Int {
        let a = Array(a), b = Array(b)
        if a.isEmpty { return b.count }
        if b.isEmpty { return a.count }
        var prev = Array(0...b.count)
        for i in 1...a.count {
            var cur = [i] + Array(repeating: 0, count: b.count)
            for j in 1...b.count {
                cur[j] = min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1))
            }
            prev = cur
        }
        return prev[b.count]
    }

    static func tolerance(_ n: Int) -> Int { n >= 7 ? 2 : n >= 4 ? 1 : 0 }

    static func normalise(_ s: String) -> String {
        let cleaned = s.lowercased().map { $0.isLetter || $0 == " " ? $0 : " " }
        return String(cleaned).split(separator: " ").joined(separator: " ")
    }

    /// "open <app>" spelled exactly, full names only (no aliases, no typos). Safe to act on while words are still
    /// streaming in: no app name here is the beginning of another one, but the alias "snap" is of "snapchat".
    static func exact(_ text: String) -> AppTarget? {
        let t = normalise(text)
        return apps.first { t == "open " + $0.name }.map { AppTarget(name: $0.name, scheme: $0.scheme) }
    }

    /// Name of the user's own shortcut that gets whatever is not an "open <app>" command (docs/IOS_APP.md).
    static let handoffShortcut = "Silent Ask"

    /// Link that runs that shortcut with the words as its input. That shortcut asks Apple Intelligence; iOS has no way to send text to Siri.
    static func handoff(_ text: String) -> URL? {
        let said = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !said.isEmpty else { return nil }
        var c = URLComponents()
        c.scheme = "shortcuts"
        c.host = "run-shortcut"
        c.queryItems = [URLQueryItem(name: "name", value: handoffShortcut), URLQueryItem(name: "input", value: "text"),
                        URLQueryItem(name: "text", value: said)]
        return c.url
    }

    /// Needs the verb first (fuzzy, lip-reading typos allowed); a bare app name never launches anything.
    static func resolve(_ text: String) -> AppTarget? {
        var words = normalise(text).split(separator: " ").map(String.init)
        guard let first = words.first else { return nil }
        let verbOK = verbs.contains { lev(first, $0) <= tolerance($0.count) }
        guard verbOK else { return nil }
        words.removeFirst()
        while words.count > 1, filler.contains(words[0]) { words.removeFirst() }
        let query = words.joined(separator: " ")
        guard !query.isEmpty else { return nil }
        var best: (d: Int, app: AppTarget)?
        for a in apps {
            for cand in [a.name] + a.aliases {
                let d = lev(query, cand)
                if d <= tolerance(cand.count), best == nil || d < best!.d {
                    best = (d, AppTarget(name: a.name, scheme: a.scheme))
                }
            }
        }
        return best?.app
    }
}
