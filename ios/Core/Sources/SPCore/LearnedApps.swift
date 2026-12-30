import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking  // Linux only; on iOS URLSession is part of Foundation
#endif

/// An app that is not in the built-in list: found by searching the App Store for what the user mouthed, and kept once
/// they tapped it. iOS gives no list of installed apps and no link that opens an arbitrary app, so what we know is the
/// App Store entry: its page opens from a link, and its bundle id lets AppOpener launch it from behind another app.
struct LearnedApp: Codable, Equatable {
    /// What to say: the short store name, lower case ("tinder" for "Tinder: Dating & Chat").
    var name: String
    var trackID: Int
    var bundleID: String?
    var iconURL: String?
    /// Other ways the user said it (the same app misread by the lips), added each time they confirm it.
    var heard: [String] = []

    /// The App Store page. Installed or not, it shows an Open button; opening the app itself needs its own link.
    var storeLink: String { "itms-apps://apps.apple.com/app/id\(trackID)" }
    var target: AppTarget { AppTarget(name: name, scheme: storeLink, bundleID: bundleID) }
}

enum AppLookup {
    /// The App Store search for a name. Apple's public iTunes Search API, no key; the only thing sent is the guessed name
    /// and the country. It is rate limited (about 20 a minute), which one voice command at a time stays far below.
    static func url(for query: String, region: String = Locale.current.region?.identifier ?? "US") -> URL? {
        var c = URLComponents(string: "https://itunes.apple.com/search")
        c?.queryItems = [URLQueryItem(name: "term", value: query), URLQueryItem(name: "entity", value: "software"),
                         URLQueryItem(name: "country", value: region), URLQueryItem(name: "limit", value: "8")]
        return c?.url
    }

    /// "Tinder: Dating & Chat" -> "tinder". Store names carry a tagline after a colon or dash; nobody says it.
    static func spoken(_ storeName: String) -> String {
        var s = storeName
        for sep in [":", " - ", " – ", " — ", " | ", "(", ","] {
            if let r = s.range(of: sep) { s = String(s[..<r.lowerBound]) }
        }
        return AppCommands.normalise(s)
    }

    /// The top few apps from the search reply, best first.
    static func parse(_ data: Data, limit: Int = 3) -> [LearnedApp] {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let results = root["results"] as? [[String: Any]] else { return [] }
        var out: [LearnedApp] = []
        for r in results {
            guard let id = r["trackId"] as? Int, let title = r["trackName"] as? String else { continue }
            let name = spoken(title)
            guard !name.isEmpty, !out.contains(where: { $0.trackID == id || $0.name == name }) else { continue }
            out.append(LearnedApp(name: name, trackID: id, bundleID: r["bundleId"] as? String,
                                  iconURL: (r["artworkUrl100"] ?? r["artworkUrl60"]) as? String))
            if out.count == limit { break }
        }
        return out
    }

    static func search(_ query: String, session: URLSession = .shared) async -> [LearnedApp] {
        guard let url = url(for: query) else { return [] }
        var req = URLRequest(url: url)
        req.timeoutInterval = 6
        guard let (data, resp) = try? await session.data(for: req), (resp as? HTTPURLResponse)?.statusCode == 200 else { return [] }
        return parse(data)
    }
}

/// The learned apps, on the phone only.
final class LearnedStore {
    static let shared = LearnedStore()
    private let defaults: UserDefaults
    private let key: String

    init(defaults: UserDefaults = .standard, key: String = "learnedApps") {
        self.defaults = defaults
        self.key = key
    }

    var all: [LearnedApp] {
        guard let d = defaults.data(forKey: key) else { return [] }
        return (try? JSONDecoder().decode([LearnedApp].self, from: d)) ?? []
    }

    /// Keeps the app and remembers how the user said it.
    @discardableResult
    func learn(_ app: LearnedApp, heard query: String) -> LearnedApp {
        var list = all
        var app = app
        if let i = list.firstIndex(where: { $0.trackID == app.trackID }) {
            app = list[i]
            list.remove(at: i)
        }
        if query != app.name, !app.heard.contains(query) { app.heard.append(query) }
        list.append(app)
        save(list)
        return app
    }

    func forget(_ trackID: Int) { save(all.filter { $0.trackID != trackID }) }
    func forgetAll() { defaults.removeObject(forKey: key) }

    private func save(_ list: [LearnedApp]) {
        if let d = try? JSONEncoder().encode(list) { defaults.set(d, forKey: key) }
    }
}
