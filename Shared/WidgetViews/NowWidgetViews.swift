import SwiftUI
import WidgetKit

// PLAN-018 step 12: the widget views. Snapshot and date in, nothing else (ADR-002): no store,
// no app services. The widget configuration supplies the background and content margins.

/// Home screen, small: Now, until when, and Next if there's room.
struct NowSmallWidgetView: View {
    let snapshot: WidgetSnapshot?
    let date: Date

    var body: some View {
        let content = WidgetContent(snapshot, at: date)
        ViewThatFits(in: .vertical) {
            column(content, showsNext: true)
            column(content, showsNext: false)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .widgetTextSize()
    }

    private func column(_ content: WidgetContent, showsNext: Bool) -> some View {
        VStack(alignment: .leading, spacing: AnchorSpacing.xs) {
            WidgetEyebrow(text: "Now")
            WidgetNowText(content: content)
            if showsNext, let line = content.nextLine, let next = content.next {
                Spacer(minLength: AnchorSpacing.xs)
                // One line when it fits (24-hour times), else break before the title.
                ViewThatFits(in: .horizontal) {
                    Text(line).lineLimit(1)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(next.startAt.map { "Next \(WidgetContent.time($0))" } ?? "Next")
                        Text(next.title).lineLimit(1)
                    }
                }
                .font(AnchorFont.footnote)
                .foregroundStyle(AnchorColor.textSecondary)
            }
        }
    }
}

/// Home screen, medium: Now with its progress, and Next beside it.
struct NowMediumWidgetView: View {
    let snapshot: WidgetSnapshot?
    let date: Date

    var body: some View {
        let content = WidgetContent(snapshot, at: date)
        HStack(alignment: .top, spacing: AnchorSpacing.lg) {
            VStack(alignment: .leading, spacing: AnchorSpacing.xs) {
                WidgetEyebrow(text: "Now")
                WidgetNowText(content: content)
                Spacer(minLength: 0)
                if let progress = content.progress {
                    WidgetProgressBar(value: progress)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

            if !content.isAway {
                Rectangle()
                    .fill(AnchorColor.border)
                    .frame(width: 1)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: AnchorSpacing.xs) {
                    WidgetEyebrow(text: "Next")
                    if let next = content.next {
                        Text(next.title)
                            .font(AnchorFont.subheadlineEmphasized)
                            .foregroundStyle(AnchorColor.textPrimary)
                            .lineLimit(2)
                            .minimumScaleFactor(0.8)
                        if let start = next.startAt {
                            Text(WidgetContent.time(start))
                                .font(AnchorFont.footnote.monospacedDigit())
                                .foregroundStyle(AnchorColor.textSecondary)
                                .lineLimit(1)
                        }
                    } else {
                        Text("Nothing else today")
                            .font(AnchorFont.subheadline)
                            .foregroundStyle(AnchorColor.textSecondary)
                            .lineLimit(2)
                            .minimumScaleFactor(0.8)
                    }
                }
                .frame(width: 104, alignment: .leading)
                .frame(maxHeight: .infinity, alignment: .topLeading)
                .accessibilityElement(children: .combine)
            }
        }
        .widgetTextSize()
    }
}

/// Lock screen, rectangular: the Now title and until when.
struct NowRectangularWidgetView: View {
    let snapshot: WidgetSnapshot?
    let date: Date

    var body: some View {
        let content = WidgetContent(snapshot, at: date)
        VStack(alignment: .leading, spacing: 0) {
            Text(content.title)
                .font(.headline)
                .lineLimit(content.detail == nil ? 3 : 2)
                .minimumScaleFactor(0.7)
            if let detail = content.detail {
                Text(detail)
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .widgetTextSize()
    }
}

/// Lock screen, inline: "Gym until 19:00". iOS draws it in the system font above the clock.
struct NowInlineWidgetView: View {
    let snapshot: WidgetSnapshot?
    let date: Date

    var body: some View {
        Text(WidgetContent(snapshot, at: date).line)
            .widgetTextSize()
    }
}

// MARK: - Pieces

extension View {
    /// A widget can't scroll or grow: text follows Dynamic Type up to the largest standard
    /// size, then stays there, so accessibility sizes don't cut every line to a word.
    func widgetTextSize() -> some View {
        dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }
}

/// The small tracked label over each column, as on Today's Now card.
struct WidgetEyebrow: View {
    let text: String

    var body: some View {
        Text(text)
            .font(AnchorFont.label)
            .tracking(1.2)
            .textCase(.uppercase)
            .foregroundStyle(AnchorColor.accentStrong)
            .lineLimit(1)
            .widgetAccentable()
            .accessibilityAddTraits(.isHeader)
    }
}

/// The Now title and its "until" or "since" line.
struct WidgetNowText: View {
    let content: WidgetContent

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(content.title)
                .font(AnchorFont.title)
                .foregroundStyle(content.isQuiet ? AnchorColor.textSecondary : AnchorColor.textPrimary)
                .lineLimit(content.isQuiet ? 3 : 2)
                .minimumScaleFactor(0.75)
            if let detail = content.detail {
                Text(detail)
                    .font(AnchorFont.subheadline.monospacedDigit())
                    .foregroundStyle(AnchorColor.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// A thin progress line for the medium widget. Its own view: widgets don't link the app's
/// components, and the length carries the meaning, not the colour.
struct WidgetProgressBar: View {
    let value: Double

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(AnchorColor.border)
                Capsule().fill(AnchorColor.accent)
                    .frame(width: proxy.size.width * min(max(value, 0), 1))
                    .widgetAccentable()
            }
        }
        .frame(height: 3)
        .accessibilityElement()
        .accessibilityLabel("Progress")
        .accessibilityValue("\(Int((min(max(value, 0), 1) * 100).rounded())) percent")
    }
}
