import SwiftUI

/// A calm one-line notice on Today when iOS won't deliver Anchor's reminders. Copy approved
/// 2026-12-06 (PLAN-003). Tapping opens the notification settings, which explain the fix.
struct RemindersOffBanner: View {
    var body: some View {
        NavigationLink {
            NotificationSettingsView()
        } label: {
            HStack(alignment: .center, spacing: 8) {
                Image(systemName: "bell.slash")
                    .font(AnchorFont.captionEmphasized)
                    .foregroundStyle(AnchorColor.accentStrong)
                    .frame(width: 28, height: 28)
                    .background(AnchorColor.accentSoft)
                    .clipShape(Circle())
                    .accessibilityHidden(true)
                Text("Reminders are off. Turn them on in Settings.")
                    .font(AnchorFont.footnote)
                    .foregroundStyle(AnchorColor.textSecondary)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(AnchorFont.captionEmphasized)
                    .foregroundStyle(AnchorColor.textSecondary)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .anchorSurface(.raised)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens notification settings")
        .accessibilityIdentifier("today.remindersOff")
    }
}
