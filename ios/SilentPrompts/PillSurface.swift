import ActivityKit
import UIKit
import UserNotifications

/// Where the words show while another app is in front.
enum Surface: String, CaseIterable, Identifiable {
    case island, banner, window
    var id: String { rawValue }
    var name: String { ["island": "Dynamic Island", "banner": "Glass banner", "window": "Floating window"][rawValue]! }
}

/// Sends the pill's words to the Dynamic Island or to a notification banner. Both are drawn by iOS, so they get what the
/// Picture in Picture window can't: the island's own resizing, or real glass. The camera still needs that window, which
/// then shrinks to a thin line (PillWindow.thin).
@MainActor
final class PillSurface: NSObject, UNUserNotificationCenterDelegate {
    static let shared = PillSurface()
    private static let bannerID = "pill"
    private var activity: Activity<SilentActivity>?
    private var next: PillState?, last: PillState?
    private var pumping = false

    /// Call while Silent is in front: iOS only lets a Live Activity start there.
    func start() {
        guard Settings.surface == .island, activity?.activityState != .active else { return }
        for old in Activity<SilentActivity>.activities { Task { await old.end(nil, dismissalPolicy: .immediate) } }
        do {
            activity = try Activity.request(attributes: SilentActivity(), content: ActivityContent(state: .init(), staleDate: nil))
            Log.add("island: up")
        } catch { Log.add("island: \(error.localizedDescription)") }
    }

    func show(_ s: PillState) {
        guard Settings.surface != .window, s != last, s != next else { return }
        next = s
        guard !pumping else { return }
        pumping = true
        Task {
            // Live words can change on every reply: send the newest at most four times a second.
            while let s = next { next = nil; await send(s); last = s; try? await Task.sleep(for: .seconds(0.25)) }
            pumping = false
        }
    }

    func stop() {
        next = nil; last = nil
        clearBanner()
        guard let a = activity else { return }
        activity = nil
        Task { await a.end(nil, dismissalPolicy: .immediate) }
    }

    private func send(_ s: PillState) async {
        switch Settings.surface {
        case .island:
            guard let a = activity else { return }
            let content = ActivityContent(state: SilentActivity.ContentState(kind: "\(s.kind)", text: s.text, tag: s.tag), staleDate: nil)
            // An alert opens the island wide, so a whole phrase fits. Only when words first appear and when they are final.
            let opens = !s.text.isEmpty && ((last?.text ?? "").isEmpty || (s.kind != last?.kind && s.kind != .waiting))
            await a.update(content, alertConfiguration: opens ? AlertConfiguration(title: "Silent", body: "Silent", sound: .named("silence.caf")) : nil)
        case .banner:
            guard !s.text.isEmpty, s.kind != .waiting else { clearBanner(); return }
            guard UIApplication.shared.applicationState != .active else { return }
            let n = UNMutableNotificationContent()
            n.title = s.text
            n.body = s.tag.isEmpty ? (s.kind == .done ? "✓" : "Silent") : "✓ " + s.tag
            do { try await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: Self.bannerID, content: n, trigger: nil)) }
            catch { Log.add("banner: \(error.localizedDescription)") }
        case .window: break
        }
    }

    private func clearBanner() {
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [Self.bannerID])
    }

    /// Settings > Try it: a whole made-up command on the chosen surface over the Home Screen. No PC and no camera needed.
    func demo() async {
        if Settings.surface == .banner { _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert]) }
        let task = UIApplication.shared.beginBackgroundTask(expirationHandler: nil)
        start()
        UIApplication.shared.perform(NSSelectorFromString("suspend"))
        try? await Task.sleep(for: .seconds(1.5))
        for s in [PillState(kind: .listening, text: "Reading lips…"), PillState(kind: .listening, text: "open"),
                  PillState(kind: .listening, text: "open insta"), PillState(kind: .reading, text: "open instagram"),
                  PillState(kind: .done, text: "open instagram", tag: "Opening"), PillState(kind: .waiting),
                  PillState(kind: .listening, text: "change the shape and the color"),
                  PillState(kind: .done, text: "change the shape and the color", tag: "Done"), PillState(kind: .waiting)] {
            show(s)
            try? await Task.sleep(for: .seconds(1.4))
        }
        stop()
        UIApplication.shared.endBackgroundTask(task)
    }
}
