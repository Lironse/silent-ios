import Foundation
import os

/// A short event log the user can copy from Settings, so one try on a real phone tells us what happened.
/// Never put the server link or access key in it. Kept across launches, so it survives a crash.
enum Log {
    private static let key = "log", limit = 150
    private static let stamp: DateFormatter = { let f = DateFormatter(); f.dateFormat = "HH:mm:ss.SSS"; return f }()

    static func add(_ s: String) {
        let line = "\(stamp.string(from: Date())) \(s)"
        os.Logger(subsystem: "com.lironse.silentprompts", category: "silent").notice("\(s, privacy: .public)")
        #if DEBUG
        FileHandle.standardError.write(Data("LOG \(Thread.isMainThread ? "main" : "BACKGROUND") \(line)\n".utf8))
        #endif
        DispatchQueue.main.async {
            UserDefaults.standard.set(Array(((UserDefaults.standard.stringArray(forKey: key) ?? []) + [line]).suffix(limit)), forKey: key)
        }
    }

    static var text: String { (UserDefaults.standard.stringArray(forKey: key) ?? []).joined(separator: "\n") }
}
