import SwiftUI
import SwiftData

extension TodayView {

    // MARK: - Header

    func header(profile: UserProfile, now: Date) -> some View {
        VStack(alignment: .leading, spacing: AnchorSpacing.xs) {
            Text(now.formatted(.dateTime.weekday(.wide).day().month(.wide)))
                .font(AnchorFont.display)
                .foregroundStyle(AnchorColor.textPrimary)
                .minimumScaleFactor(0.7)
                .lineLimit(2)
                .accessibilityAddTraits(.isHeader)
            // Stacks at large text sizes so the mode name never breaks mid-word.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: AnchorSpacing.xs) {
                    dayLabelText(profile: profile)
                    Text("·")
                        .font(AnchorFont.subheadline)
                        .foregroundStyle(AnchorColor.textSecondary)
                        .accessibilityHidden(true)
                    modeMenu(profile: profile).fixedSize()
                }
                VStack(alignment: .leading, spacing: 0) {
                    dayLabelText(profile: profile)
                    modeMenu(profile: profile)
                }
            }
        }
        .padding(.top, AnchorSpacing.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
