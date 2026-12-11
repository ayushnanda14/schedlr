import Foundation
import SwiftData

/// What the briefing reads from the store, fetched once and shared by every morning in a refresh.
struct BriefingSources {
    var mode: AppMode
    var interval: DateInterval
    var blocks: [BriefingBlock]
    var deadlines: [BriefingDeadline]
    var houseTasks: [PeriodicTask]
    var gymDays: [GymReminderDay]
    var settledGymDays: Set<Date>
    var goalTitles: [String]
    /// For the suggested day's line (PLAN-019 task 7), read once for every morning.
    var dayPlan: DayPlanSources
    var sleep: SleepPlan
    /// The day Not today was tapped on Today's card.
    var dayPlanDismissed: String
}

/// Reads what the morning briefing needs from the store (PLAN-007). The briefing itself is built by
/// the pure `MorningBriefingComposer`; this only gathers plain values.
extension LocalSwiftDataStore {
    /// Opening the Morning sheet answers that day's briefing (PLAN-008 M3), as a tap on its
    /// notification does. Once a day; the identifier is outside Anchor's notification prefix, so
    /// delivery sync never matches it.
    static let briefingOpenedInAppIdentifier = "inApp.briefing"

    func recordBriefingOpenedInApp(now: Date) {
        let calendar = clock.calendar
        let identifier = Self.briefingOpenedInAppIdentifier
        let dayStart = calendar.startOfDay(for: now)
        let already = ((try? context.fetch(FetchDescriptor<NotificationEvent>(
            predicate: #Predicate { $0.requestIdentifier == identifier && $0.createdAt >= dayStart }
        ))) ?? []).contains { !$0.isDeleted }
        guard !already else { return }
        recordNotificationOutcome(
            requestIdentifier: identifier,
            kind: .morningBriefing,
            title: "Morning briefing",
            body: "",
            plannedFireAt: now,
            relatedRecordID: nil,
            outcome: .opened,
            source: .inApp,
            snoozeMinutes: 0,
            at: now
        )
    }

    /// The briefing for the morning of `day`, as of `now`. Always computed fresh.
    func morningBriefing(for day: Date, now: Date) -> MorningBriefing {
        let calendar = clock.calendar
        let start = calendar.startOfDay(for: day)
        let end = calendar.date(byAdding: .day, value: 1, to: start) ?? start
        let sources = briefingSources(in: DateInterval(start: start, end: end))
        return morningBriefing(for: day, now: now, night: briefingNight(endingOn: day), sources: sources)
    }

    func morningBriefing(for day: Date, now: Date, night: SleepWindow, sources: BriefingSources) -> MorningBriefing {
        MorningBriefingComposer(calendar: clock.calendar)
            .compose(briefingInputs(for: day, now: now, night: night, sources: sources))
    }

    /// The night that ends on the morning of `day`, moved later if the evening before ran late.
    func briefingNight(endingOn day: Date) -> SleepWindow {
        let calendar = clock.calendar
        let morning = calendar.startOfDay(for: day)
        let evening = calendar.date(byAdding: .day, value: -1, to: morning) ?? morning
        return ProposalCoordinator(repository: self, clock: clock).tonight(now: evening)
    }

    /// The next briefing time (today's if it hasn't come yet, else tomorrow's), for the alarm offer.
    func nextBriefingTime(now: Date) -> Date? {
        let calendar = clock.calendar
        let today = calendar.startOfDay(for: now)
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: today) ?? today
        var settings = briefingSettings()
        settings.enabled = true
        let nights = [today, tomorrow].map { ($0, briefingNight(endingOn: $0)) }
        return BriefingAlarmPlanner(calendar: calendar).slots(now: now, nights: nights, settings: settings).first?.fireAt
    }

    func briefingSettings() -> BriefingSettings {
        fetch(NotificationPreferences.self).first { !$0.isDeleted }?.briefing ?? .default
    }

    /// One fetch of everything the mornings in `interval` need.
    func briefingSources(in interval: DateInterval) -> BriefingSources {
        let calendar = clock.calendar
        let profile = fetch(UserProfile.self).first { !$0.isDeleted }
        let mode = profile?.currentMode ?? .normal
        let place = profile?.trainingPlace ?? .gym
        let skipEvents = fetch(NotificationEvent.self).filter { !$0.isDeleted }
        return BriefingSources(
            mode: mode,
            interval: interval,
            blocks: briefingBlocks(in: interval, skipEvents: skipEvents),
            deadlines: fetchPlanTasks(includeClosed: false).compactMap { task in
                task.deadline.map { BriefingDeadline(id: task.id, title: task.title, deadline: $0) }
            },
            houseTasks: fetchPeriodicTasks(mode: mode).filter { !(mode == .away && $0.pausesDuringAway) },
            gymDays: fetch(GymScheduleDay.self).filter { !$0.isDeleted }.map {
                GymReminderDay(weekday: $0.weekday, title: $0.splitDay.displayName, isRest: $0.splitDay == .rest, place: place)
            },
            settledGymDays: NotificationScheduler.gymSuppressedDays(context: context, skipEvents: skipEvents, calendar: calendar),
            goalTitles: fetchGoals().filter { !isPaused($0) }.map(\.title),
            dayPlan: DayPlanCoordinator(store: self).sources(in: interval, now: clock.now),
            sleep: sleepPlan(),
            dayPlanDismissed: DayPlanDismissal.day
        )
    }

    func briefingInputs(for day: Date, now: Date, night: SleepWindow, sources: BriefingSources) -> BriefingInputs {
        let calendar = clock.calendar
        let dayStart = calendar.startOfDay(for: day)
        // House tasks are due "on that day": judged from its midday, not from now.
        let dayReference = calendar.date(byAdding: .hour, value: 12, to: dayStart) ?? dayStart
        let weekday = calendar.component(.weekday, from: dayStart)
        return BriefingInputs(
            day: dayStart,
            now: now,
            mode: sources.mode,
            lastNight: night,
            blocks: sources.blocks,
            deadlines: sources.deadlines,
            dueHouseTasks: sources.houseTasks
                .filter { $0.isDueTodayOrOverdue(now: dayReference, calendar: calendar) }
                .map(\.title),
            gymDay: sources.gymDays.first { $0.weekday == weekday },
            gymSettled: sources.settledGymDays.contains(dayStart),
            goalTitles: sources.goalTitles,
            proposedBlocks: proposedBlocks(on: dayStart, now: now, night: night, sources: sources)
        )
    }

    /// Blocks in that morning's suggested day, unless accepted or Not today; only that morning's
    /// own (a briefing read on another day says nothing). Wake to wind-down, as Today plans it.
    private func proposedBlocks(on dayStart: Date, now: Date, night: SleepWindow, sources: BriefingSources) -> Int? {
        let calendar = clock.calendar
        guard calendar.isDate(now, inSameDayAs: dayStart),
              sources.dayPlanDismissed != MorningSectionRule.dayKey(dayStart, calendar: calendar) else { return nil }
        let windDown = sources.sleep.night(of: dayStart, calendar: calendar).windDownStart
        let window = DateInterval(start: night.wake, end: max(night.wake, windDown))
        return DayPlanCoordinator(store: self).proposal(now: now, window: window, sources: sources.dayPlan)?.rows.count
    }

    /// The blocks with the roles the briefing uses. Done follows the reminders' rule: completed,
    /// skipped from a reminder, or its task closed. The composer keeps each morning's own day.
    private func briefingBlocks(in interval: DateInterval, skipEvents: [NotificationEvent]) -> [BriefingBlock] {
        let done = Set(NotificationScheduler.timelineBlocks(in: interval, context: context, skipEvents: skipEvents)
            .filter(\.isDone)
            .map(\.id))
        let topics = goalTopicTitles()
        let activities = Dictionary(fetchActivities().map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let tasks = Dictionary(fetchPlanTasks(includeClosed: true).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return fetchTimeBlocks(overlapping: interval).map { (block: TimeBlock) -> BriefingBlock in
            let owner: Activity? = block.activityID.flatMap { activities[$0] }
            let task: PlanTask? = block.planTaskID.flatMap { tasks[$0] }
            var role: BriefingBlock.Role = .other
            var detail: String?
            switch block.kind {
            case .commitment:
                switch owner?.kind {
                case .exercise: role = .exercise
                case .sleep: role = .other
                default: role = .commitment
                }
            case .task:
                if block.goalID != nil || block.provenance == .routine, task == nil {
                    role = owner?.kind == .exercise ? .exercise : (block.goalID != nil ? .goalSession : .other)
                    let parts = [block.goalSessionKind?.displayName, block.goalTopicID.flatMap { topics[$0] }].compactMap { $0 }
                    detail = parts.isEmpty ? nil : parts.joined(separator: " · ")
                }
            case .buffer:
                role = .other
            }
            return BriefingBlock(
                id: block.id,
                title: task?.title ?? owner?.title ?? (block.kind == .commitment ? "Commitment" : "Scheduled task"),
                startAt: block.startAt,
                endAt: block.endAt,
                role: role,
                detail: detail,
                isDone: done.contains(block.id)
            )
        }
    }
}
