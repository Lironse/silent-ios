import SwiftUI

/// What you see when Silent itself is in front: the same pill over a dark, softly lit screen, never your face.
struct ContentView: View {
    @ObservedObject var model: SessionModel
    @State private var showSettings = false
    @State private var showSetup = !Settings.setUp && Settings.endpoints() == nil
    @Environment(\.accessibilityReduceMotion) private var still

    private var resting: Bool { [.done, .failed, .idle].contains(model.phase) }
    private var noLink: Bool { Settings.endpoints() == nil }
    /// The app the words named, waiting for a tap because the reading was unsure.
    private var unsure: AppTarget? { model.opened || model.overlay ? nil : model.action }

    var body: some View {
        ZStack {
            if model.fillLight { Color.white.ignoresSafeArea() } else { Backdrop(kind: model.pill.kind) }
            VStack(spacing: 16) {
                InAppPill(state: model.pill, pip: model.window, solid: model.fillLight).id(model.fillLight).frame(height: 64)
                Spacer()
                middle.frame(maxWidth: .infinity)
                Spacer()
                if !model.debug.isEmpty && !model.fillLight {
                    Text(model.debug).font(.caption2).foregroundStyle(.white.opacity(0.6)).multilineTextAlignment(.center)
                }
                controls
            }
            .padding(.horizontal, 20).padding(.vertical, 12)
            .animation(still ? nil : .smooth(duration: 0.35), value: model.phase)
        }
        .fullScreenCover(isPresented: $showSetup) { SetupView { showSetup = false; model.begin() } }
        .sheet(isPresented: $showSettings) { SettingsView { model.begin() } }
    }

    @ViewBuilder private var middle: some View {
        if model.fillLight {
            Text("Dark room: the screen is lighting your face").font(.footnote).foregroundStyle(.black.opacity(0.65))
        } else if !model.hint.isEmpty {
            Text(model.hint).font(.body).foregroundStyle(.orange).multilineTextAlignment(.center)
        } else if !model.candidates.isEmpty {
            picks
        } else if unsure != nil {
            title("Did you mean this?", "The reading was unsure, so it waits for your tap.")
        } else if noLink {
            title("Connect your PC", "Silent sends your lip movements to your own PC to be read. Paste its link in Settings.")
        } else if model.phase != .done {
            title("Say it without sound", "Try “open Instagram” or “open maps”.")
        }
    }

    /// Apps the App Store found for a name Silent doesn't know. Tapping one opens its page and teaches Silent the name.
    private var picks: some View {
        VStack(spacing: 12) {
            Text("Which one?").font(.system(.title2, design: .rounded, weight: .semibold)).foregroundStyle(.white)
            Text("Tap the app you meant. Silent remembers it.").font(.callout).foregroundStyle(.white.opacity(0.7))
            ForEach(model.candidates, id: \.trackID) { c in
                Button { model.choose(c) } label: {
                    HStack(spacing: 12) {
                        AsyncImage(url: c.iconURL.flatMap(URL.init(string:))) { $0.resizable() } placeholder: { Color.white.opacity(0.15) }
                            .frame(width: 32, height: 32).clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                        Text(c.name.capitalized)
                    }
                }
                .mainButton()
            }
            Button("None of these") { model.noneOfThese() }.font(.callout).foregroundStyle(.white.opacity(0.8))
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 24)
    }

    private func title(_ head: String, _ sub: String) -> some View {
        VStack(spacing: 8) {
            Text(head).font(.system(.title, design: .rounded, weight: .semibold)).foregroundStyle(.white)
            Text(sub).font(.callout).foregroundStyle(.white.opacity(0.7))
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 24)
    }

    private var controls: some View {
        GlassRow {
            if let a = unsure {
                Button(a.label) { model.open(a) }.mainButton()
            } else if noLink {
                Button("Add PC link") { showSettings = true }.mainButton()
            }
            if resting && !noLink {
                if unsure == nil {
                    Button { model.begin() } label: { Label("Again", systemImage: "arrow.clockwise") }.mainButton()
                } else {
                    Button { model.begin() } label: { Image(systemName: "arrow.clockwise") }.roundButton().accessibilityLabel("Again")
                }
            }
            Button { showSettings = true } label: { Image(systemName: "gearshape.fill") }.roundButton().accessibilityLabel("Settings")
        }
        .font(.body.weight(.semibold))
        .foregroundStyle(model.fillLight ? .black : .white)
        .environment(\.colorScheme, model.fillLight ? .light : .dark)
    }
}
