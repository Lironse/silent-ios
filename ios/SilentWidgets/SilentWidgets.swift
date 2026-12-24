import ActivityKit
import SwiftUI
import WidgetKit

@main
struct SilentWidgets: WidgetBundle {
    var body: some Widget { SilentIsland() }
}

/// The pill in the Dynamic Island. iOS draws the black capsule and animates its size; we only fill it.
struct SilentIsland: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: SilentActivity.self) { c in
            HStack(spacing: 12) { Badge(kind: c.state.kind).frame(width: 36, height: 36); Words(state: c.state).font(.body.weight(.medium)); Spacer() }
                .padding()
        } dynamicIsland: { c in
            DynamicIsland {
                DynamicIslandExpandedRegion(.bottom) {
                    HStack(spacing: 12) {
                        Badge(kind: c.state.kind).frame(width: 36, height: 36)
                        Words(state: c.state, lines: 2).font(.body.weight(.medium)).frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.bottom, 4)
                }
            } compactLeading: {
                Badge(kind: c.state.kind).frame(width: 24, height: 24)
            } compactTrailing: {
                Newest(state: c.state).font(.subheadline.weight(.medium))
            } minimal: {
                Badge(kind: c.state.kind).frame(width: 24, height: 24)
            }
        }
    }
}

private struct Badge: View {
    let kind: String
    private var color: Color { ["done": .green, "problem": .orange, "waiting": .gray][kind] ?? Color(red: 0.2, green: 0.5, blue: 1) }
    private var symbol: String { ["done": "checkmark", "problem": "exclamationmark"][kind] ?? "mouth.fill" }
    var body: some View {
        GeometryReader { g in
            Image(systemName: symbol).resizable().scaledToFit().bold().foregroundStyle(.white).padding(g.size.width * 0.24)
                .frame(width: g.size.width, height: g.size.height)
                .background(color.gradient, in: RoundedRectangle(cornerRadius: g.size.width * 0.36, style: .continuous))
        }
    }
}

/// All the words, with what happened to them underneath.
private struct Words: View {
    let state: SilentActivity.ContentState
    var lines = 1
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            if !state.text.isEmpty {
                Text(state.text).foregroundStyle(.white.opacity(state.kind == "done" ? 1 : 0.75))
                    .lineLimit(lines).minimumScaleFactor(0.7).truncationMode(.head).contentTransition(.opacity)
            }
            if !state.tag.isEmpty { Text("✓ " + state.tag).font(.subheadline).foregroundStyle(Color(red: 0.5, green: 0.74, blue: 0.95)).lineLimit(1) }
        }
    }
}

/// Beside the camera there is room for about 14 letters: the newest whole words, or what happened to them.
private struct Newest: View {
    let state: SilentActivity.ContentState
    private var fitting: String {
        var out = ""
        for w in state.text.split(separator: " ").reversed() {
            if !out.isEmpty, out.count + w.count + 1 > 14 { break }
            out = out.isEmpty ? String(w) : w + " " + out
        }
        return out
    }
    var body: some View {
        if !state.tag.isEmpty {
            Text("✓ " + state.tag).foregroundStyle(Color(red: 0.5, green: 0.74, blue: 0.95)).lineLimit(1).minimumScaleFactor(0.8)
        } else if !state.text.isEmpty {
            Text(fitting).foregroundStyle(.white.opacity(0.85)).lineLimit(1).minimumScaleFactor(0.8).contentTransition(.opacity)
        }
    }
}
