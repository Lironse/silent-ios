import SwiftUI

@main
struct SilentApp: App {
    @ObservedObject private var model = SessionModel.shared
    @Environment(\.scenePhase) private var phase

    init() { Task { @MainActor in Island.shared.clearLeftovers() } }

    var body: some Scene {
        WindowGroup {
            root.preferredColorScheme(.dark)
                .onChange(of: phase) { _, p in
                    if p == .active { model.appCameToFront() } else if p == .background { model.appLeft() }
                }
        }
    }

    @ViewBuilder private var root: some View {
        #if DEBUG
        if CommandLine.arguments.contains("-pillgallery") {
            PillGallery()
        } else if CommandLine.arguments.contains("-demo") {
            Backdrop(kind: .waiting).task { try? await Task.sleep(for: .seconds(1)); await Island.shared.demo() }
        } else if CommandLine.arguments.contains("-film") {
            PillFilm()
        } else if CommandLine.arguments.contains("-setup") {
            SetupView {}
        } else if CommandLine.arguments.contains("-settings") {
            Backdrop(kind: .waiting).sheet(isPresented: .constant(true)) { SettingsView {} }
        } else if CommandLine.arguments.contains("-keyboard") {
            KeyboardPreview()
        } else {
            ContentView(model: model).task {
                // Run the Action Button's command the way Shortcuts does, for the simulator test in CI.
                guard CommandLine.arguments.contains("-button") else { return }
                await Task.detached {
                    for press in 1...2 {  // the second press finds the pill already floating
                        do { Log.add("TEST \(press) got \(try await SessionModel.shared.runFromIntent().absoluteString)") }
                        catch { Log.add("TEST \(press) failed: \(error)") }
                        try? await Task.sleep(for: .seconds(3))
                    }
                }.value
            }
        }
        #else
        ContentView(model: model)
        #endif
    }
}

#if DEBUG
/// The pill's states, for simulator pictures in CI.
struct PillGallery: View {
    static let states = [
        PillState(kind: .waiting), PillState(kind: .listening, text: "Reading lips…"),
        PillState(kind: .listening, text: "open insta"), PillState(kind: .reading, text: "change the shape and the color"),
        PillState(kind: .done, text: "open instagram", tag: "Opening"),
        PillState(kind: .done, text: "what is the weather today", tag: "Asked"),
        PillState(kind: .problem, text: "Didn't catch that"),
    ]
    var body: some View {
        ZStack {
            Backdrop(kind: .listening)
            VStack(spacing: 6) {
                ForEach([false, true], id: \.self) { solid in
                    ForEach(Self.states.indices, id: \.self) { InAppPill(state: Self.states[$0], solid: solid).frame(width: 380, height: 48) }
                }
            }
        }
    }
}

/// One pill going through a whole command, for a simulator film in CI.
struct PillFilm: View {
    @State private var step = 0
    private let steps: [PillState] = [
        PillState(kind: .waiting), PillState(kind: .listening, text: "Reading lips…"), PillState(kind: .listening, text: "plan 2048"),
        PillState(kind: .listening, text: "plan 2048 as fast as possible"), PillState(kind: .reading, text: "play 2048 as fast as possible"),
        PillState(kind: .done, text: "play 2048 as fast as possible", tag: "Opening"), PillState(kind: .waiting),
    ]
    var body: some View {
        ZStack { Backdrop(kind: .listening); InAppPill(state: steps[step]).frame(height: 64).padding() }
            .task { while true { try? await Task.sleep(for: .seconds(1.2)); step = (step + 1) % steps.count } }
    }
}

/// The keyboard's own view at the bottom of a page, because a simulator can't be told to switch keyboards.
struct KeyboardPreview: View {
    private struct Holder: UIViewControllerRepresentable {
        func makeUIViewController(context: Context) -> KeyboardViewController { KeyboardViewController() }
        func updateUIViewController(_ c: KeyboardViewController, context: Context) {}
    }
    var body: some View {
        VStack { Spacer(); Holder().frame(height: 226).glassSurface(in: RoundedRectangle(cornerRadius: 28, style: .continuous)) }
            .padding(6).background { Backdrop(kind: .waiting) }
    }
}
#endif
