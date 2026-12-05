import SwiftUI

/// A calm one-line notice on Today when iOS won't deliver Anchor's reminders. Copy approved
/// 2026-12-06 (PLAN-003). Tapping opens the notification settings, which explain the fix.
struct RemindersOffBanner: View {
    var body: some View {
        NavigationLink {
            NotificationSettingsView()
        } label: {
            AnchorNotice(
                systemImage: "bell.slash",
                message: "Reminders are off. Turn them on in Settings.",
                tone: .attention,
                showsDisclosure: true
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Opens notification settings")
        .accessibilityIdentifier("today.remindersOff")
    }
}
