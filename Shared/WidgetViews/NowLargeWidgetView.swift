import SwiftUI
import WidgetKit

/// Home screen, large (PLAN-019): Now with time left and progress, Next, then the rest of
/// today as time · title rows. Snapshot, the later rows and the date in, nothing else (ADR-002).
/// Shown in the design gallery for now; task 4 wires it to the widget and the snapshot.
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
                if let now, let line = Self.timeLeftLine(now, at: date) {
                    Text(line)
                        .font(AnchorFont.subheadline.monospacedDigit())
                        .foregroundStyle(AnchorColor.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                } else if content.isQuiet && !content.isAway {
                    Text("Open Anchor to plan today.")
                        .font(AnchorFont.subheadline)
                        .foregroundStyle(AnchorColor.textSecondary)
                }
                if let progress = content.progress {
                    WidgetProgressBar(value: progress).padding(.top, AnchorSpacing.xs)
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

    /// "10:00 – 13:00 · 1 h 12 min left", or nil without an end.
    static func timeLeftLine(_ item: WidgetSnapshot.Item, at date: Date) -> String? {
        guard let end = item.endAt, end > date else { return nil }
        let minutes = max(Int((end.timeIntervalSince(date) / 60).rounded(.up)), 1)
        let hours = minutes / 60, rest = minutes % 60
        let left = hours == 0 ? "\(rest) min left" : (rest == 0 ? "\(hours) h left" : "\(hours) h \(rest) min left")
        guard let start = item.startAt, start < end else { return left }
        return "\((start..<end).formatted(.interval.hour().minute())) · \(left)"
    }
}
