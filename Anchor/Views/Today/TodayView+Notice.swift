import SwiftUI
import SwiftData

extension TodayView {

    // MARK: - Notice slot

    /// Notices fall into three independent groups, so feedback never hides a state that needs
    /// the user (PLAN-004 review): reminders being off; feedback on the last action (undo, or a
    /// capture result); and one planning suggestion (a proposed change, an experiment, or
    /// schedule pressure). Each group shows at most one notice.
    @ViewBuilder
    func noticeSlot(profile: UserProfile, now: Date) -> some View {
        let planning = profile.currentMode != .away
        VStack(alignment: .leading, spacing: AnchorSpacing.sm) {
            if notificationStatus?.needsAttention == true {
                RemindersOffBanner()
            }
            if showsAlarmOffer {
                AnchorNotice(
                    systemImage: "alarm",
                    message: BriefingAlarmOfferCopy.cardMessage(at: alarmOfferTime),
                    tone: .accent,
                    secondaryActionTitle: "Not now",
                    secondaryAction: { answerAlarmOffer(allow: false) },
                    actionTitle: "Allow",
                    action: { answerAlarmOffer(allow: true) }
                )
                .accessibilityIdentifier("today.alarmOffer")
            }
            feedbackNotice
            if planning {
                planningNotice(now: now)
            }
        }
    }
}
