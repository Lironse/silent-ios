import ActivityKit
import UIKit

/// Shows the pill's words in the Dynamic Island while another app is in front. iOS draws the capsule and animates its size;
/// ios/SilentWidgets fills it. The camera still needs the Picture in Picture window, which then shrinks to a thin line
/// (PillWindow.thin). Without a Dynamic Island, or with Live Activities turned off, the window shows the words itself.
@MainActor
final class Island {
    static let shared = Island()
    private var activity: Activity<SilentActivity>?
    private var next: PillState?, last: PillState?
    private var pumping = false
    private var playing = false   // the demo is on: leaving the app must not end it

    /// The camera cut-out is an island when the top safe area is this tall (47 or less with a notch).
    private static var exists: Bool {
        let top = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows).map(\.safeAreaInsets.top).max() ?? 0
        // 0: a cold start, before the first layout. Rather try the island than miss it.
        return UIDevice.current.userInterfaceIdiom == .phone && (top == 0 || top >= 51)
    }

    /// True when the island shows the words. Call while Silent is in front: iOS only lets a Live Activity start there.
    func start() -> Bool {
        if activity?.activityState == .active { return true }
        guard Self.exists else { Log.add("island: none on this device"); return false }
        for old in Activity<SilentActivity>.activities { Task { await old.end(nil, dismissalPolicy: .immediate) } }
        do {
            activity = try Activity.request(attributes: SilentActivity(), content: ActivityContent(state: .init(), staleDate: nil))
            last = nil
            Log.add("island: up")
            return true
        } catch { Log.add("island: \(error.localizedDescription)"); return false }
    }

    func show(_ s: PillState) {
        guard activity != nil, s != (next ?? last) else { return }
        next = s
        guard !pumping else { return }
        pumping = true
        Task {
            // Live words can change on every reply: send the newest at most four times a second.
            while let s = next { next = nil; last = s; await send(s); try? await Task.sleep(for: .seconds(0.25)) }
            pumping = false
        }
    }

    func stop() {
        guard !playing else { return }
        next = nil; last = nil; shown = nil
        guard let a = activity else { return }
        activity = nil
        Task { await a.end(nil, dismissalPolicy: .immediate) }
    }

    private var shown: PillState?

    private func send(_ s: PillState) async {
        guard let a = activity else { return }
        // An alert opens the island wide, so a whole phrase fits. Only when words first appear and when they are final.
        let opens = !s.text.isEmpty && s.kind != .waiting && ((shown?.text ?? "").isEmpty || s.kind != shown?.kind)
        shown = s
        await a.update(ActivityContent(state: SilentActivity.ContentState(kind: "\(s.kind)", text: s.text, tag: s.tag), staleDate: nil),
                       alertConfiguration: opens ? AlertConfiguration(title: "Silent", body: "Silent", sound: .named("silence.caf")) : nil)
    }

    /// Settings > Try it: a whole made-up command over the Home Screen. No PC and no camera needed.
    func demo() async {
        guard !playing else { return }
        playing = true
        let task = UIApplication.shared.beginBackgroundTask(expirationHandler: nil)
        _ = start()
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
        playing = false
        stop()
        UIApplication.shared.endBackgroundTask(task)
    }
}
