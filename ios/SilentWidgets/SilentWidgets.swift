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
                DynamicIslandExpandedRegion(.leading) { Badge(kind: c.state.kind).frame(width: 36, height: 36) }
                DynamicIslandExpandedRegion(.bottom) { Words(state: c.state).font(.title3.weight(.medium)).frame(maxWidth: .infinity, alignment: .leading) }
            } compactLeading: {
                Badge(kind: c.state.kind).frame(width: 24, height: 24)
            } compactTrailing: {
                Words(state: c.state).font(.subheadline.weight(.medium))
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

private struct Words: View {
    let state: SilentActivity.ContentState
    var body: some View {
        if !state.text.isEmpty {
            HStack(spacing: 6) {
                Text(state.text).foregroundStyle(.white.opacity(state.kind == "done" ? 1 : 0.75)).lineLimit(1).truncationMode(.head).contentTransition(.opacity)
                if !state.tag.isEmpty { Text("✓ " + state.tag).foregroundStyle(Color(red: 0.5, green: 0.74, blue: 0.95)).lineLimit(1) }
            }
        }
    }
}
