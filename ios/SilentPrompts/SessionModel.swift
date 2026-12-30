import SwiftUI
import UIKit

enum Phase { case idle, connecting, listening, recording, reading, done, failed }

/// One command: camera on, wait for the mouth to move, stream frames to the PC, show the words as they appear, and act
/// when the mouth stops. Two ways in:
/// - the Action Button's shortcut (`runFromIntent`): the pill floats over other apps and the shortcut opens the result;
/// - Silent opened by hand: the same pill inside the app, which opens the result itself.
/// All state is touched on the main thread; camera frames are analysed on the camera queue and hopped over.
final class SessionModel: ObservableObject {
    static let shared = SessionModel()

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var hint = ""
    @Published private(set) var action: AppTarget?   // the app the phrase named
    @Published private(set) var opened = false       // false + action set = low confidence, waiting for a tap
    @Published private(set) var candidates: [LearnedApp] = []  // App Store matches for an app name we don't know, waiting for a tap
    @Published private(set) var debug = ""           // one line of connection facts, shown small at the bottom
    @Published private(set) var fillLight = false    // dark room and Silent is in front: the screen goes white as a lamp
    @Published private(set) var overlay = false      // the pill floats (or is about to) instead of living in the app
    @Published private(set) var pill = PillState() {
        didSet {
            window.pill.state = pill
            guard overlay, pill != oldValue else { return }
            MainActor.assumeIsolated { Island.shared.show(pill) }
        }
    }

    let window = PillWindow()
    private let camera = CameraService()
    private let client = ServerClient()
    private let tracker = FaceTracker()
    private var lowLight = LowLight()
    private var savedBrightness: CGFloat?

    private var text = "" { didSet { if text != oldValue { textChanged = CACurrentMediaTime() } } }
    private var textChanged: TimeInterval = 0
    private var preroll: [AnalysedFrame] = []
    private var frames: [AnalysedFrame] = []
    private var sent = 0
    private var nextT: TimeInterval = 0
    private var openHist: [Double] = []
    private var lastMotion: TimeInterval = 0
    private var wsOpen = false, startSent = false, endWaiting = false
    private var readingRun = 0
    private var framesSent = 0, received = 0, lastKind = "-", lastError = ""

    private var lastFrameAt: TimeInterval = 0
    private var analysing = false   // off while the pill only stands by: frames are dropped unread
    private var idleTimer: DispatchWorkItem?, connectTimer: DispatchWorkItem?, standbyTimer: DispatchWorkItem?, deadline: DispatchWorkItem?
    private var waiter: CheckedContinuation<URL, Error>?
    private var lookupRun = 0, lookedUp = ""   // which App Store search is current, and the app name it was for
    private var alone = false       // the press came from the Silent action, which opens apps and answers by itself
    /// The keyboard's request being read, if any (see KeyboardLink.swift). Free text instead of an app command.
    private(set) var dictationID: Int?
    var keyboardStandby = false   // the pill is up only to wait for the keyboard

    // A command is a couple of seconds: stop after 0.8 s of stillness (same as the server), never run past 6 s.
    private let frameStep = 1.0 / 25, chunk = 10, minFrames = 12, motionThreshold = 0.04
    private var maxFrames: Int { dictationID == nil ? 150 : 250 }          // typing text runs longer than a command
    private var stillAfter: Double { dictationID == nil ? 0.8 : 1.2 }
    private let earlyStill = 0.4      // enough stillness when the live words already spell a whole command
    private let intentLimit = 26.0    // iOS ends a shortcut action after about 30 s

    private init() {
        camera.onFrame = { [weak self] px, t in
            guard let self else { return }
            guard self.analysing else { DispatchQueue.main.async { self.lastFrameAt = CACurrentMediaTime() }; return }
            let f = self.tracker.analyse(px)
            DispatchQueue.main.async { self.lastFrameAt = CACurrentMediaTime(); self.handle(f, t) }
        }
        client.onMessage = { [weak self] m in DispatchQueue.main.async { self?.receive(m) } }
        client.onOpen = { [weak self] in DispatchQueue.main.async { self?.connected() } }
        client.onClose = { [weak self] why in
            DispatchQueue.main.async {
                guard let self, self.busy else { return }
                self.lastError = why
                self.updateDebug()
                self.fail(self.wsOpen ? "Lost the PC: \(why)" : "Can't reach the PC: \(why)")
            }
        }
        window.onClosedByUser = { [weak self] in
            guard let self else { return }
            self.overlay = false
            // Tapping the window brings Silent back and the session carries on there; closing it (X) ends everything.
            if UIApplication.shared.applicationState == .background { self.end("Cancelled") }
        }
    }

    #if DEBUG && targetEnvironment(simulator)
    /// The simulator has no camera: make up a face whose mouth moves for 2 s and then stops (ios/fake_pc.py reads it).
    private func fakeCamera() {
        let points: [[Double]] = [[130, 180], [190, 180], [160, 215], [160, 245]], t0 = CACurrentMediaTime()
        phase = .listening
        Timer.scheduledTimer(withTimeInterval: 1.0 / 30, repeats: true) { [weak self] timer in
            let t = CACurrentMediaTime()
            guard let self, t - t0 < 20 else { timer.invalidate(); return }
            self.lastFrameAt = t
            guard self.busy else { return }
            self.handle(AnalysedFrame(jpeg: "", points: points, lipOpen: t - t0 < 2.5 && t - t0 > 0.5 ? 0.3 + 0.2 * sin(t * 12) : 0.1), t)
        }
    }
    #endif

    private var busy: Bool { [.connecting, .listening, .recording, .reading].contains(phase) }

    /// The pill is up with a live camera, so a command can start without Silent coming to the front.
    var isWarm: Bool { window.isActive && CACurrentMediaTime() - lastFrameAt < 1 }

    // MARK: ways in and out

    /// Must stay on the main actor: a plain async method would run on a background thread, and building the pill window
    /// there crashes the app.
    @MainActor
    func runFromIntent(alone: Bool = false) async throws -> URL {
        Log.add("button pressed, \(isWarm ? "pill already up" : "starting from scratch")")
        answer(.failure(SilentError(message: "Started again")))
        return try await withCheckedThrowingContinuation { c in
            waiter = c
            self.alone = alone
            let d = DispatchWorkItem { [weak self] in self?.fail("The PC took too long") }
            deadline = d
            DispatchQueue.main.asyncAfter(deadline: .now() + intentLimit, execute: d)
            postDictation(error: "Cancelled")  // a command takes over from a keyboard reading
            if isWarm, busy { cancelWork() }
            begin()
            guard phase != .failed else { return }  // no server link yet: stay in Silent
            overlay = true
            window.thin = Island.shared.start()
            window.start { [weak self] ok in
                guard let self else { return }
                if ok { self.leaveScreen() } else { self.overlay = false }  // no window: carry on inside the app
            }
        }
    }

    /// The Silent action's second half: open the app that was read, or answer the words, with no shortcut to build.
    @MainActor
    func finishAlone(_ url: URL) async throws {
        if let app = action {
            guard AppOpener.open(app) else {
                show(.problem, "Couldn't open \(app.name)")
                throw SilentError(message: "Couldn't open \(app.name). Is it installed?")
            }
            return
        }
        standbyTimer?.cancel()
        show(.reading, "Thinking…")
        do {
            let said = try await Answer.ask(text)
            Log.add("answered on the phone")
            show(.done, said)
            settle(after: max(5, Double(said.count) / 14))  // time to read it
        } catch {
            show(.problem, "No answer")
            settle()
            throw error
        }
    }

    func appCameToFront() {
        if !window.isActive && !window.isStarting { overlay = false }
        if keyboardStandby { return }  // opened by the Start Silent Keyboard shortcut: wait for the keyboard, read nothing
        if phase != .failed || waiter == nil { begin() }
    }

    func appLeft() {
        if window.isActive || window.isStarting { return }
        end("Cancelled")
    }

    /// Give the screen back once the pill is up. iOS has no public call for this; `suspend` is the Home gesture.
    /// Fine in a sideloaded app, not in the App Store.
    private func leaveScreen() {
        guard UIApplication.shared.applicationState != .background else { return }
        let s = NSSelectorFromString("suspend")
        if UIApplication.shared.responds(to: s) { UIApplication.shared.perform(s) } else { Log.add("can't leave the screen on this iOS") }
    }

    private func answer(_ r: Result<URL, Error>) {
        deadline?.cancel()
        let w = waiter
        waiter = nil
        w?.resume(with: r)
    }

    private func end(_ why: String) {
        cancelWork()
        standbyTimer?.cancel()
        analysing = false
        camera.stop()
        window.stop()
        overlay = false
        phase = .idle
        keyboardStandby = false
        lowLight.reset(); tracker.lift = false; camera.setLowLight(false)
        updateLight()
        show(.waiting, "Paused")
        MainActor.assumeIsolated { Island.shared.stop() }
        postDictation(error: why)
        answer(.failure(SilentError(message: why)))
    }

    private func cancelWork() {
        idleTimer?.cancel(); connectTimer?.cancel()
        client.close()
        if busy { phase = .idle }
    }

    /// After a command: keep the pill and the camera for the next press, or put both away.
    private func settle(after pause: Double = 1.8) {
        cancelWork()
        analysing = false
        standbyTimer?.cancel()
        updateLight()
        guard overlay else { lowLight.reset(); tracker.lift = false; camera.setLowLight(false); camera.stop(); return }
        let minutes = keyboardWaiting ? max(Settings.stayMinutes, 30) : Settings.stayMinutes
        after(pause) { [weak self] in
            guard let self, self.overlay, !self.busy else { return }
            guard minutes > 0 else { self.end("Done"); return }
            self.show(.waiting, self.keyboardWaiting ? "Ready for the keyboard" : "")
            if self.keyboardWaiting { KeyboardLink.shared.ensureRunning(self) }
            self.after(Double(minutes) * 60) { [weak self] in if let self, !self.busy { self.end("Done") } }
        }
    }

    private func after(_ s: Double, _ f: @escaping () -> Void) {
        let w = DispatchWorkItem(block: f)
        standbyTimer = w
        DispatchQueue.main.asyncAfter(deadline: .now() + s, execute: w)
    }

    // MARK: one command

    func begin() {
        if busy { return }
        standbyTimer?.cancel()
        reset()
        guard let ep = Settings.endpoints() else { fail("Add your PC link in Settings"); return }
        phase = .connecting
        show(.waiting, "Starting…")
        client.connect(ep.ws)
        if dictationID == nil { Task { await ServerClient.ensurePhrases(api: ep.api, phrases: AppCommands.phrases(learned: LearnedStore.shared.all)) } }
        analysing = true
        #if DEBUG && targetEnvironment(simulator)
        if CommandLine.arguments.contains("-button") { fakeCamera(); return }
        #endif
        // Listening starts as soon as the camera runs; frames wait here until the PC answers.
        camera.start { [weak self] err in
            guard let self, self.phase == .connecting else { return }
            if let err { self.fail(err); return }
            self.phase = .listening
            self.show(.listening)
            let w = DispatchWorkItem { [weak self] in if self?.phase == .listening { self?.fail("Nothing seen") } }
            self.idleTimer = w
            DispatchQueue.main.asyncAfter(deadline: .now() + 10, execute: w)
        }
        let w = DispatchWorkItem { [weak self] in
            guard let self, self.busy else { return }
            if !self.wsOpen { self.fail("Can't reach the PC. Is it running?") } else if self.phase == .connecting { self.fail("The camera didn't start") }
        }
        connectTimer = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 10, execute: w)
    }

    private func reset() {
        preroll = []; frames = []; sent = 0; nextT = 0; openHist = []; lastMotion = 0
        text = ""; hint = ""; action = nil; opened = false; candidates = []; lookupRun += 1
        wsOpen = false; startSent = false; endWaiting = false
        framesSent = 0; received = 0; lastKind = "-"; lastError = ""; debug = ""
        idleTimer?.cancel(); connectTimer?.cancel()
        updateLight()
    }

    private func show(_ kind: PillState.Kind, _ s: String = "", tag: String = "") {
        pill = PillState(kind: kind, text: s, tag: tag)
    }

    private func updateDebug() {
        debug = "PC \(wsOpen ? "connected" : "not connected") · frames sent \(framesSent) · replies \(received) (\(lastKind))"
            + (lastError.isEmpty ? "" : " · \(lastError)")
    }

    private func fail(_ msg: String) {
        guard phase != .failed else { return }
        updateDebug()
        Log.add("failed: \(msg) [\(debug)]")
        phase = .failed
        show(.problem, msg)
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
        settle()
        postDictation(error: msg)
        answer(.failure(SilentError(message: msg)))
    }

    // MARK: frames

    private func handle(_ f: AnalysedFrame?, _ t: TimeInterval) {
        guard phase == .listening || phase == .recording else { return }
        if let f { feedLight(f.luma) }
        guard let f else { if phase == .listening { show(.listening, "Can't see your face") }; return }
        // Mouth moving = the lip opening varied by more than the landmark jitter over the last 6 frames.
        openHist.append(f.lipOpen)
        if openHist.count > 6 { openHist.removeFirst() }
        let range = openHist.max()! - openHist.min()!
        let moving = openHist.count == 6 && range > motionThreshold
        if moving { lastMotion = t }
        if phase == .listening {
            if moving { beginRecording() } else { show(.listening) }
        }

        // Constant 25 fps timeline: extra camera frames are dropped, gaps are filled by repeating the frame.
        if nextT == 0 { nextT = t }
        var slots = 0
        while t >= nextT - 0.004 && slots < 3 { push(f); nextT += frameStep; slots += 1 }
        if t > nextT + 0.2 { nextT = t + frameStep }

        guard phase == .recording else { return }
        show(.listening, text.isEmpty ? "Reading lips…" : text)
        let still = t - lastMotion
        if dictationID == nil, still > earlyStill, let app = AppCommands.exact(text), CACurrentMediaTime() - textChanged > 0.2 {
            Log.add("acted on the live words")
            conclude(text, app, sure: true)
        } else if frames.count >= maxFrames || (still > stillAfter && frames.count >= minFrames) {
            finish()
        }
    }

    // MARK: low light

    /// Dark mouth area for half a second: the camera takes more light (works behind other apps), the mouth crop gets a
    /// mild lift, and when Silent itself is in front the screen turns white at full brightness to light the face.
    /// The white screen cannot be shown behind another app, where only the camera and the lift help.
    private func feedLight(_ luma: Double) {
        if lowLight.feed(luma) {
            Log.add("low light \(lowLight.dark ? "detected" : "over"), mouth brightness \(String(format: "%.2f", luma))")
            camera.setLowLight(lowLight.dark)
            tracker.lift = lowLight.dark
        }
        updateLight()
    }

    private func updateLight() {
        let want = lowLight.dark && busy && !overlay && UIApplication.shared.applicationState == .active
        guard want != fillLight else { return }
        fillLight = want
        if want {
            savedBrightness = UIScreen.main.brightness
            UIScreen.main.brightness = 1
        } else if let b = savedBrightness {
            UIScreen.main.brightness = b
            savedBrightness = nil
        }
    }

    private func push(_ f: AnalysedFrame) {
        if phase == .recording {
            frames.append(f)
            if frames.count - sent >= chunk { flush() }
        } else {
            preroll.append(f)
            if preroll.count > 6 { preroll.removeFirst() }
        }
    }

    private func beginRecording() {
        idleTimer?.cancel()
        phase = .recording
        text = ""
        frames = preroll; preroll = []; sent = 0
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    private func connected() {
        wsOpen = true
        updateDebug()
        if endWaiting { endWaiting = false; sendEnd() } else if phase == .recording, !frames.isEmpty { flush() }
    }

    private func startIfNeeded() {
        if !startSent { startSent = true; client.send(["type": "start", "auto_end": true, "context": "", "snap": dictationID == nil]) }
    }

    private func flush() {
        guard wsOpen else { return }  // kept until the PC answers
        startIfNeeded()
        let part = frames[sent...]
        client.send(["type": "chunk", "frames": part.map(\.jpeg), "landmarks": part.map(\.points)])
        tracker.quality = client.backlog > 100_000 ? 0.5 : 0.7
        framesSent += part.count
        updateDebug()
        sent = frames.count
    }

    /// The mouth stopped before the server's own detector said so: send what is left and ask for the result.
    private func finish() {
        phase = .reading
        watchReading()
        analysing = false
        show(.reading, text.isEmpty ? "Reading lips…" : text)
        if wsOpen { sendEnd() } else { endWaiting = true }
    }

    /// A reading that never comes back must not leave the app busy (and the keyboard refused) for good.
    private func watchReading() {
        let run = readingRun + 1
        readingRun = run
        DispatchQueue.main.asyncAfter(deadline: .now() + 45) { [weak self] in
            guard let self, self.readingRun == run, self.phase == .reading else { return }
            self.fail("The PC took too long")
        }
    }

    private func sendEnd() {
        startIfNeeded()
        let part = frames[sent...]
        client.send(["type": "end", "frames": part.map(\.jpeg), "landmarks": part.map(\.points), "context": ""])
        framesSent += part.count
        updateDebug()
        frames = []; sent = 0
    }


    // MARK: the keyboard

    /// Read lips for the Silent keyboard: the same session as a command, but the words are free text sent back to the
    /// keyboard through the PC (KeyboardLink) instead of an app link.
    @MainActor
    func beginDictation(_ id: Int) {
        guard !busy, dictationID == nil else { KeyboardLink.shared.post(id, text: "", done: true, error: "Silent is busy. Try again."); return }
        Log.add("keyboard asked for a reading")
        dictationID = id
        begin()
    }

    /// The server's reading for a keyboard request: the first message shows, the refined one is typed.
    private func dictated(_ m: [String: Any]) {
        let w = words(m["words"])
        let said = (m["text"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? w.map(\.text).joined(separator: " ")
        if w.isEmpty && said.isEmpty { fail("Didn't catch that"); return }
        text = said
        if m["type"] as? String == "raw" { show(.reading, said); return }
        guard let id = dictationID else { return }
        dictationID = nil
        phase = .done
        Log.add("typed a reading for the keyboard")
        show(.done, said)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        KeyboardLink.shared.post(id, text: said, done: true)
        settle()
    }

    private func postDictation(error: String) {
        guard let id = dictationID else { return }
        dictationID = nil
        KeyboardLink.shared.post(id, text: "", done: true, error: error)
    }

    /// The "Start Silent Keyboard" shortcut: float the pill with the camera on and wait for the keyboard's key.
    /// Reads nothing until the keyboard asks. Like the Action Button command, it needs Silent in front to start.
    @MainActor
    func startKeyboardStandby() async throws {
        Log.add("keyboard standby requested")
        guard Settings.endpoints() != nil else { throw SilentError(message: "Add your PC link in Silent's settings") }
        if isWarm && overlay { keyboardStandby = true; KeyboardLink.shared.ensureRunning(self); return }
        answer(.failure(SilentError(message: "Started again")))
        cancelWork()
        reset()
        keyboardStandby = true
        overlay = true
        window.thin = Island.shared.start()
        analysing = false
        phase = .idle
        show(.waiting, "Starting…")
        camera.start { [weak self] err in if let err { self?.end(err) } }
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
            window.start { [weak self] ok in
                guard let self else { c.resume(); return }
                if ok {
                    self.show(.waiting, "Ready for the keyboard")
                    KeyboardLink.shared.ensureRunning(self)
                    self.after(Double(max(Settings.stayMinutes, 30)) * 60) { [weak self] in if let self, !self.busy { self.end("Done") } }
                    self.leaveScreen()
                } else {
                    self.keyboardStandby = false
                    self.overlay = false
                }
                c.resume()
            }
        }
    }

    /// The keyboard was started from its shortcut, or the user wants it answered after every command.
    private var keyboardWaiting: Bool { keyboardStandby || Settings.keyboardOn }

    /// The pill is up (or coming up), so the keyboard can be answered.
    var canAnswerKeyboard: Bool { keyboardWaiting && overlay && (window.isActive || window.isStarting) }

    // MARK: server messages

    private func words(_ v: Any?) -> [(text: String, conf: Double)] {
        (v as? [[String: Any]] ?? []).compactMap { d in
            guard let t = d["text"] as? String else { return nil }
            return (t, (d["confidence"] as? Double) ?? 1)
        }
    }

    private func receive(_ m: [String: Any]) {
        received += 1
        lastKind = (m["type"] as? String) ?? "?"
        updateDebug()
        guard phase == .recording || phase == .reading else { return }
        switch m["type"] as? String {
        case "stream": live((words(m["committed"]) + words(m["tentative"])).map(\.text))
        case "partial": live(words(m["words"]).map(\.text))
        case "endpoint":  // the server saw the mouth stop and is decoding
            if phase == .recording {
                phase = .reading; watchReading(); analysing = false; frames = []; sent = 0
                show(.reading, text.isEmpty ? "Reading lips…" : text)
            }
        case "raw", "refined":
            if dictationID != nil { dictated(m); return }
            let w = words(m["words"])
            let said = w.map(\.text).joined(separator: " ")
            // Act on the first full reading, already snapped to the command list, without waiting for the refinement.
            if w.isEmpty { fail("Didn't catch that") }
            else if let app = AppCommands.resolve(said, learned: LearnedStore.shared.all) { conclude(said, app, sure: (w.map(\.conf).min() ?? 1) >= 0.4) }
            // "open <something we don't know>": search the App Store and let the user tap the right one. Needs a tap, so not from the floating pill.
            else if Settings.appLookup, waiter == nil, let name = AppCommands.openQuery(said), name.split(separator: " ").count <= 3 { lookUp(said, name) }
            else if Settings.handoff || (alone && Answer.available), let url = AppCommands.handoff(said) { passOn(said, url) }
            else if waiter != nil, let name = AppCommands.openQuery(said) { fail("Don't know \(name) yet. Say it inside Silent to add it") }
            else { fail("No app in: \(said)") }
        case "error": fail((m["error"] as? String) ?? "The PC reported an error")
        default: break
        }
    }

    private func live(_ w: [String]) {
        text = w.joined(separator: " ")
        if let id = dictationID { KeyboardLink.shared.post(id, text: text) }
        if phase == .reading, !text.isEmpty { show(.reading, text) }
    }

    private func conclude(_ said: String, _ app: AppTarget, sure: Bool) {
        text = said
        action = app
        phase = .done
        Log.add("read a command, \(sure ? "sure" : "unsure") [\(debug)]")
        show(.done, said.lowercased(), tag: sure || waiter != nil ? "Opening" : "Open?")
        settle()
        if waiter != nil, let url = URL(string: app.scheme) {
            // The floating pill can't be tapped, so there is no "confirm" step: opening the wrong app is easy to undo.
            opened = true
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            answer(.success(url))
        } else if sure {
            open(app)
        } else {
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
        }
    }

    /// The name after "open" is not a known app. Search the App Store; the user taps the right result, which is then learned.
    private func lookUp(_ said: String, _ name: String) {
        text = said
        phase = .done  // keeps a later "refined" reading of the same clip from starting this again
        lookupRun += 1
        let run = lookupRun
        Log.add("unknown app \"\(name)\", searching the App Store [\(debug)]")
        show(.reading, "Looking up \(name)…")
        Task { [weak self] in
            let hits = await AppLookup.search(name)
            await MainActor.run { self?.found(hits, said, name, run) }
        }
    }

    private func found(_ hits: [LearnedApp], _ said: String, _ name: String, _ run: Int) {
        guard run == lookupRun, phase == .done else { return }  // another command started meanwhile
        if hits.isEmpty {
            if Settings.handoff, let url = AppCommands.handoff(said) { passOn(said, url) } else { fail("No app called \(name)") }
            return
        }
        candidates = hits
        lookedUp = name
        show(.done, said.lowercased(), tag: "Which one?")
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
        settle()
    }

    /// The user tapped the right one: keep it (and how they said it) so the next time it works like any other app.
    func choose(_ app: LearnedApp) {
        let kept = LearnedStore.shared.learn(app, heard: lookedUp)
        candidates = []
        Log.add("learned \(kept.name)")
        if let ep = Settings.endpoints() {
            Task { await ServerClient.ensurePhrases(api: ep.api, phrases: AppCommands.phrases(learned: LearnedStore.shared.all)) }
        }
        open(kept.target)
    }

    /// None fit: if Apple Intelligence is on, the words were probably not an app at all, so give them to it.
    func noneOfThese() {
        candidates = []
        if Settings.handoff, let url = AppCommands.handoff(text) { passOn(text, url) } else { hint = "Try saying the app's name again" }
    }

    /// Not an app name: give the words to the user's "Silent Ask" shortcut.
    private func passOn(_ said: String, _ url: URL) {
        text = said
        phase = .done
        Log.add("passed on [\(debug)]")
        show(.done, said.lowercased(), tag: alone ? "" : "Asked")
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        settle()
        if waiter != nil {
            answer(.success(url))
        } else {
            UIApplication.shared.open(url) { [weak self] ok in
                DispatchQueue.main.async { if !ok { self?.hint = "Couldn't open Shortcuts" } }
            }
        }
    }

    /// Only works while Silent is in front; behind another app the shortcut opens the link instead.
    func open(_ app: AppTarget) {
        guard let url = URL(string: app.scheme) else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        UIApplication.shared.open(url) { [weak self] ok in
            DispatchQueue.main.async {
                self?.opened = ok
                if !ok { self?.hint = "Couldn't open \(app.name). Is it installed?" }
            }
        }
    }
}
