import SwiftUI
import WidgetKit

/// Home screen, large (PLAN-019): Now with time left and progress, Next, then the rest of
/// today as time · title rows. Snapshot, the later rows and the date in, nothing else (ADR-002).
/// The time left and the bar are system timers, so they stay right between timeline entries.
struct NowLargeWidgetView: View {
    let snapshot: WidgetSnapshot?
    /// The rest of today after Next, in order.
    let later: [WidgetSnapshot.Item]
    let date: Date

    var body: some View {
        let content = WidgetContent(snapshot, at: date)
        let now = snapshot?.display(at: date).now
        VStack(alignment: .leading, spacing: AnchorSpacing.md) {
            VStack(alignment: .leading, spacing: AnchorSpacing.xs) {
                WidgetEyebrow(text: "Now")
                Text(content.title)
                    .font(AnchorFont.title)
                    .foregroundStyle(content.isQuiet ? AnchorColor.textSecondary : AnchorColor.textPrimary)
                    .lineLimit(2)
                if let now, let line = Self.timeLeftText(now, at: date) {
                    line
                        .font(AnchorFont.subheadline.monospacedDigit())
                        .foregroundStyle(AnchorColor.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                } else if content.isQuiet && !content.isAway {
                    Text("Open Anchor to plan today.")
                        .font(AnchorFont.subheadline)
                        .foregroundStyle(AnchorColor.textSecondary)
                }
                if let now, let start = now.startAt, let end = now.endAt, start < end, date < end {
                    // The system advances the bar itself.
                    ProgressView(timerInterval: start...end, countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }
                        .progressViewStyle(.linear)
                        .tint(AnchorColor.accent)
                        .widgetAccentable()
                        .accessibilityLabel("Progress")
                        .padding(.top, AnchorSpacing.xs)
                }
            }
            .accessibilityElement(children: .combine)

            if let next = content.next {
                divider
                VStack(alignment: .leading, spacing: AnchorSpacing.xs) {
                    WidgetEyebrow(text: "Next")
                    Text(next.startAt.map { "\(next.title) · \(WidgetContent.time($0))" } ?? next.title)
                        .font(AnchorFont.subheadlineEmphasized)
                        .foregroundStyle(AnchorColor.textPrimary)
                        .lineLimit(1)
                }
                .accessibilityElement(children: .combine)
            }

            if !later.isEmpty && !content.isAway {
                divider
                VStack(alignment: .leading, spacing: AnchorSpacing.sm) {
                    WidgetEyebrow(text: "Later today")
                    // A grid, so the titles line up whatever the widest time is.
                    Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: AnchorSpacing.md, verticalSpacing: AnchorSpacing.sm) {
                        ForEach(Array(later.enumerated()), id: \.offset) { _, item in
                            GridRow {
                                Text(item.startAt.map(WidgetContent.time) ?? "")
                                    .font(AnchorFont.footnote.monospacedDigit())
                                    .foregroundStyle(AnchorColor.textSecondary)
                                Text(item.title)
                                    .font(AnchorFont.subheadline)
                                    .foregroundStyle(AnchorColor.textPrimary)
                                    .lineLimit(1)
                            }
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(item.startAt.map { "\(WidgetContent.time($0)), \(item.title)" } ?? item.title)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .widgetTextSize()
    }

    private var divider: some View {
        Rectangle().fill(AnchorColor.border).frame(height: 1).accessibilityHidden(true)
    }

    /// "10:00 – 13:00 · 1:12:00 left", the countdown ticking by itself; nil without an end ahead.
    static func timeLeftText(_ item: WidgetSnapshot.Item, at date: Date) -> Text? {
        guard let end = item.endAt, end > date else { return nil }
        let left = Text(timerInterval: date...end, countsDown: true) + Text(" left")
        guard let start = item.startAt, start < end else { return left }
        return Text("\((start..<end).formatted(.interval.hour().minute())) · ") + left
    }
}
