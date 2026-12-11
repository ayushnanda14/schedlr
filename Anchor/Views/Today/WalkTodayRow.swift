import SwiftUI

/// Today's walk under "Also today" (PLAN-016, gallery screen 4): Done / Skip today until you
/// answer, then the answer.
struct WalkTodayRow: View {
    let stepTarget: Int
    let status: WalkDayStatus?
    let onAnswer: (WalkDayStatus) -> Void

    var body: some View {
        let target = stepTarget.formatted()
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
            .padding(.vertical, AnchorSpacing.md)
        }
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
