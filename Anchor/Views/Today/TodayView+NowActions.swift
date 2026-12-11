import SwiftUI
import SwiftData

extension TodayView {

    // MARK: - Now actions (PLAN-005)

    func extend(_ item: TodayTimelineItem, by minutes: Int, fromNow: Bool = false) {
        runNowAction("Added \(minutes) min to \(item.title)") {
            try NowActions(store: store).extend(item, byMinutes: minutes, fromNow: fromNow)
        }
    }

    func pause(_ item: TodayTimelineItem) {
        runNowAction("Paused \(item.title)") { NowActions(store: store).pause(item) }
    }

    func resume(item: TodayTimelineItem?) {
        guard let result = NowActions(store: store).resume() else { return }
        let message = result.pausedMinutes < 1
            ? "Resumed"
            : "Resumed after \(TodayFormat.duration(minutes: result.pausedMinutes))"
        registerNowUndo(result.change, message: message)
        // Offer the paused time only to the item that was paused, if it is still the one in Now.
        if let item, let paused = result.pausedBlockID, item.timeBlockID == paused, result.pausedMinutes >= 5 {
            nowOffer = .extend(item: item, minutes: result.pausedMinutes)
        }
    }

    func doneForNow(_ item: TodayTimelineItem) {
        do {
            let result = try NowActions(store: store).doneForNow(item)
            registerNowUndo(result.change, message: "\(item.title): done for now")
            if result.remainingMinutes >= 5 {
                nowOffer = .scheduleRest(item: item, minutes: result.remainingMinutes)
            }
        } catch {
            captureNotice = "Done for now works while an item is in progress."
        }
    }

    func accept(_ offer: NowOffer) {
        Haptics.light()
        nowOffer = nil
        switch offer {
        case .extend(let item, let minutes):
            extend(item, by: minutes)
        case .scheduleRest(let item, let minutes):
            do {
                if let rest = try NowActions(store: store).scheduleRest(of: item, minutes: minutes) {
                    let time = rest.startAt.formatted(date: .omitted, time: .shortened)
                    let when = store.clock.calendar.isDate(rest.startAt, inSameDayAs: store.clock.now)
                        ? "today at \(time)"
                        : "tomorrow at \(time)"
                    registerNowUndo(rest.change, message: "Rest of \(item.title) planned for \(when)")
                } else {
                    captureNotice = "No room left today or tomorrow for the rest of \(item.title)."
                }
            } catch {
                captureNotice = error.localizedDescription
            }
        }
    }

    private func runNowAction(_ message: String, _ action: () throws -> NowActionChange) {
        do {
            registerNowUndo(try action(), message: message)
        } catch {
            captureNotice = error.localizedDescription
        }
    }

    private func registerNowUndo(_ change: NowActionChange, message: String) {
        undoCoordinator.register(UndoToken(message: message, kind: .nowAction(change)))
        nowOffer = nil
        captureNotice = nil
        refreshProposal()
    }

    /// TD-018: a status left running past wind-down ends there; say so once, with Undo.
    func showAutoEndedStatus() {
        store.endForgottenStatusIfNeeded()
        // Another Undo is showing: keep the notice for later rather than replace it.
        guard undoCoordinator.token == nil, let status = store.takeAutoEndedStatusNotice(), let endedAt = status.endedAt else { return }
        let time = endedAt.formatted(date: .omitted, time: .shortened)
        undoCoordinator.register(UndoToken(message: "Ended \(status.title) at \(time)", kind: .autoEndedStatus(status.id)))
    }

    func registerStatusUndo(_ change: StatusChange, message: String) {
        guard !change.isEmpty else { return }
        undoCoordinator.register(UndoToken(message: message, kind: .status(change)))
        nowOffer = nil
        captureNotice = nil
        refreshProposal()
        Haptics.light()
    }
}
