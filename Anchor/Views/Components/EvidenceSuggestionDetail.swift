import SwiftUI

/// The detail behind Today's experiment notice: what Anchor noticed, how sure it is, and what
/// it would change. Shown in a detail sheet (progressive disclosure).
struct EvidenceSuggestionDetail: View {
    let suggestion: RoutineSuggestion
    var onTry: () -> Void
    var onEdit: () -> Void
    var onDismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: AnchorSpacing.lg) {
            VStack(alignment: .leading, spacing: AnchorSpacing.xs) {
                StatusPill(text: suggestion.confidence.displayName, tone: .accent)
                Text(suggestion.title)
                    .font(AnchorFont.heading)
                    .foregroundStyle(AnchorColor.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            VStack(alignment: .leading, spacing: 0) {
                AnchorSectionHeader(title: "What Anchor noticed")
                Text(suggestion.reason)
                    .font(AnchorFont.body)
                    .foregroundStyle(AnchorColor.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(suggestion.confidenceCopy)
                    .font(AnchorFont.footnote)
                    .foregroundStyle(AnchorColor.textSecondary)
                    .padding(.top, AnchorSpacing.xs)
            }
            VStack(alignment: .leading, spacing: 0) {
                AnchorSectionHeader(title: "The change")
                Text(suggestion.proposedAction)
                    .font(AnchorFont.body)
                    .foregroundStyle(AnchorColor.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: AnchorSpacing.sm) {
                Button("Try it", action: onTry)
                    .buttonStyle(.anchorPrimary)
                    .accessibilityIdentifier("evidence.try")
                Button("Edit", action: onEdit)
                    .buttonStyle(.anchorSecondary)
                    .accessibilityIdentifier("evidence.edit")
                Button("Dismiss", action: onDismiss)
                    .buttonStyle(.anchorQuiet)
                    .accessibilityIdentifier("evidence.dismiss")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityIdentifier("evidence.card")
    }
}
