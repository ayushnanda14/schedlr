import SwiftUI
import SwiftData


/// Above the tabs on Today: the late-night switch and quick capture, kept compact.
struct TodayBottomBar: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(AnchorCapturePresentation.self) private var capture
    @Query(filter: #Predicate<UserProfile> { $0.isDeleted == false }) private var profiles: [UserProfile]

    private var profile: UserProfile? { profiles.first }

    var body: some View {
        HStack(alignment: .center, spacing: AnchorSpacing.md) {
            if let profile, profile.currentMode != .away {
                lateNightButton(profile: profile)
            }
            Spacer(minLength: 0)
            Button {
                capture.showCapture = true
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(AnchorColor.onInk)
                    .frame(width: 36, height: 36)
                    .background(AnchorColor.textPrimary, in: Circle())
                    .frame(width: 44, height: 44)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Add to today")
            .accessibilityIdentifier(AnchorAID.todayAdd)
        }
        .padding(.leading, AnchorSpacing.lg)
        .padding(.trailing, AnchorSpacing.xs)
    }

    /// A quiet toggle: a moon and "Running late", sage when on.
    private func lateNightButton(profile: UserProfile) -> some View {
        let isOn = profile.lateNightModeActiveToday
        return Button {
            if isOn {
                profile.lateNightModeActiveToday = false
                profile.lateNightActivatedOn = nil
                profile.markDirty()
            } else {
                profile.activateLateNightMode()
            }
            modelContext.saveLogged()
            NotificationScheduler.refreshSoon(context: modelContext)
            Haptics.light()
        } label: {
            HStack(spacing: AnchorSpacing.sm) {
                Image(systemName: isOn ? "moon.fill" : "moon")
                    .accessibilityHidden(true)
                Text(isOn ? "Running late · evening shortened" : "Running late tonight")
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .font(AnchorFont.subheadline)
            .foregroundStyle(isOn ? AnchorColor.accentStrong : AnchorColor.textSecondary)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Running late tonight")
        .accessibilityValue(isOn ? "On" : "Off")
        .accessibilityAddTraits(.isToggle)
        .accessibilityHint("Moves leftover evening items out of the current list")
        .accessibilityIdentifier("today.lateNight")
    }
}
