import AVFoundation
import SwiftUI
import UserNotifications

/// First run: everything Silent needs, on one screen. One button brings up all of iOS's permission questions in a row.
/// Two things iOS leaves to the user: answering those questions, and picking Silent for the Action Button.
struct SetupView: View {
    var pushed = false
    var onDone: () -> Void
    @State private var url = Settings.serverURL
    @State private var camera = AVCaptureDevice.authorizationStatus(for: .video)
    @State private var reached: Bool?
    @State private var asking = false
    @Environment(\.openURL) private var openURL

    private var linkOK: Bool { Settings.endpoints(url) != nil }

    var body: some View {
        if pushed { list } else { NavigationStack { list } }
    }

    private var list: some View {
        Form {
            Section {
                HStack {
                    TextField("https://…?k=…", text: $url)
                        .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL)
                    Tick(on: linkOK)
                }
                Button("Paste from clipboard") { url = UIPasteboard.general.string ?? url }
            } header: { Text("1. Your PC") } footer: { Text("Start run-phone.bat on the PC and paste the link it prints.") }

            Section {
                LabeledContent("Camera") { Tick(on: camera == .authorized, off: camera == .denied) }
                LabeledContent("PC answers") { Tick(on: reached == true, off: reached == false) }
                if camera == .denied {
                    Button("Open Silent's page in Settings") { openURL(URL(string: UIApplication.openSettingsURLString)!) }
                } else {
                    Button(asking ? "Checking…" : "Allow everything") { Task { await askAll() } }.disabled(!linkOK || asking).bold()
                }
            } header: { Text("2. Permissions") } footer: { Text("iOS shows its questions one after the other. Press Allow on each and you won't be asked again.") }

            Section {
                Label("Open iOS Settings > Action Button", systemImage: "1.circle.fill")
                Label("Swipe to Shortcut and tap Choose a Shortcut", systemImage: "2.circle.fill")
                Label("Pick Silent. It is already there", systemImage: "3.circle.fill")
            } header: { Text("3. Action Button") } footer: {
                Text(Answer.available ? "Nothing to build in the Shortcuts app. Questions are answered by Apple Intelligence on this iPhone."
                     : "Nothing to build in the Shortcuts app. Apple Intelligence isn't ready on this iPhone, so Silent only opens apps.")
            }
        }
        .navigationTitle("Set up Silent")
        .toolbar {
            if !pushed {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { save(); Settings.setUp = true; onDone() }.disabled(!linkOK || camera != .authorized)
                }
            }
        }
        .onDisappear(perform: save)
        .tint(Look.accent)
    }

    private func save() { if linkOK { Settings.serverURL = url } }

    @MainActor private func askAll() async {
        asking = true
        defer { asking = false }
        save()
        _ = await AVCaptureDevice.requestAccess(for: .video)
        camera = AVCaptureDevice.authorizationStatus(for: .video)
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert])  // for the glass banner
        // Reaching the PC also brings up the Local Network question when the link is an address on the home network.
        guard let api = Settings.endpoints(url)?.api else { return }
        var ask = URLRequest(url: api("/api/health"), timeoutInterval: 12)
        ask.cachePolicy = .reloadIgnoringLocalCacheData
        reached = ((try? await URLSession.shared.data(for: ask))?.1 as? HTTPURLResponse).map { $0.statusCode == 200 } ?? false
    }
}

private struct Tick: View {
    let on: Bool
    var off = false
    var body: some View {
        Image(systemName: on ? "checkmark.circle.fill" : off ? "xmark.circle.fill" : "circle")
            .foregroundStyle(on ? .green : off ? .red : .secondary)
            .accessibilityLabel(on ? "Ready" : off ? "Not working" : "Not done")
    }
}
