#if DEBUG
import AVKit
import AppIntents
import SwiftUI
import UIKit

/// Throwaway experiment: is the Picture in Picture window see-through, does glass bend what is behind it, how does it resize?
final class PipLab: NSObject, AVPictureInPictureControllerDelegate {
    static let shared = PipLab()
    var c: AVPictureInPictureController?
    let host = AVPictureInPictureVideoCallViewController()
    let mode = UserDefaults.standard.string(forKey: "lab") ?? "clear"

    func go(_ src: UIView) {
        guard c == nil else { return }
        try? AVAudioSession.sharedInstance().setCategory(.playback, options: .mixWithOthers)
        try? AVAudioSession.sharedInstance().setActive(true)
        host.preferredContentSize = CGSize(width: 800, height: 200)
        host.view.backgroundColor = .clear; host.view.isOpaque = false
        let row = UIStackView(); row.distribution = .fillEqually; row.spacing = 20; row.translatesAutoresizingMaskIntoConstraints = false
        var fx: [UIVisualEffect?] = [nil, UIBlurEffect(style: .systemUltraThinMaterial)]
        if #available(iOS 26.0, *) { fx += [UIGlassEffect(style: .regular), UIGlassEffect(style: .clear)] }
        for f in fx {
            let v = UIVisualEffectView(effect: f)
            if f == nil { v.backgroundColor = UIColor.red.withAlphaComponent(0.4) }
            if #available(iOS 26.0, *) { v.cornerConfiguration = .capsule() } else { v.layer.cornerRadius = 20; v.clipsToBounds = true }
            row.addArrangedSubview(v)
        }
        host.view.addSubview(row)
        NSLayoutConstraint.activate([row.leadingAnchor.constraint(equalTo: host.view.leadingAnchor, constant: 15), row.trailingAnchor.constraint(equalTo: host.view.trailingAnchor, constant: -15),
            row.topAnchor.constraint(equalTo: host.view.topAnchor, constant: 15), row.bottomAnchor.constraint(equalTo: host.view.bottomAnchor, constant: -15)])
        c = AVPictureInPictureController(contentSource: .init(activeVideoCallSourceView: src, contentViewController: host))
        c!.delegate = self
        c!.canStartPictureInPictureAutomaticallyFromInline = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { self.c!.startPictureInPicture() }
    }

    func dump(_ v: UIView, _ d: Int = 0) {
        print("LAB", String(repeating: " ", count: d), type(of: v), v.frame, "bg", v.backgroundColor?.description ?? "nil", "opaque", v.isOpaque, "layer", type(of: v.layer))
        for s in v.subviews { dump(s, d + 1) }
    }

    func pictureInPictureControllerDidStartPictureInPicture(_ p: AVPictureInPictureController) {
        print("LAB started")
        var top: UIView = host.view
        while let s = top.superview { top = s }
        dump(top)
        for m in ["_controlsStyle", "controlsStyle"] { print("LAB responds", m, p.responds(to: NSSelectorFromString(m))) }
        var n: UInt32 = 0
        if let l = class_copyMethodList(AVPictureInPictureController.self, &n) { print("LAB methods", (0..<Int(n)).map { NSStringFromSelector(method_getName(l[$0])) }.filter { $0.hasPrefix("set") || $0.contains("ackground") || $0.contains("ransparen") }) }
        if mode != "opaque" { var v: UIView? = host.view; while let x = v { x.backgroundColor = .clear; x.isOpaque = false; x.layer.backgroundColor = nil; v = x.superview } }
        UIApplication.shared.perform(NSSelectorFromString("suspend"))
        if mode.hasPrefix("open") { DispatchQueue.main.asyncAfter(deadline: .now() + 4) { self.openTest() } }
        guard mode == "resize" else { return }
        for (i, r) in [4.0, 2, 6, 12, 20, 40, 80, 4].enumerated() {
            DispatchQueue.main.asyncAfter(deadline: .now() + 3 + Double(i) * 2) {
                self.host.preferredContentSize = CGSize(width: 200 * r, height: 200)
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { print("LAB ratio", r, "size", self.host.view.bounds.size) }
            }
        }
    }
    /// Can the app open another one while it is behind the Home Screen with its window floating?
    func openTest() {
        print("LAB state", UIApplication.shared.applicationState.rawValue)
        let url = URL(string: mode.hasSuffix("web") ? "https://maps.apple.com/?q=cafe" : "maps://")!
        if mode.hasPrefix("open-app") { UIApplication.shared.open(url) { print("LAB UIApplication.open", $0) } }
        if mode.hasPrefix("open-ls") {
            let c = NSClassFromString("LSApplicationWorkspace") as? NSObject.Type
            let w = c?.perform(NSSelectorFromString("defaultWorkspace"))?.takeUnretainedValue() as? NSObject
            let r = w?.perform(NSSelectorFromString("openApplicationWithBundleID:"), with: "com.apple.Maps")
            print("LAB LSApplicationWorkspace", w != nil, r != nil)
        }
        if mode.hasPrefix("open-intent") {
            Task { do { let r = try await OpenURLIntent(url).perform(); print("LAB OpenURLIntent", type(of: r)) } catch { print("LAB OpenURLIntent error", error) } }
        }
    }

    func pictureInPictureController(_ c: AVPictureInPictureController, failedToStartPictureInPictureWithError e: Error) { print("LAB failed", e) }
}

struct PipLabView: UIViewRepresentable {
    func makeUIView(context: Context) -> UIView {
        let v = UIView(); v.backgroundColor = .systemTeal
        let mode = PipLab.shared.mode
        if mode == "demo" { Task { await PillSurface.shared.demo() }; return v }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { PipLab.shared.go(v) }
        return v
    }
    func updateUIView(_ v: UIView, context: Context) {}
}
#endif
