import Foundation

struct UndoToken: Identifiable, Equatable {
    enum Kind: Equatable {
        case checklist(UUID)
        case periodicTask(UUID)
        case proposal(PlanProposal)
        case scheduleShift(item: TodayTimelineItem, beforeStart: Date?, beforeEnd: Date?)
        case routineStep(UUID)
        case activityEvent(UUID)
        case learnedPreference(UUID)
        case status(StatusChange)
        case nowAction(NowActionChange)
        /// Goal sessions a plan created (PLAN-006).
        case goalSessions([UUID])
        /// A status that ended on its own at wind-down (TD-018).
        case autoEndedStatus(UUID)
        /// The day's walk answer (PLAN-016).
        case walk(Date)
        /// A home workout log (PLAN-019).
        case homeWorkout(HomeWorkoutSave)
        /// The blocks an accepted suggested day created (PLAN-019 task 7).
        case suggestedDay([UUID])
    }

    var id: UUID
    var message: String
    var kind: Kind

    init(id: UUID = UUID(), message: String, kind: Kind) {
        self.id = id
        self.message = message
        self.kind = kind
    }
}
