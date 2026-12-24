import AVKit
import UIKit

/// The pill floating over other apps: a video-call Picture in Picture window whose content is a PillView, not video.
/// iOS only lets it start while Silent is in front; after that it stays up over any app and the camera keeps running.
final class PillWindow: NSObject, AVPictureInPictureControllerDelegate {
    weak var sourceView: UIView?
    /// The user closed the window (X) or tapped it to return to Silent.
    var onClosedByUser: (() -> Void)?
    let pill = PillView()
    /// Whether iOS shows what is behind the window where the content is clear. NOT PROVEN YET: PipLab.swift tests it.
    static let seeThrough = false
    private var controller: AVPictureInPictureController?
    private var starting: ((Bool) -> Void)?
    private var attempt = 0
    private var stopping = false
    private var willStart = false

    var isActive: Bool { controller?.isPictureInPictureActive ?? false }
    var isStarting: Bool { starting != nil }

    /// Calls back once: true when the window is up. Waits for the app's window and for iOS to say PiP is possible.
    func start(_ done: @escaping (Bool) -> Void) {
        Log.add("pill window: asked for")
        if isActive { done(true); return }
        starting?(false)
        starting = done
        attempt += 1
        guard AVPictureInPictureController.isPictureInPictureSupported() else { finish(false, "not supported on this device"); return }
        poll(attempt, tries: 0)
    }

    func stop() {
        starting = nil
        attempt += 1
        guard let c = controller else { return }
        c.canStartPictureInPictureAutomaticallyFromInline = false
        if c.isPictureInPictureActive { stopping = true; c.stopPictureInPicture() } else { controller = nil; releaseAudio() }
    }

    private func poll(_ id: Int, tries: Int) {
        guard id == attempt, starting != nil else { return }
        if tries > 40 { finish(false, "iOS never said it was possible (4 s)"); return }
        if controller == nil, let v = sourceView, v.window != nil { build(v) }
        if let c = controller, UIApplication.shared.applicationState == .active, c.isPictureInPicturePossible {
            request(id, c, tries: 1)
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in self?.poll(id, tries: tries + 1) }
    }

    /// iOS can drop a start request without telling the delegate, so ask a few times before giving up.
    private func request(_ id: Int, _ c: AVPictureInPictureController, tries: Int) {
        // One beat first: a request made before the new window has been laid out is one of those it drops.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
            guard let self, id == self.attempt, self.starting != nil else { return }
            Log.add("pill window: request \(tries), possible \(c.isPictureInPicturePossible)")
            c.startPictureInPicture()
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
                guard let self, id == self.attempt, self.starting != nil, !self.willStart else { return }
                if tries < 3 { self.request(id, c, tries: tries + 1) } else { self.finish(false, "start requests were ignored") }
            }
        }
    }

    private func build(_ source: UIView) {
        do {  // PiP needs a playback session; mixing keeps the user's music playing
            try AVAudioSession.sharedInstance().setCategory(.playback, options: .mixWithOthers)
            try AVAudioSession.sharedInstance().setActive(true)
        } catch { Log.add("audio session: \(error.localizedDescription)") }
        let host = AVPictureInPictureVideoCallViewController()
        if Self.seeThrough {  // a wide, invisible stage; the pill grows and shrinks inside it
            host.preferredContentSize = CGSize(width: 720, height: 120)
            host.view.backgroundColor = .clear
        } else {  // the window itself is the pill, so it has to change shape with the words
            host.view.backgroundColor = PillView.dark
            pill.fills = true
            pill.onResize = { [weak host] s in
                guard let host, s.height > 0 else { return }
                host.preferredContentSize = CGSize(width: 120 * min(8, max(1, s.width / s.height)), height: 120)
            }
            host.preferredContentSize = CGSize(width: 120, height: 120)
        }
        pill.translatesAutoresizingMaskIntoConstraints = false
        host.view.addSubview(pill)
        NSLayoutConstraint.activate([
            pill.topAnchor.constraint(equalTo: host.view.topAnchor), pill.bottomAnchor.constraint(equalTo: host.view.bottomAnchor),
            pill.leadingAnchor.constraint(equalTo: host.view.leadingAnchor), pill.trailingAnchor.constraint(equalTo: host.view.trailingAnchor),
        ])
        let c = AVPictureInPictureController(contentSource: .init(activeVideoCallSourceView: source, contentViewController: host))
        c.canStartPictureInPictureAutomaticallyFromInline = true  // second chance if the app leaves before start succeeds
        c.delegate = self
        controller = c
        willStart = false
    }

    private func finish(_ ok: Bool, _ why: String) {
        Log.add("pill window: \(ok ? "up" : "failed"), \(why)")
        let cb = starting
        starting = nil
        if !ok { controller?.canStartPictureInPictureAutomaticallyFromInline = false; controller = nil; releaseAudio() }
        cb?(ok)
    }

    private func releaseAudio() { try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation) }

    // MARK: delegate

    func pictureInPictureControllerWillStartPictureInPicture(_ c: AVPictureInPictureController) {
        Log.add("pill window: starting")
        willStart = true
    }

    func pictureInPictureControllerDidStartPictureInPicture(_ c: AVPictureInPictureController) {
        DispatchQueue.main.async {
            let s = self.pill.bounds.size
            self.finish(true, "size \(Int(s.width))x\(Int(s.height))")
        }
    }

    func pictureInPictureController(_ c: AVPictureInPictureController, failedToStartPictureInPictureWithError error: Error) {
        DispatchQueue.main.async { self.finish(false, error.localizedDescription) }
    }

    func pictureInPictureControllerDidStopPictureInPicture(_ c: AVPictureInPictureController) {
        DispatchQueue.main.async {
            let mine = self.stopping
            self.stopping = false
            guard self.controller === c else { return }
            self.controller = nil
            self.releaseAudio()
            Log.add("pill window: closed\(mine ? "" : " by the user or iOS")")
            if !mine { self.onClosedByUser?() }
        }
    }

    func pictureInPictureController(_ c: AVPictureInPictureController,
                                    restoreUserInterfaceForPictureInPictureStopWithCompletionHandler done: @escaping (Bool) -> Void) { done(true) }
}
