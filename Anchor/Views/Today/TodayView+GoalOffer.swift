import SwiftUI
import SwiftData

extension TodayView {

    // MARK: - Goal offer (PLAN-006)

    func refreshGoalOffer() {
        guard let profile, profile.currentMode != .away else {
            goalOffer = nil
            return
        }
        goalOffer = GoalCoordinator(store: store).todayOffer(now: store.clock.now, excluding: dismissedGoalIDsToday)
    }

    func goalOfferMessage(_ offer: ProposedGoalSession) -> String {
        let minutes = Int(offer.endAt.timeIntervalSince(offer.startAt) / 60)
        let time = offer.startAt.formatted(date: .omitted, time: .shortened)
        return "\(TodayFormat.duration(minutes: minutes)) of \(offer.title) fits at \(time). Add it?"
    }

    func acceptGoalOffer(_ shown: ProposedGoalSession) {
        // The offer may have been on screen for hours; plan it again from now and only add it
        // if the same goal still has a slot today (PLAN-006 review).
        let coordinator = GoalCoordinator(store: store)
        guard let offer = coordinator.todayOffer(now: store.clock.now, excluding: dismissedGoalIDsToday),
              offer.goalID == shown.goalID, offer.startAt == shown.startAt else {
            refreshGoalOffer()
            captureNotice = "Your day changed, so nothing was added. Check the new suggestion."
            return
        }
        goalOffer = nil
        do {
            let created = try coordinator.apply(GoalWeekPlan(sessions: [offer], unfit: [:]))
            undoCoordinator.register(UndoToken(message: "Added \(offer.title) at \(offer.startAt.formatted(date: .omitted, time: .shortened))", kind: .goalSessions(created)))
            captureNotice = nil
            Haptics.light()
        } catch {
            captureNotice = "Couldn't add the session. Nothing was changed."
        }
        refreshProposal()
    }

    /// "Not now" hides this goal's offer until tomorrow; ignoring it is fine too.
    func dismissGoalOffer(_ offer: ProposedGoalSession) {
        dismissedGoalOffers = GoalOfferDismissals.adding(
            offer.goalID, to: dismissedGoalOffers, on: store.clock.now, calendar: store.clock.calendar
        )
        refreshGoalOffer()
    }

    private var dismissedGoalIDsToday: Set<UUID> {
        GoalOfferDismissals.dismissed(in: dismissedGoalOffers, on: store.clock.now, calendar: store.clock.calendar)
    }

    func refreshProposal() {
        refreshGoalOffer()
        refreshDayPlan()
        guard let profile, profile.currentMode != .away else {
            activeProposal = nil
            return
        }
        activeProposal = ProposalCoordinator(repository: store, clock: store.clock)
            .makeProposal(now: store.clock.now)
    }

    func refreshSuggestion() {
        guard let profile, profile.currentMode != .away else {
            evidenceSuggestion = nil
            return
        }
        evidenceSuggestion = SuggestionCoordinator(store: store).evaluate()
    }

    func acceptSuggestion(
        _ suggestion: RoutineSuggestion,
        editedGymHour: Int? = nil,
        editedSnoozeMinutes: Int? = nil,
        editedSubject: ObservationSubject? = nil
    ) {
        let token = SuggestionCoordinator(store: store).accept(
            suggestion,
            editedGymHour: editedGymHour,
            editedSnoozeMinutes: editedSnoozeMinutes,
            editedSubject: editedSubject
        )
        if SuggestionCoordinator.changedNothing(token) {
            // Nothing to undo: say so instead of offering Undo.
            evidenceSuggestion = nil
            captureNotice = token.message
            if SuggestionCoordinator.goalChanged(token) { refreshSuggestion() }
            return
        }
        undoCoordinator.register(token)
        captureNotice = nil
        evidenceSuggestion = nil
        Haptics.light()
    }

    func dismissSuggestion(_ suggestion: RoutineSuggestion) {
        SuggestionCoordinator(store: store).dismiss(suggestion)
        evidenceSuggestion = nil
    }

    func applyProposal(_ proposal: PlanProposal) {
        do {
            let applied = try ProposalCoordinator(repository: store, clock: store.clock).apply(proposal)
            undoCoordinator.register(UndoToken(message: applied.reason, kind: .proposal(applied)))
            activeProposal = nil
            captureNotice = nil
            Haptics.light()
        } catch {
            captureNotice = error.localizedDescription
        }
    }

    func resetLateNightIfNeeded() {
        guard let profile else { return }
        profile.resetLateNightIfNeeded()
        modelContext.saveLogged()
    }

    func loadNotificationStatus() {
        Task { notificationStatus = await NotificationScheduler.status(context: modelContext) }
    }

    func refreshNotifications() {
        NotificationScheduler.refreshSoon(context: modelContext)
    }
}
