import SwiftUI

/// Settings. Plain system lists, so iOS 26 gives the bars, sheet and switches their glass by itself.
struct SettingsView: View {
    var onSave: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var url = Settings.serverURL
    @State private var stay = Settings.stayMinutes
    @State private var handoff = Settings.handoff
    @State private var lookup = Settings.appLookup
    @State private var learnedCount = LearnedStore.shared.all.count
    @State private var keyboardOn = Settings.keyboardOn
    @State private var copied = false
    @State private var linkCopied = false

    private var linkOK: Bool { Settings.endpoints(url) != nil }

    private func save() {
        Settings.serverURL = url; Settings.stayMinutes = stay; Settings.handoff = handoff; Settings.appLookup = lookup; Settings.keyboardOn = keyboardOn
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        TextField("https://…?k=…", text: $url)
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                            .keyboardType(.URL)
                        if linkOK { Image(systemName: "checkmark.circle.fill").foregroundStyle(.green).accessibilityLabel("Link looks right") }
                    }
                    Button { url = UIPasteboard.general.string ?? url } label: { RowLabel("Paste from clipboard", "doc.on.clipboard.fill", Look.accent) }
                    if !url.isEmpty && !linkOK {
                        Text("That doesn't look like a link.").foregroundStyle(.red)
                    }
                } header: { Text("PC server link") } footer: {
                    Text("Run run-phone.bat on the PC and paste the https link it prints (it ends in ?k=…).")
                }
                Section {
                    Button {
                        // iOS can close an app that is still laying out this list when it leaves the screen.
                        if linkOK { save() }
                        dismiss()
                        Task { try? await Task.sleep(for: .seconds(1)); await Island.shared.demo() }
                    } label: { RowLabel("Try it", "play.fill", .green) }
                } header: { Text("Dynamic Island") } footer: {
                    Text("Goes to the Home Screen and plays two made-up commands. The second one opens Maps. It needs no PC.")
                }
                Section {
                    Picker(selection: $stay) {
                        Text("Close at once").tag(0)
                        ForEach([1, 2, 5, 15, 30, 60], id: \.self) { Text("\($0) min").tag($0) }
                    } label: { RowLabel("Stay up", "timer", .orange) }
                } header: { Text("Staying ready") } footer: {
                    Text("While the pill stays up after a command, the camera stays on (green dot) but nothing is read or sent until you press the button. The next press then works on top of the app you're in. Needs iOS 26 or later.")
                }
                Section {
                    Toggle(isOn: $lookup) { RowLabel("Look up unknown apps", "magnifyingglass", .blue) }
                    if learnedCount > 0 {
                        Button(role: .destructive) { LearnedStore.shared.forgetAll(); learnedCount = 0 } label: {
                            Text("Forget \(learnedCount) learned app\(learnedCount == 1 ? "" : "s")")
                        }
                    }
                } header: { Text("Apps Silent doesn't know") } footer: {
                    Text("Silent knows about 120 common apps. For any other name after \"open\", it searches the App Store, shows the top three and remembers the one you tap. Only the name you mouthed is sent to Apple. iOS gives apps no list of what is installed, so Silent can't check.")
                }
                Section {
                    Toggle(isOn: $handoff) { RowLabel("Ask Apple Intelligence", "sparkles", .purple) }
                    NavigationLink { Steps.ask } label: { RowLabel("How to set it up", "list.number", .gray) }
                } header: { Text("Everything else") } footer: {
                    Text("Words that don't name an app go to your shortcut called \"\(AppCommands.handoffShortcut)\". Make that shortcut before you turn this on.")
                }
                Section {
                    Toggle(isOn: $keyboardOn) { RowLabel("Keep keyboard ready", "keyboard.fill", .teal) }
                    Button { UIPasteboard.general.string = url; linkCopied = true } label: {
                        RowLabel(linkCopied ? "Copied" : "Copy the PC link for it", linkCopied ? "checkmark" : "link", Look.accent)
                    }
                    .disabled(!linkOK)
                    NavigationLink { Steps.keyboard } label: { RowLabel("How to set it up", "list.number", .gray) }
                } header: { Text("Silent keyboard") } footer: {
                    Text("The keyboard works after you run the shortcut Start Silent Keyboard. Turn this on to let it work after every command too: the pill and camera then stay up for at least 30 minutes.")
                }
                Section {
                    NavigationLink { SetupView(pushed: true) {} } label: { RowLabel("Setup and permissions", "checklist", .green) }
                    Button { UIPasteboard.general.string = Log.text; copied = true } label: {
                        RowLabel(copied ? "Copied" : "Copy the log", copied ? "checkmark" : "doc.text.fill", .gray)
                    }
                } footer: {
                    Text("If something goes wrong, copy this and paste it to Claude. It has no video and no access key.\nSilent \(Bundle.main.version)")
                }
            }
            .navigationTitle("Settings")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        save()
                        dismiss(); onSave()
                    }
                    .disabled(!linkOK)
                }
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
        }
        .tint(Look.accent)
    }
}

extension Bundle {
    var version: String { "\(infoDictionary?["CFBundleShortVersionString"] ?? "?") (\(infoDictionary?["CFBundleVersion"] ?? "?"))" }
}

/// A settings row's name with a coloured icon tile, like the ones in iOS Settings.
private struct RowLabel: View {
    let name: String, symbol: String, color: Color
    init(_ name: String, _ symbol: String, _ color: Color) { self.name = name; self.symbol = symbol; self.color = color }

    var body: some View {
        Label { Text(name).foregroundStyle(Color.primary) } icon: {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .semibold)).foregroundStyle(.white)
                .frame(width: 29, height: 29)
                .background(color.gradient, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
    }
}

/// Numbered instructions, one short step per row.
private struct Steps: View {
    let title: String, steps: [String]

    static let ask = Steps(title: "Ask Apple Intelligence", steps: [
        "Open the Shortcuts app, tap + and name the shortcut exactly \(AppCommands.handoffShortcut).",
        "Add the action Use Model and pick a model.",
        "As the request, type “This was lip-read and may contain mistakes. Answer briefly:” and insert the Shortcut Input variable after it.",
        "Add the action Show Content with the Response from Use Model.",
        "Come back here, turn on Ask Apple Intelligence and press Save.",
    ])
    static let keyboard = Steps(title: "Silent keyboard", steps: [
        "Open iOS Settings > General > Keyboard > Keyboards > Add New Keyboard and pick Silent.",
        "Tap Silent in that list and turn on Allow Full Access. The keyboard needs it to reach your PC.",
        "Back in these settings, press Copy the PC link for it.",
        "In any text field, hold the globe key, pick Silent and tap Paste link. You do this once.",
        "In Shortcuts, add the action Start Silent Keyboard to a new shortcut.",
        "To type: run that shortcut, go to your text field, switch to the Silent keyboard and press Mouth it.",
    ])

    var body: some View {
        List(steps.indices, id: \.self) { i in
            HStack(alignment: .firstTextBaseline, spacing: 14) {
                Text("\(i + 1)").font(.system(.headline, design: .rounded)).foregroundStyle(Look.accent).frame(width: 18)
                Text(steps[i])
            }
            .padding(.vertical, 4)
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }
}
