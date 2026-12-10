import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

// PLAN-018 step 13: the Live Activity for the block in Now. Draws only what the app sends in the
// activity's state; the buttons run in the app's process (ADR-002). Step 12b: Anchor's theme,
// with the small widget's type scale.

struct NowLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: NowActivityAttributes.self) { context in
            VStack(alignment: .leading, spacing: AnchorSpacing.md) {
                HStack(alignment: .firstTextBaseline, spacing: AnchorSpacing.sm) {
                    VStack(alignment: .leading, spacing: 2) {
                        WidgetEyebrow(text: "Now")
                        title(context, lineLimit: 2)
                    }
                    Spacer(minLength: AnchorSpacing.sm)
                    remaining(context)
                }
                buttons(context)
            }
            .padding(AnchorSpacing.lg)
            .widgetTextSize()
            .activityBackgroundTint(AnchorColor.surface)
            .activitySystemActionForegroundColor(AnchorColor.textPrimary)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 2) {
                        WidgetEyebrow(text: "Now")
                        title(context, lineLimit: 1)
                    }
                    .widgetTextSize()
                }
                DynamicIslandExpandedRegion(.trailing) {
                    remaining(context)
                        .widgetTextSize()
                }
                DynamicIslandExpandedRegion(.bottom) {
                    buttons(context)
                        .widgetTextSize()
                }
            } compactLeading: {
                Text(context.state.title)
                    .font(AnchorFont.footnote)
                    .foregroundStyle(AnchorColor.textPrimary)
                    .lineLimit(1)
                    .frame(maxWidth: 64)
            } compactTrailing: {
                remaining(context, font: AnchorFont.footnote)
                    .frame(maxWidth: 64)
            } minimal: {
                Image(systemName: context.state.isPaused ? "pause" : "timer")
                    .foregroundStyle(AnchorColor.accent)
                    .accessibilityLabel(context.state.isPaused ? "Paused" : "In progress")
            }
            .keylineTint(AnchorColor.accent)
        }
    }

    private func title(_ context: ActivityViewContext<NowActivityAttributes>, lineLimit: Int) -> some View {
        Text(context.state.title)
            .font(AnchorFont.title)
            .foregroundStyle(AnchorColor.textPrimary)
            .lineLimit(lineLimit)
            .minimumScaleFactor(0.75)
    }

    private func remaining(_ context: ActivityViewContext<NowActivityAttributes>, font: Font = AnchorFont.subheadline) -> some View {
        remainingText(context)
            .font(font.monospacedDigit())
            .foregroundStyle(AnchorColor.textSecondary)
            .multilineTextAlignment(.trailing)
    }

    private func remainingText(_ context: ActivityViewContext<NowActivityAttributes>) -> Text {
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
            let shape = RoundedRectangle(cornerRadius: AnchorRadius.chip, style: .continuous)
            HStack(spacing: AnchorSpacing.sm) {
                // Done is the primary action, as on the Now card: ink fill.
                Button(intent: CompleteNowBlockIntent(blockID: context.attributes.blockID)) {
                    Text("Done")
                        .foregroundStyle(AnchorColor.onInk)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(AnchorColor.textPrimary, in: shape)
                }
                .accessibilityLabel("Mark \(context.state.title) done")
                Button(intent: ExtendNowBlockIntent(blockID: context.attributes.blockID)) {
                    Text("+15")
                        .foregroundStyle(AnchorColor.textPrimary)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .overlay { shape.strokeBorder(AnchorColor.textSecondary.opacity(0.5), lineWidth: 1) }
                }
                .accessibilityLabel("Add 15 minutes")
            }
            .font(AnchorFont.subheadlineEmphasized)
            .buttonStyle(.plain)
        }
    }
}
