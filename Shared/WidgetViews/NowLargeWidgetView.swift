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
        // Now, Next and Later as of `date`: a snapshot rebuilt from `day(at:)`, so the text and
        // rows move on between timeline entries.
        let (shown, day) = Self.advanced(snapshot, later: later, at: date)
        let content = WidgetContent(shown, at: date)
        let now = day?.now
        let rows = day?.later ?? []
        return VStack(alignment: .leading, spacing: AnchorSpacing.md) {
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

            if !rows.isEmpty && !content.isAway {
                divider
                VStack(alignment: .leading, spacing: AnchorSpacing.sm) {
                    WidgetEyebrow(text: "Later today")
                    // A grid, so the titles line up whatever the widest time is.
                    Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: AnchorSpacing.md, verticalSpacing: AnchorSpacing.sm) {
                        ForEach(Array(rows.enumerated()), id: \.offset) { _, item in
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

    /// The snapshot with Now and Next as of `date`, and the day's rows.
    private static func advanced(_ snapshot: WidgetSnapshot?, later: [WidgetSnapshot.Item], at date: Date)
        -> (WidgetSnapshot?, (now: WidgetSnapshot.Item?, next: WidgetSnapshot.Item?, later: [WidgetSnapshot.Item])?) {
        guard var shown = snapshot else { return (nil, nil) }
        shown.later = later
        let day = shown.day(at: date)
        shown.current = day.now
        shown.next = day.next
        return (shown, day)
    }

    /// "10:00 – 13:00 · 1 hr, 12 min left", the countdown ticking by itself; nil without an end ahead.
    static func timeLeftText(_ item: WidgetSnapshot.Item, at date: Date) -> Text? {
        guard let end = item.endAt, end > date else { return nil }
        let left = Text(end, style: .relative) + Text(" left")
        guard let start = item.startAt, start < end else { return left }
        return Text("\((start..<end).formatted(.interval.hour().minute())) · ") + left
    }
}
