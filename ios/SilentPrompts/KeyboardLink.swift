import Foundation

/// Answers the Silent keyboard. While the pill is up the app asks the PC "has the keyboard pressed its key?" (a long poll,
/// server/keyboard.py); when it has, the app reads lips and posts the words back, and the keyboard types them.
/// The keyboard cannot use the camera itself, and a free Apple ID cannot share data between app and keyboard, so the
/// PC, which both already talk to, carries the messages.
final class KeyboardLink {
    static let shared = KeyboardLink()
    private var task: Task<Void, Never>?
    private var lastID = 0
    private var warned = false
    private var lastPost: [Int: Date] = [:]

    func ensureRunning(_ model: SessionModel) {
        guard task == nil else { return }
        task = Task { [weak self, weak model] in
            await self?.loop(model)
            self?.task = nil
        }
    }

    private func loop(_ model: SessionModel?) async {
        while !Task.isCancelled {
            guard let model, await MainActor.run(body: { model.canAnswerKeyboard }),
                  let url = KeyboardRelay.url(Settings.serverURL, path: "/api/kb/wait", query: ["after": "\(lastID)", "timeout": "20"]) else { return }
            do {
                let (data, response) = try await URLSession.shared.data(for: URLRequest(url: url, timeoutInterval: 30))
                // An older PC server has no keyboard relay and answers at once: wait, do not hammer it.
                guard (response as? HTTPURLResponse)?.statusCode == 200 else {
                    if !warned { warned = true; Log.add("the PC server has no keyboard support: update it") }
                    try await Task.sleep(nanoseconds: 10_000_000_000)
                    continue
                }
                guard let id = ((try? JSONSerialization.jsonObject(with: data)) as? [String: Any])?["id"] as? Int else { continue }
                lastID = id
                await MainActor.run { model.beginDictation(id) }
                // One reading at a time: wait for it to finish before asking again.
                while await MainActor.run(body: { model.dictationID != nil }) { try? await Task.sleep(nanoseconds: 500_000_000) }
            } catch {
                try? await Task.sleep(nanoseconds: 3_000_000_000)
            }
        }
    }

    /// Live words (done false, at most about 3 a second) and the final text or error (done true).
    func post(_ id: Int, text: String, done: Bool = false, error: String = "") {
        if !done, let t = lastPost[id], Date().timeIntervalSince(t) < 0.3 { return }
        lastPost[id] = Date()
        if done { lastPost[id] = nil }
        guard let url = KeyboardRelay.url(Settings.serverURL, path: "/api/kb/result"),
              let body = try? JSONSerialization.data(withJSONObject: ["id": id, "text": text, "done": done, "error": error]) else { return }
        var req = URLRequest(url: url, timeoutInterval: 10)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "content-type")
        req.httpBody = body
        URLSession.shared.dataTask(with: req) { _, _, err in
            if let err { Log.add("keyboard reply failed: \(err.localizedDescription)") }
        }.resume()
    }
}
