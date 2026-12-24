import ActivityKit

/// What the Dynamic Island shows. Shared by the app, which updates it, and the widget extension, which draws it.
struct SilentActivity: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var kind = "waiting"   // waiting, listening, reading, done, problem
        var text = ""
        var tag = ""
    }
}
