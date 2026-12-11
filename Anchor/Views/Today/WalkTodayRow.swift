import SwiftUI

/// Today's walk under "Also today" (PLAN-016, gallery screen 4): Done / Skip today until you
/// answer, then the answer. With today's steps (PLAN-016 task 5) it shows them against the target.
struct WalkTodayRow: View {
    let stepTarget: Int
    let status: WalkDayStatus?
    /// Nil without step counting or Motion & Fitness: the row is as it was before steps.
    var steps: Int?
    let onAnswer: (WalkDayStatus) -> Void

    enum Content: Equatable {
        /// Task 4's row: the answer, or Done / Skip today.
        case answer
        /// Steps against the target; `reached` shows it done.
        case steps(Int, reached: Bool)
    }

    /// A skipped day, or one marked done under the target, keeps its answer; otherwise known
    /// steps show against the target.
    static func content(status: WalkDayStatus?, steps: Int?, target: Int) -> Content {
        guard let steps, status != .skipped else { return .answer }
        if steps >= target { return .steps(steps, reached: true) }
        return status == nil ? .steps(steps, reached: false) : .answer
    }

    var body: some View {
        switch Self.content(status: status, steps: steps, target: stepTarget) {
        case .steps(let steps, let reached): stepsRow(steps, reached: reached)
        case .answer: answerRow(stepTarget.formatted())
        }
    }

    /// "5,200 of 8,000 steps" with a progress line and the answers; at or over the target, done.
    private func stepsRow(_ steps: Int, reached: Bool) -> some View {
        let text = reached
            ? "Walk · \(steps.formatted()) steps — done for today"
            : "Walk · \(steps.formatted()) of \(stepTarget.formatted()) steps"
        let label = reached
            ? "Walk, \(steps.formatted()) steps, done for today"
            : "Walk, \(steps.formatted()) of \(stepTarget.formatted()) steps"
        return VStack(alignment: .leading, spacing: AnchorSpacing.sm) {
            VStack(alignment: .leading, spacing: AnchorSpacing.sm) {
                title(text, isDone: reached)
                AnchorProgressLine(value: Double(steps) / Double(max(1, stepTarget)))
                    .padding(.leading, 24 + AnchorSpacing.md)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(label)
            .accessibilityIdentifier("today.walk")
            if !reached { answerButtons }
        }
        .padding(.vertical, AnchorSpacing.md)
    }

    @ViewBuilder
    private func answerRow(_ target: String) -> some View {
        switch status {
        case .done:
            title("Walk · done for today", isDone: true)
                .padding(.vertical, AnchorSpacing.md)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Walk, done for today")
                .accessibilityIdentifier("today.walk")
        case .skipped:
            title("Walk · skipped today", isDone: true, systemImage: "figure.walk")
                .padding(.vertical, AnchorSpacing.md)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Walk, skipped today")
                .accessibilityIdentifier("today.walk")
        case nil:
            VStack(alignment: .leading, spacing: AnchorSpacing.xs) {
                title("Walk · aim for \(target) steps", isDone: false)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Walk, aim for \(target) steps")
                    .accessibilityIdentifier("today.walk")
                answerButtons
            }
            .padding(.vertical, AnchorSpacing.md)
        }
    }

    private var answerButtons: some View {
        HStack(spacing: AnchorSpacing.sm) {
            Button("Done") { onAnswer(.done) }
                .buttonStyle(.anchorSecondary)
                .accessibilityLabel("Walk done")
                .accessibilityIdentifier("today.walk.done")
            Button("Skip today") { onAnswer(.skipped) }
                .buttonStyle(.anchorQuiet)
                .accessibilityLabel("Skip today's walk")
                .accessibilityIdentifier("today.walk.skip")
        }
        .padding(.leading, 24 + AnchorSpacing.md)
    }

    private func title(_ text: String, isDone: Bool, systemImage: String? = nil) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: AnchorSpacing.md) {
            Image(systemName: systemImage ?? (isDone ? "checkmark" : "figure.walk"))
                .font(AnchorFont.subheadline)
                .foregroundStyle(isDone && systemImage == nil ? AnchorColor.accentStrong : AnchorColor.textSecondary)
                .frame(width: 24)
                .accessibilityHidden(true)
            Text(text)
                .font(AnchorFont.body)
                .foregroundStyle(isDone ? AnchorColor.textSecondary : AnchorColor.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
