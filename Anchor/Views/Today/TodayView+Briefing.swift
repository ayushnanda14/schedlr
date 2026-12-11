import SwiftUI
import SwiftData

extension TodayView {

    // MARK: - Morning briefing (PLAN-007)

    private var morningDoneDay: String { LaunchMode.isUITesting ? uiTestDoneDay : briefingDoneDay }

    func markMorningDone(at now: Date) {
        let key = MorningSectionRule.dayKey(now, calendar: store.clock.calendar)
        if LaunchMode.isUITesting { uiTestDoneDay = key } else { briefingDoneDay = key }
    }

    func showsMorning(at now: Date) -> Bool {
        let enabled = notificationPrefs.first?.briefingEnabled ?? true
        if LaunchMode.forcesMorningSection {
            return enabled && morningDoneDay != MorningSectionRule.dayKey(now, calendar: store.clock.calendar)
        }
        guard let morningWake else { return false }
        return MorningSectionRule(calendar: store.clock.calendar).isVisible(
            now: now,
            wake: morningWake,
            enabled: enabled,
            doneDay: morningDoneDay
        )
    }

    /// Recomputed on appear and on return to the app; the sheet recomputes when it opens.
    func refreshMorning() {
        let now = store.clock.now
        morningWake = store.briefingNight(endingOn: now).wake
        morningBriefing = store.morningBriefing(for: now, now: now)
        alarmOfferTime = showsAlarmOffer ? store.nextBriefingTime(now: now) : nil
        asksAboutSleep = store.needsSleepAnswer(now: now)
    }

    /// False when nothing was logged (a time outside last night), so the sheet stays open.
    func logSleep(at bedtime: Date) -> Bool {
        let change = store.logBedtime(at: bedtime)
        guard !change.isEmpty else { return false }
        showSleepQuestion = false
        let time = bedtime.formatted(date: .omitted, time: .shortened)
        registerStatusUndo(change, message: "Slept at \(time)")
        refreshMorning()
        return true
    }

    func openBriefing() {
        let now = store.clock.now
        morningBriefing = store.morningBriefing(for: now, now: now)
        store.recordBriefingOpenedInApp(now: now)
        showBriefing = true
    }

    /// Waits for setup to finish (Today has no content before a profile exists). Read-only detail
    /// sheets give way to the briefing; an open editor isn't interrupted, and Today with its
    /// Morning section is underneath it.
    func consumeBriefingRequest() {
        guard deepLinks?.briefingRequested == true, profile != nil else { return }
        deepLinks?.briefingRequested = false
        let editing = showStatusSheet || capture.showCapture || editingItem != nil || previewProposal != nil
            || noteTarget != nil || editingSuggestion != nil || editingDay != nil || showUsualDay
        guard !editing else { return }
        if showGlanceDetail || showEvidenceDetail {
            showGlanceDetail = false
            showEvidenceDetail = false
            // Present after the other sheet has gone; SwiftUI drops a sheet presented mid-dismissal.
            Task {
                try? await Task.sleep(for: .milliseconds(450))
                openBriefing()
            }
        } else {
            openBriefing()
        }
    }

    /// The one-time alarm card, for installs that had Anchor before the briefing (new installs
    /// answer it as the last setup step). Not shown once alarms are already allowed.
    var showsAlarmOffer: Bool {
        guard let prefs = notificationPrefs.first else { return false }
        return prefs.briefingEnabled && prefs.briefingAlarmEnabled && !prefs.briefingAlarmCardAnswered
            && BriefingAlarmScheduler.systemClient?.authorization != .authorized
    }

    func answerAlarmOffer(allow: Bool) {
        let context = modelContext
        Task {
            await BriefingAlarmScheduler.answerOffer(allow: allow, context: context)
            refreshMorning()
        }
    }

    @ViewBuilder
    var feedbackNotice: some View {
        if let token = undoCoordinator.token {
            AnchorNotice(systemImage: "arrow.uturn.backward", message: token.message, tone: .accent, actionTitle: "Undo") {
                undoCoordinator.undo(using: store)
                refreshMorning()
                // An offer follows the action just undone; acting on it now would double-book.
                nowOffer = nil
                refreshProposal()
                refreshSuggestion()
            }
            .accessibilityIdentifier("undo.banner")
        } else if let captureNotice {
            AnchorNotice(systemImage: "checkmark", message: captureNotice)
                .accessibilityIdentifier("today.captureNotice")
        }
    }

    @ViewBuilder
    func planningNotice(now: Date) -> some View {
        if let nowOffer {
            AnchorNotice(systemImage: "clock.arrow.circlepath", message: nowOffer.message, tone: .accent, actionTitle: nowOffer.actionTitle) {
                accept(nowOffer)
            }
            .accessibilityIdentifier("today.nowOffer")
        } else if let activeProposal {
            AnchorNotice(systemImage: "arrow.triangle.swap", message: activeProposal.reason, tone: .accent, actionTitle: "Review") {
                previewProposal = activeProposal
            }
            .accessibilityIdentifier("proposal.notice")
        } else if let goalOffer, shownDayProposal(at: now) == nil {
            AnchorNotice(
                systemImage: "target",
                message: goalOfferMessage(goalOffer),
                tone: .accent,
                secondaryActionTitle: "Not now",
                secondaryAction: { dismissGoalOffer(goalOffer) },
                actionTitle: "Add",
                action: { acceptGoalOffer(goalOffer) }
            )
            .accessibilityIdentifier("today.goalOffer")
        } else if let evidenceSuggestion {
            AnchorNotice(systemImage: "lightbulb", message: evidenceSuggestion.title, tone: .accent, actionTitle: "Review") {
                showEvidenceDetail = true
            }
            .accessibilityIdentifier("evidence.notice")
        } else if let summary = pressureSummary(at: now) {
            AnchorNotice(systemImage: "gauge.with.dots.needle.67percent", message: summary, tone: .attention, actionTitle: "Replan") {
                refreshProposal()
                if let activeProposal {
                    previewProposal = activeProposal
                } else {
                    captureNotice = "Nothing needs to move."
                }
            }
            .accessibilityIdentifier("pressure.summary")
        }
    }
}
