import SwiftUI

/// Shown when the local store cannot be opened. Never offers to delete or reset data (ADR-001).
struct StoreUnavailableView: View {
    let errorCode: String

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AnchorSpacing.md) {
                Image(systemName: "externaldrive.badge.exclamationmark")
                    .font(.system(size: 28, weight: .light))
                    .foregroundStyle(AnchorColor.attention)
                    .accessibilityHidden(true)

                Text("Anchor couldn't open your data")
                    .font(AnchorFont.heading)
                    .foregroundStyle(AnchorColor.textPrimary)
                    .accessibilityAddTraits(.isHeader)

                Text("Nothing has been deleted. Your data is still on this iPhone.")
                    .font(AnchorFont.body)
                    .foregroundStyle(AnchorColor.textPrimary)

                Text("Try closing and reopening Anchor. If this keeps happening, keep this build installed and don't delete the app — that would remove your data.")
                    .font(AnchorFont.callout)
                    .foregroundStyle(AnchorColor.textSecondary)

                Text("Error: \(errorCode)")
                    .font(AnchorFont.footnote)
                    .foregroundStyle(AnchorColor.textSecondary)
                    .textSelection(.enabled)
            }
            .padding(AnchorSpacing.xl)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(AnchorColor.background.ignoresSafeArea())
    }
}

#Preview {
    StoreUnavailableView(errorCode: "NSCocoaErrorDomain 134110")
}
