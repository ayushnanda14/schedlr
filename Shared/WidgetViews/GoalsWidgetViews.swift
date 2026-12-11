import SwiftUI
import WidgetKit

/// Lock screen, rectangular: up to three goals with this week's sessions, "Read 1/3".
struct GoalsRectangularWidgetView: View {
    let snapshot: WidgetSnapshot?
    let date: Date

    var body: some View {
        let goals = Array((snapshot?.goals(at: date) ?? []).prefix(3))
        VStack(alignment: .leading, spacing: 0) {
            if goals.isEmpty {
                Text(WidgetContent.noGoals)
                    .font(.headline)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
            }
            ForEach(Array(goals.enumerated()), id: \.offset) { _, goal in
                HStack(spacing: AnchorSpacing.xs) {
                    Text(goal.title)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    Text("\(goal.done)/\(goal.target)")
                        .monospacedDigit()
                        .foregroundStyle(goal.done >= goal.target ? .primary : .secondary)
                }
                .font(.subheadline)
                .minimumScaleFactor(0.7)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(goal.title), \(goal.done) of \(goal.target)")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .widgetTextSize()
    }
}

/// Lock screen, circular: sessions done of all this week's goals.
struct GoalsCircularWidgetView: View {
    let snapshot: WidgetSnapshot?
    let date: Date

    var body: some View {
        if let totals = WidgetContent.goalTotals(snapshot, at: date) {
            Gauge(value: Double(min(totals.done, totals.target)), in: 0...Double(max(totals.target, 1))) {
                Text("Goals")
            } currentValueLabel: {
                Text("\(totals.done)/\(totals.target)")
                    .monospacedDigit()
                    .minimumScaleFactor(0.5)
            }
            .gaugeStyle(.accessoryCircularCapacity)
            .accessibilityLabel("Goals this week")
            .accessibilityValue("\(totals.done) of \(totals.target) sessions")
            .widgetTextSize()
        } else {
            ZStack {
                AccessoryWidgetBackground()
                Image(systemName: "target")
                    .font(.title3)
            }
            .accessibilityElement()
            .accessibilityLabel(WidgetContent.noGoals)
            .widgetTextSize()
        }
    }
}
