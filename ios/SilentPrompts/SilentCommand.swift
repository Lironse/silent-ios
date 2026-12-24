import AppIntents
import UIKit

/// What the Action Button's shortcut runs: read one silent command and hand back the link of the app it names. The
/// shortcut's next action, "Open URLs", opens it, because iOS does not let Silent open an app from behind another one.
struct ReadLipsIntent: AppIntent {
    static var title: LocalizedStringResource = "Read My Lips"
    static var description = IntentDescription("Shows the floating pill, reads what you mouth and returns the link of the app to open.")
    static var openAppWhenRun = true  // iOS 18; from iOS 26 supportedModes below is used instead

    #if compiler(>=6.2)
    @available(iOS 26.0, *)
    static var supportedModes: IntentModes { [.background, .foreground(.dynamic)] }
    #endif

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<URL> {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) { try await comeForwardIfNeeded() }
        #endif
        return .result(value: try await SessionModel.shared.runFromIntent())
    }
}

/// The whole thing in one action, ready for the Action Button as soon as Silent is installed: reads the command, then opens
/// the app or answers with Apple Intelligence itself.
struct SilentIntent: AppIntent {
    static var title: LocalizedStringResource = "Silent"
    static var description = IntentDescription("Reads your lips, then opens the app you name or answers your question.")
    static var openAppWhenRun = true

    #if compiler(>=6.2)
    @available(iOS 26.0, *)
    static var supportedModes: IntentModes { [.background, .foreground(.dynamic)] }
    #endif

    @MainActor
    func perform() async throws -> some IntentResult {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) { try await comeForwardIfNeeded() }
        #endif
        let model = SessionModel.shared
        try await model.finishAlone(try await model.runFromIntent(alone: true))
        return .result()
    }
}

#if compiler(>=6.2)
@available(iOS 26.0, *)
private extension AppIntent {
    /// The camera and the pill can only start in front. With the pill already up, nothing needs to come forward.
    @MainActor
    func comeForwardIfNeeded() async throws {
        guard !SessionModel.shared.isWarm, UIApplication.shared.applicationState == .background else { return }
        let can = systemContext.currentMode.canContinueInForeground
        Log.add("asked to run in the background, may come to the front: \(can)")
        guard can else { throw SilentError(message: "Turn on Open When Run for this action in the shortcut") }
        try await continueInForeground(alwaysConfirm: false)
    }
}
#endif

/// Same, but always brings Silent to the front first. A spare in case iOS asks for confirmation with the one above.
struct ReadLipsInFrontIntent: AppIntent {
    static var title: LocalizedStringResource = "Read My Lips (Open Silent First)"
    static var description = IntentDescription("Use this if Read My Lips asks you to confirm every time.")
    static var openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<URL> {
        .result(value: try await SessionModel.shared.runFromIntent())
    }
}

/// For the Silent keyboard: floats the pill with the camera on and waits. The keyboard's key then reads your lips.
struct StartKeyboardIntent: AppIntent {
    static var title: LocalizedStringResource = "Start Silent Keyboard"
    static var description = IntentDescription("Floats the pill and keeps the camera ready, so the Silent keyboard can type what you mouth.")
    static var openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        try await SessionModel.shared.startKeyboardStandby()
        return .result()
    }
}

struct SilentShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: SilentIntent(), phrases: ["Read my lips with \(.applicationName)"],
                    shortTitle: "Silent", systemImageName: "mouth.fill")
        AppShortcut(intent: StartKeyboardIntent(), phrases: ["Start the keyboard with \(.applicationName)"],
                    shortTitle: "Start Silent Keyboard", systemImageName: "keyboard")
    }
}

struct SilentError: Error, CustomLocalizedStringResourceConvertible {
    let message: String
    var localizedStringResource: LocalizedStringResource { "\(message)" }
}
