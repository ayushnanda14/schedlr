import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

// PLAN-018 step 13: the Live Activity for the block in Now. Draws only what the app sends in the
// activity's state; the buttons run in the app's process (ADR-002).

struct NowLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: NowActivityAttributes.self) { context in
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    Text(context.state.title)
                        .font(.headline)
                        .lineLimit(2)
                    Spacer(minLength: 8)
                    remaining(context)
                        .font(.title3.monospacedDigit())
                        .multilineTextAlignment(.trailing)
                }
                buttons(context)
            }
            .padding()
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Text(context.state.title)
                        .font(.headline)
                        .lineLimit(1)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    remaining(context)
                        .font(.headline.monospacedDigit())
                        .multilineTextAlignment(.trailing)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    buttons(context)
                }
            } compactLeading: {
                Text(context.state.title)
                    .lineLimit(1)
                    .frame(maxWidth: 64)
            } compactTrailing: {
                remaining(context)
                    .monospacedDigit()
                    .frame(maxWidth: 64)
            } minimal: {
                Image(systemName: context.state.isPaused ? "pause" : "timer")
                    .accessibilityLabel(context.state.isPaused ? "Paused" : "In progress")
            }
        }
    }

    private func remaining(_ context: ActivityViewContext<NowActivityAttributes>) -> Text {
        let state = context.state
        // Stale = past the block's end (staleDate): the app hasn't refreshed since.
        if context.isStale { return Text("Ended") }
        if state.isPaused { return Text("Paused") }
        // min() keeps the range valid once the end has passed.
        return Text(timerInterval: min(Date.now, state.endAt)...state.endAt, countsDown: true)
    }

    @ViewBuilder
    private func buttons(_ context: ActivityViewContext<NowActivityAttributes>) -> some View {
        if !context.isStale {
            HStack {
                Button(intent: CompleteNowBlockIntent(blockID: context.attributes.blockID)) {
                    Text("Done").frame(maxWidth: .infinity)
                }
                Button(intent: ExtendNowBlockIntent(blockID: context.attributes.blockID)) {
                    Text("+15").frame(maxWidth: .infinity)
                }
                .accessibilityLabel("Add 15 minutes")
            }
            .buttonStyle(.bordered)
        }
    }
}
