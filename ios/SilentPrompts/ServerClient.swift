import Foundation

/// The same websocket protocol the phone web page uses (server/app.py): start / chunk / end, then
/// stream / endpoint / raw / refined / error messages back.
final class ServerClient: NSObject, URLSessionWebSocketDelegate {
    var onOpen: (() -> Void)?
    var onMessage: (([String: Any]) -> Void)?
    var onClose: ((String) -> Void)?   // a human-readable reason: HTTP status, close code, or the system error
    private var task: URLSessionWebSocketTask?
    private var reported = false
    private(set) var backlog = 0  // characters handed to the socket but not sent yet
    private lazy var session = URLSession(configuration: .default, delegate: self, delegateQueue: .main)

    func connect(_ url: URL) {
        close()
        reported = false
        backlog = 0
        let t = session.webSocketTask(with: url)
        task = t
        t.resume()
        listen(t)
    }

    func close() {
        let t = task
        task = nil
        t?.cancel(with: .goingAway, reason: nil)
    }

    func send(_ obj: [String: Any]) {
        guard let t = task, let d = try? JSONSerialization.data(withJSONObject: obj),
              let s = String(data: d, encoding: .utf8) else { return }
        backlog += s.utf8.count
        t.send(.string(s)) { [weak self] err in
            DispatchQueue.main.async { if let self, self.task === t { self.backlog -= s.utf8.count } }
            if let err { self?.report("send failed: \(err.localizedDescription)", t) }
        }
    }

    private func report(_ why: String, _ t: URLSessionWebSocketTask) {
        guard task === t, !reported else { return }
        reported = true
        task = nil
        onClose?(why)
    }

    private func listen(_ t: URLSessionWebSocketTask) {
        t.receive { [weak self] result in
            guard let self, self.task === t else { return }
            switch result {
            case .failure(let e):
                let http = (t.response as? HTTPURLResponse).map { "HTTP \($0.statusCode): " } ?? ""
                self.report(http + e.localizedDescription, t)
            case .success(let m):
                var text: String?
                if case .string(let s) = m { text = s }
                if case .data(let d) = m { text = String(data: d, encoding: .utf8) }
                if let text, let d = text.data(using: .utf8),
                   let obj = try? JSONSerialization.jsonObject(with: d) as? [String: Any] {
                    self.onMessage?(obj)
                }
                self.listen(t)
            }
        }
    }

    func urlSession(_ s: URLSession, webSocketTask t: URLSessionWebSocketTask, didOpenWithProtocol p: String?) {
        if task === t { onOpen?() }
    }

    func urlSession(_ s: URLSession, webSocketTask t: URLSessionWebSocketTask, didCloseWith code: URLSessionWebSocketTask.CloseCode, reason: Data?) {
        let r = reason.flatMap { String(data: $0, encoding: .utf8) } ?? ""
        report("server closed the connection (code \(code.rawValue) \(r))", t)
    }

    /// Give the server the "open <app>" list (and any apps learned since), so near-misses snap to a real command.
    static func ensurePhrases(api: @escaping (String) -> URL, phrases: [String]) async {
        do {
            let (data, _) = try await URLSession.shared.data(from: api("/api/phrases"))
            let cur = (try JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
            // Add what the PC's list lacks (the longer app list, apps learned since) and keep what it has.
            let have = (cur["phrases"] as? [String]) ?? []
            // A list the user wrote themselves, with no "open ..." phrases in it, is left alone.
            guard have.isEmpty || have.contains(where: { $0.hasPrefix("open ") }) else { return }
            let missing = phrases.filter { !have.contains($0) }
            guard !missing.isEmpty else { return }
            var req = URLRequest(url: api("/api/phrases"))
            req.httpMethod = "POST"
            req.setValue("application/json", forHTTPHeaderField: "content-type")
            req.httpBody = try JSONSerialization.data(withJSONObject: ["phrases": have + missing, "tau": cur["tau"] ?? 0.35])
            _ = try await URLSession.shared.data(for: req)
        } catch { /* snapping is an accuracy aid, not required */ }
    }
}
