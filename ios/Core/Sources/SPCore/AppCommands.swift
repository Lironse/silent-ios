import Foundation

/// "open instagram" -> the URL scheme to open. Port of web/launch.js + the "open" verb of web/commands.js;
/// keep the two app lists the same (docs/phrases_open_apps.txt is generated from the JS one).
struct AppTarget: Equatable {
    let name: String
    let scheme: String
    /// For opening the app from behind another one (AppOpener.swift). Learned apps carry theirs.
    var bundleID: String? = nil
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
        ("pinterest", "pinterest://", []),
        ("threads", "threads://", []),
        ("signal", "sgnl://", []),
        ("slack", "slack://", []),
        ("zoom", "zoomus://", []),
        ("teams", "msteams://", ["microsoft teams"]),
        ("skype", "skype://", []),
        ("viber", "viber://", []),
        ("line", "line://", []),
        ("wechat", "weixin://", ["we chat"]),
        ("twitch", "twitch://", []),
        ("tumblr", "tumblr://", []),
        ("bereal", "bereal://", ["be real"]),
        ("disney plus", "disneyplus://", ["disney"]),
        ("prime video", "aiv://", ["amazon prime", "prime"]),
        ("hulu", "hulu://", []),
        ("peacock", "peacock://", []),
        ("pandora", "pandora://", []),
        ("soundcloud", "soundcloud://", []),
        ("shazam", "shazam://", []),
        ("tidal", "tidal://", []),
        ("deezer", "deezer://", []),
        ("youtube music", "youtubemusic://", []),
        ("google maps", "comgooglemaps://", []),
        ("google drive", "googledrive://", ["drive"]),
        ("google docs", "googledocs://", ["docs"]),
        ("google sheets", "googlesheets://", ["sheets"]),
        ("google slides", "googleslides://", []),
        ("google calendar", "googlecalendar://", []),
        ("google photos", "googlephotos://", []),
        ("google meet", "googlemeet://", ["meet"]),
        ("outlook", "ms-outlook://", []),
        ("word", "ms-word://", []),
        ("excel", "ms-excel://", []),
        ("powerpoint", "ms-powerpoint://", []),
        ("onenote", "onenote://", []),
        ("dropbox", "dropbox://", []),
        ("notion", "notion://", []),
        ("evernote", "evernote://", []),
        ("todoist", "todoist://", []),
        ("trello", "trello://", []),
        ("bear", "bear://", []),
        ("obsidian", "obsidian://", []),
        ("ticktick", "ticktick://", []),
        ("canva", "canva://", []),
        ("figma", "figma://", []),
        ("github", "github://", []),
        ("chatgpt", "chatgpt://", ["chat gpt"]),
        ("claude", "claude://", []),
        ("one password", "onepassword://", []),
        ("bitwarden", "bitwarden://", []),
        ("uber", "uber://", []),
        ("lyft", "lyft://", []),
        ("doordash", "doordash://", ["door dash"]),
        ("uber eats", "ubereats://", []),
        ("grubhub", "grubhub://", []),
        ("instacart", "instacart://", []),
        ("amazon", "amazon://", []),
        ("ebay", "ebay://", []),
        ("etsy", "etsy://", []),
        ("airbnb", "airbnb://", []),
        ("tripadvisor", "tripadvisor://", []),
        ("yelp", "yelp://", []),
        ("opentable", "opentable://", []),
        ("citymapper", "citymapper://", []),
        ("starbucks", "starbucks://", []),
        ("venmo", "venmo://", []),
        ("paypal", "paypal://", ["pay pal"]),
        ("cash app", "cashme://", []),
        ("robinhood", "robinhood://", []),
        ("coinbase", "coinbase://", []),
        ("tinder", "tinder://", []),
        ("duolingo", "duolingo://", []),
        ("strava", "strava://", []),
        ("calm", "calm://", []),
        ("headspace", "headspace://", []),
        ("imdb", "imdb://", ["i m d b"]),
        ("kindle", "kindle://", []),
        ("audible", "audible://", []),
        ("zillow", "zillow://", []),
        ("vimeo", "vimeo://", []),
        ("sonos", "sonos://", []),
        ("flipboard", "flipboard://", []),
        ("facetime", "facetime://", ["face time"]),
        ("phone", "tel://", ["dialer"]),
        ("reminders", "x-apple-reminderkit://", ["reminder"]),
        ("notes", "mobilenotes://", ["note"]),
        ("wallet", "shoebox://", ["apple wallet"]),
        ("health", "x-apple-health://", []),
        ("podcasts", "podcasts://", ["podcast"]),
        ("books", "ibooks://", ["apple books"]),
        ("app store", "itms-apps://", ["appstore"]),
        ("find my", "findmy://", []),
        ("files", "shareddocuments://", []),
        ("home", "x-hm://", []),
        ("apple tv", "videos://", ["tv"]),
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
        "threads": "com.burbn.barcelona", "signal": "org.whispersystems.signal", "slack": "com.tinyspeck.chatlyio",
        "zoom": "us.zoom.videomeetings", "teams": "com.microsoft.skype.teams", "skype": "com.skype.skype",
        "viber": "com.viber", "line": "jp.naver.line", "wechat": "com.tencent.xin",
        "twitch": "tv.twitch", "disney plus": "com.disney.disneyplus", "prime video": "com.amazon.aiv.AIVApp",
        "hulu": "com.hulu.plus", "pandora": "com.pandora", "soundcloud": "com.soundcloud.TouchApp",
        "shazam": "com.shazam.Shazam", "youtube music": "com.google.ios.youtubemusic", "google maps": "com.google.Maps",
        "google drive": "com.google.Drive", "google docs": "com.google.Docs", "google sheets": "com.google.Sheets",
        "google slides": "com.google.Slides", "google calendar": "com.google.calendar", "google photos": "com.google.photos",
        "outlook": "com.microsoft.Office.Outlook", "word": "com.microsoft.Office.Word", "excel": "com.microsoft.Office.Excel",
        "powerpoint": "com.microsoft.Office.Powerpoint", "onenote": "com.microsoft.onenote", "dropbox": "com.getdropbox.Dropbox",
        "notion": "notion.id", "evernote": "com.evernote.iPhone.Evernote", "todoist": "com.todoist.ios",
        "trello": "com.fogcreek.trello", "uber": "com.ubercab.UberClient", "lyft": "com.zimride.instant",
        "doordash": "doordash.DoorDashConsumer", "uber eats": "com.ubercab.UberEats", "amazon": "com.amazon.Amazon",
        "ebay": "com.ebay.iphone", "etsy": "com.etsy.etsyforios", "airbnb": "com.airbnb.app",
        "tripadvisor": "com.tripadvisor.LocalPicks", "yelp": "com.yelp.yelpiphone", "robinhood": "com.robinhood.release.Robinhood",
        "facetime": "com.apple.facetime", "phone": "com.apple.mobilephone", "reminders": "com.apple.reminders",
        "notes": "com.apple.mobilenotes", "wallet": "com.apple.Passbook", "health": "com.apple.Health",
        "podcasts": "com.apple.podcasts", "books": "com.apple.iBooks", "app store": "com.apple.AppStore",
        "find my": "com.apple.findmy", "files": "com.apple.DocumentsApp", "home": "com.apple.Home",
        "apple tv": "com.apple.tv",
    ]

    static let verbs = ["open", "launch"]
    static let filler: Set<String> = ["a", "an", "the", "to", "that", "please", "me", "my", "up", "for", "about", "of"]

    /// One "open <app>" phrase per app, for the server's phrase list (POST /api/phrases).
    static var phrases: [String] { apps.map { "open " + $0.name } }

    /// The built-in phrases plus one for each app the user taught Silent.
    static func phrases(learned: [LearnedApp]) -> [String] {
        phrases + learned.map { "open " + $0.name }.filter { !phrases.contains($0) }
    }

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
        // "youtube" is also the start of "youtube music": the longer name may still be on its way.
        return apps.first { a in t == "open " + a.name && !apps.contains { $0.name != a.name && $0.name.hasPrefix(a.name) } }.map { AppTarget(name: $0.name, scheme: $0.scheme) }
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

    /// The words after the verb, when the text starts with "open"/"launch" (fuzzy, lip-reading typos allowed); else nil.
    static func openQuery(_ text: String) -> String? {
        var words = normalise(text).split(separator: " ").map(String.init)
        guard let first = words.first else { return nil }
        let verbOK = verbs.contains { lev(first, $0) <= tolerance($0.count) }
        guard verbOK else { return nil }
        words.removeFirst()
        while words.count > 1, filler.contains(words[0]) { words.removeFirst() }
        let query = words.joined(separator: " ")
        return query.isEmpty ? nil : query
    }

    /// Needs the verb first; a bare app name never launches anything. `learned` are the apps the user taught Silent.
    static func resolve(_ text: String, learned: [LearnedApp] = []) -> AppTarget? {
        guard let query = openQuery(text) else { return nil }
        var best: (d: Int, app: AppTarget)?
        func consider(_ names: [String], _ app: @autoclosure () -> AppTarget) {
            for cand in names {
                let d = lev(query, cand)
                if d <= tolerance(cand.count), best == nil || d < best!.d { best = (d, app()) }
            }
        }
        for a in apps { consider([a.name] + a.aliases, AppTarget(name: a.name, scheme: a.scheme, bundleID: bundles[a.name])) }
        for l in learned { consider([l.name] + l.heard, l.target) }
        return best?.app
    }
}
