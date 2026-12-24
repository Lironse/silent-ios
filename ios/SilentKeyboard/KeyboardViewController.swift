import UIKit

/// The Silent keyboard. iOS gives a keyboard no camera and no microphone, so this one only asks: the Silent app (floating
/// pill, camera on) reads your lips and the PC server hands the words back, and they are typed at the cursor here.
/// Needs "Allow Full Access" (network) and the PC link (copy it, then tap "Paste link" once).
final class KeyboardViewController: UIInputViewController {
    private let status = UILabel()
    private let mic = UIButton(type: .system)
    private let link = UIButton(type: .system)
    private var job: Task<Void, Never>?

    private static let linkKey = "serverURL"
    private var serverURL: String {
        get { UserDefaults.standard.string(forKey: Self.linkKey) ?? "" }
        set { UserDefaults.standard.set(newValue.trimmingCharacters(in: .whitespacesAndNewlines), forKey: Self.linkKey) }
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.heightAnchor.constraint(equalToConstant: 226).isActive = true

        status.font = .preferredFont(forTextStyle: .callout)
        status.textColor = .secondaryLabel
        status.textAlignment = .center
        status.numberOfLines = 3
        status.adjustsFontSizeToFitWidth = true
        status.minimumScaleFactor = 0.8

        setBusy(false)
        mic.addTarget(self, action: #selector(tapMic), for: .touchUpInside)

        style(link, title: "Paste link")
        link.addTarget(self, action: #selector(pasteLink), for: .touchUpInside)

        let globe = key("globe", "Next keyboard", #selector(handleInputModeList(from:with:)), events: .allTouchEvents)
        globe.isHidden = !needsInputModeSwitchKey
        let space = UIButton(type: .system)
        style(space, title: "space")
        space.addTarget(self, action: #selector(tapSpace), for: .touchUpInside)
        let del = key("delete.left", "Delete", #selector(tapDelete))
        let ret = key("return", "Return", #selector(tapReturn))

        let bottom = UIStackView(arrangedSubviews: [globe, link, space, del, ret])
        bottom.spacing = 6
        bottom.distribution = .fill
        space.setContentHuggingPriority(.init(1), for: .horizontal)  // the space bar takes whatever width is left
        link.setContentHuggingPriority(.required, for: .horizontal)
        for b in [globe, del, ret] { b.widthAnchor.constraint(equalToConstant: 48).isActive = true }

        let col = UIStackView(arrangedSubviews: [status, mic, bottom])
        col.axis = .vertical
        col.spacing = 14
        col.alignment = .center
        col.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(col)
        NSLayoutConstraint.activate([
            col.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 10),
            col.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -10),
            col.topAnchor.constraint(equalTo: view.topAnchor, constant: 14),
            bottom.leadingAnchor.constraint(equalTo: col.leadingAnchor),
            bottom.trailingAnchor.constraint(equalTo: col.trailingAnchor),
            bottom.heightAnchor.constraint(equalToConstant: 46),
            status.leadingAnchor.constraint(equalTo: col.leadingAnchor),
            status.trailingAnchor.constraint(equalTo: col.trailingAnchor),
        ])
        refreshIdle()
    }

    private static let accent = UIColor(red: 0, green: 0.4, blue: 0.8, alpha: 1)  // white words on it: 5.6 : 1

    /// Keys stay flat: from iOS 26 the keyboard itself is a sheet of glass, and glass on glass turns muddy. Only the one
    /// button that matters is made of it.
    private func style(_ b: UIButton, title: String? = nil, symbol: String? = nil) {
        var c = UIButton.Configuration.filled()
        c.title = title
        c.image = symbol.flatMap { UIImage(systemName: $0) }
        c.baseBackgroundColor = .tertiarySystemFill
        c.baseForegroundColor = .label
        c.cornerStyle = .fixed
        if #available(iOS 26.0, *) { c.background.cornerRadius = 14 } else { c.background.cornerRadius = 8 }
        b.configuration = c
    }

    private func key(_ symbol: String, _ name: String, _ action: Selector, events: UIControl.Event = .touchUpInside) -> UIButton {
        let b = UIButton(type: .system)
        style(b, symbol: symbol)
        b.accessibilityLabel = name
        b.addTarget(self, action: action, for: events)
        return b
    }

    private func refreshIdle() {
        if !hasFullAccess { setStatus("Turn on Allow Full Access: Settings > General > Keyboard > Keyboards > Silent.") }
        else if KeyboardRelay.url(serverURL, path: "/") == nil { setStatus("Copy your PC link in Silent's settings, then tap Paste link.") }
        else { setStatus("Press Mouth it, then say your words without sound.") }
        link.isHidden = KeyboardRelay.url(serverURL, path: "/") != nil && hasFullAccess
    }

    private func setStatus(_ s: String) { status.text = s }

    private func setBusy(_ busy: Bool) {
        var c: UIButton.Configuration
        if #available(iOS 26.0, *) { c = busy ? .glass() : .prominentGlass() } else { c = busy ? .gray() : .filled() }
        c.cornerStyle = .capsule
        c.image = UIImage(systemName: busy ? "xmark" : "mouth.fill")
        c.imagePadding = 10
        var name = AttributeContainer()
        name.font = .preferredFont(forTextStyle: .title3).bold
        if !busy {
            name.foregroundColor = UIColor.white
            c.baseBackgroundColor = Self.accent
            c.baseForegroundColor = .white
            c.imageColorTransformer = UIConfigurationColorTransformer { _ in .white }
        }
        c.attributedTitle = AttributedString(busy ? "Cancel" : "Mouth it", attributes: name)
        c.contentInsets = NSDirectionalEdgeInsets(top: 18, leading: 34, bottom: 18, trailing: 34)
        mic.configuration = c
    }

    @objc private func pasteLink() {
        guard hasFullAccess else { refreshIdle(); return }
        if let s = UIPasteboard.general.string, KeyboardRelay.url(s, path: "/") != nil { serverURL = s }
        else { setStatus("The clipboard has no PC link. Copy it from Silent's settings first.") }
        refreshIdle()
    }

    @objc private func tapSpace() { textDocumentProxy.insertText(" ") }
    @objc private func tapDelete() { textDocumentProxy.deleteBackward() }
    @objc private func tapReturn() { textDocumentProxy.insertText("\n") }

    @objc private func tapMic() {
        if job != nil { job?.cancel(); return }
        guard hasFullAccess, KeyboardRelay.url(serverURL, path: "/") != nil else { refreshIdle(); return }
        setBusy(true)
        job = Task { [weak self] in
            await self?.read()
            await MainActor.run { [weak self] in
                self?.job = nil
                self?.setBusy(false)
            }
        }
    }

    // MARK: one reading

    private func get(_ path: String, _ query: [String: String] = [:], post: Bool = false, timeout: TimeInterval = 30) async throws -> Data {
        guard let url = KeyboardRelay.url(serverURL, path: path, query: query) else { throw URLError(.badURL) }
        var req = URLRequest(url: url, timeoutInterval: timeout)
        if post { req.httpMethod = "POST" }
        return try await URLSession.shared.data(for: req).0
    }

    private func read() async {
        await MainActor.run { setStatus("Starting…") }
        let id: Int
        do {
            let a = KeyboardRelay.armed(try await get("/api/kb/arm", post: true, timeout: 10))
            guard let got = a.id else { await MainActor.run { setStatus(KeyboardRelay.message(for: a.error)) }; return }
            id = got
        } catch {
            await MainActor.run { setStatus("Can't reach the PC. Is run-phone.bat running?") }
            return
        }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        var seen = 0
        let started = Date()
        while !Task.isCancelled, Date().timeIntervalSince(started) < 90 {
            let r: KeyboardRelay.Reply
            do {
                guard let got = KeyboardRelay.reply(try await get("/api/kb/result", ["id": "\(id)", "seen": "\(seen)", "timeout": "15"], timeout: 25)) else {
                    await MainActor.run { setStatus("The PC lost this request. Try again.") }
                    return
                }
                r = got
            } catch {
                if Task.isCancelled { break }
                try? await Task.sleep(nanoseconds: 700_000_000)
                continue
            }
            seen = r.rev
            if r.done {
                await MainActor.run { finish(r) }
                return
            }
            await MainActor.run {
                setStatus(!r.taken ? "Waiting for Silent…" : r.text.isEmpty ? "Mouth your words…" : r.text)
            }
        }
        await MainActor.run { setStatus(Task.isCancelled ? "Cancelled" : "Timed out. Try again.") }
        _ = try? await get("/api/kb/result", ["id": "\(id)", "timeout": "0"], timeout: 5)
    }

    private func finish(_ r: KeyboardRelay.Reply) {
        if !r.error.isEmpty { setStatus(KeyboardRelay.message(for: r.error)); UINotificationFeedbackGenerator().notificationOccurred(.warning); return }
        let text = KeyboardRelay.insertion(r.text, after: textDocumentProxy.documentContextBeforeInput)
        guard !text.isEmpty else { setStatus("Didn't catch that. Try again."); return }
        textDocumentProxy.insertText(text)
        setStatus("Typed. Press Mouth it for more.")
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
}

private extension UIFont {
    var bold: UIFont { fontDescriptor.withSymbolicTraits(.traitBold).map { UIFont(descriptor: $0, size: 0) } ?? self }
}
