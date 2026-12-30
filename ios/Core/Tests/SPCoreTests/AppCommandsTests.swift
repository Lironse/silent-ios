import XCTest
@testable import SPCore

final class AppCommandsTests: XCTestCase {
    func testBasics() {
        XCTAssertEqual(AppCommands.resolve("open instagram")?.name, "instagram")
        XCTAssertEqual(AppCommands.resolve("open instagram")?.scheme, "instagram://app")
        XCTAssertEqual(AppCommands.resolve("launch the instagram")?.name, "instagram")
        XCTAssertEqual(AppCommands.resolve("open instagran")?.name, "instagram")
        XCTAssertEqual(AppCommands.resolve("open insta")?.name, "instagram")
        XCTAssertEqual(AppCommands.resolve("open whats app")?.name, "whatsapp")
        XCTAssertEqual(AppCommands.resolve("OPEN Maps")?.name, "maps")
        XCTAssertEqual(AppCommands.resolve("open mail")?.name, "mail")
    }

    func testNeverLaunchesByAccident() {
        XCTAssertNil(AppCommands.resolve("open the moon"))
        XCTAssertNil(AppCommands.resolve("instagram"))
        XCTAssertNil(AppCommands.resolve("call instagram"))
        XCTAssertNil(AppCommands.resolve(""))
        XCTAssertNil(AppCommands.resolve("open"))
    }

    func testExactIsStrict() {
        XCTAssertEqual(AppCommands.exact("Open Instagram")?.name, "instagram")
        XCTAssertNil(AppCommands.exact("open instagran"))
        XCTAssertNil(AppCommands.exact("open snap"))
        XCTAssertNil(AppCommands.exact("open"))
        // A name that starts another ("youtube", "youtube music") must wait for the rest of the words.
        XCTAssertNil(AppCommands.exact("open youtube"))
        XCTAssertNil(AppCommands.exact("open uber"))
        XCTAssertEqual(AppCommands.resolve("open youtube")?.name, "youtube")
        XCTAssertEqual(AppCommands.exact("open youtube music")?.name, "youtube music")
        for a in AppCommands.apps where !AppCommands.apps.contains(where: { $0.name != a.name && $0.name.hasPrefix(a.name) }) {
            XCTAssertEqual(AppCommands.exact("open " + a.name)?.name, a.name)
        }
    }

    func testTheListHasAHundredAppsEachSaidAsItIsListed() {
        XCTAssertGreaterThanOrEqual(AppCommands.apps.count, 100)
        XCTAssertEqual(Set(AppCommands.apps.map(\.name)).count, AppCommands.apps.count)
        XCTAssertEqual(Set(AppCommands.apps.map(\.scheme)).count, AppCommands.apps.count)
        for a in AppCommands.apps {
            for said in [a.name] + a.aliases {
                XCTAssertEqual(AppCommands.resolve("open " + said)?.name, a.name, said)
            }
        }
        XCTAssertEqual(AppCommands.resolve("open whatsapp")?.bundleID, "net.whatsapp.WhatsApp")
    }

    func testTheOpenQuery() {
        XCTAssertEqual(AppCommands.openQuery("open tinder"), "tinder")
        XCTAssertEqual(AppCommands.openQuery("launch the Bumble app"), "bumble app")
        XCTAssertNil(AppCommands.openQuery("tinder"))
        XCTAssertNil(AppCommands.openQuery("open"))
    }

    func testLearnedAppsResolveLikeBuiltInOnes() {
        let bumble = LearnedApp(name: "bumble", trackID: 930441707, bundleID: "com.bumble.app", iconURL: nil, heard: ["bumbel"])
        XCTAssertNil(AppCommands.resolve("open bumble"))
        let hit = AppCommands.resolve("open bumble", learned: [bumble])
        XCTAssertEqual(hit?.name, "bumble")
        XCTAssertEqual(hit?.scheme, "itms-apps://apps.apple.com/app/id930441707")
        XCTAssertEqual(hit?.bundleID, "com.bumble.app")
        XCTAssertEqual(AppCommands.resolve("open bumbel", learned: [bumble])?.name, "bumble")
        XCTAssertEqual(AppCommands.resolve("open instagram", learned: [bumble])?.name, "instagram")
        XCTAssertTrue(AppCommands.phrases(learned: [bumble]).contains("open bumble"))
        XCTAssertEqual(AppCommands.phrases(learned: [bumble]).count, AppCommands.phrases.count + 1)
    }

    func testStoreNamesAreShortenedToWhatPeopleSay() {
        XCTAssertEqual(AppLookup.spoken("Tinder: Dating & Chat"), "tinder")
        XCTAssertEqual(AppLookup.spoken("Bumble - Dating & Friends"), "bumble")
        XCTAssertEqual(AppLookup.spoken("Notion: Notes, Tasks, AI"), "notion")
        XCTAssertEqual(AppLookup.spoken("Waze Navigation & Live Traffic"), "waze navigation live traffic")
    }

    func testTheAppStoreSearchLinkAndReply() throws {
        let u = try XCTUnwrap(AppLookup.url(for: "bumble app", region: "GB"))
        XCTAssertEqual(u.host, "itunes.apple.com")
        XCTAssertEqual(URLComponents(url: u, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "term" }?.value, "bumble app")
        XCTAssertTrue(u.absoluteString.contains("entity=software") && u.absoluteString.contains("country=GB"))
        let reply = """
        {"resultCount":4,"results":[
         {"trackId":1,"trackName":"Bumble: Dating & Friends","bundleId":"com.bumble.app","artworkUrl100":"https://x/1.jpg"},
         {"trackId":1,"trackName":"Bumble: Dating & Friends"},
         {"trackId":2,"trackName":"Bumble For Friends: Meet New People","bundleId":"com.bumble.bff"},
         {"trackName":"no id"},
         {"trackId":3,"trackName":"Bumble Bee Game"},
         {"trackId":4,"trackName":"Another"}]}
        """
        let hits = AppLookup.parse(Data(reply.utf8))
        XCTAssertEqual(hits.map(\.trackID), [1, 2, 3])  // no duplicates, no entry without an id, three at most
        XCTAssertEqual(hits[0].name, "bumble")
        XCTAssertEqual(hits[0].bundleID, "com.bumble.app")
        XCTAssertEqual(hits[0].iconURL, "https://x/1.jpg")
        XCTAssertEqual(AppLookup.parse(Data("nonsense".utf8)), [])
    }

    func testLearningIsKeptAndTheWayItWasSaidIsRemembered() throws {
        let suite = "sp.test.\(UUID().uuidString)"
        let d = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { d.removePersistentDomain(forName: suite) }
        let store = LearnedStore(defaults: d)
        XCTAssertTrue(store.all.isEmpty)
        let app = LearnedApp(name: "bumble", trackID: 1, bundleID: nil, iconURL: nil)
        store.learn(app, heard: "bumble")
        store.learn(app, heard: "bumbel")
        store.learn(app, heard: "bumbel")
        XCTAssertEqual(store.all.count, 1)
        XCTAssertEqual(store.all[0].heard, ["bumbel"])
        XCTAssertEqual(LearnedStore(defaults: d).all, store.all)  // survives a restart
        store.forget(1)
        XCTAssertTrue(store.all.isEmpty)
    }

    func testHandoffLink() {
        XCTAssertEqual(AppCommands.handoff("WHAT'S THE WEATHER & TIME ")?.absoluteString,
                       "shortcuts://run-shortcut?name=Silent%20Ask&input=text&text=what's%20the%20weather%20%26%20time")
        XCTAssertNil(AppCommands.handoff("  "))
    }

    func testPhrasesMatchTheWebList() throws {
        // docs/phrases_open_apps.txt is the web app's list; the two apps must offer the same commands.
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("docs/phrases_open_apps.txt")
        let lines = try String(contentsOf: url, encoding: .utf8).split(separator: "\n")
            .map(String.init).filter { !$0.isEmpty && !$0.hasPrefix("#") }
        XCTAssertEqual(lines, AppCommands.phrases)
    }
}
