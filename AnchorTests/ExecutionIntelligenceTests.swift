import Foundation
import SwiftData
import XCTest
@testable import Anchor

/// PLAN-008: the four execution patterns (pure), the facts read from the store, and accept/undo.
@MainActor
final class ExecutionIntelligenceTests: XCTestCase {
    private let goalID = UUID()
    private var engine: ObservationEngine { ObservationEngine(calendar: calendar) }
    /// Sunday 20 September 2026, 21:00 UTC.
    private var now: Date { date(20, 21, 0) }

    // MARK: - Sessions running over

    func testSessionsThatRunOverProposeLongerSessions() throws {
        let sessions = (14...18).map { day in session(day: day, hour: 9, extended: day == 18 ? 0 : 30) }
        let observation = try XCTUnwrap(engine.sessionOverrun(sessions, now: now))
        XCTAssertEqual(observation.kind, .sessionOverrun)
        XCTAssertEqual(observation.subject, .goalSessionMinutes(goalID: goalID, goalTitle: "Study", from: 60, to: 90))
        XCTAssertEqual(observation.evidence.supportingCount, 4)
        XCTAssertEqual(observation.evidence.sampleCount, 5)
        XCTAssertEqual(observation.confidence, .moderate)
        XCTAssertEqual(observation.reason, "4 of your last 5 Study sessions ran over, by about 30 min.")
        assertNeutral(observation)
    }

    func testTooFewOrMixedOverrunsStaySilent() {
        let three = (16...18).map { session(day: $0, hour: 9, extended: 30) }
        XCTAssertNil(engine.sessionOverrun(three, now: now), "Needs at least four sessions")
        let mixed = (15...18).map { session(day: $0, hour: 9, extended: $0.isMultiple(of: 2) ? 30 : 0) }
        XCTAssertNil(engine.sessionOverrun(mixed, now: now), "Two of four isn't a pattern")
        let open = (14...18).map { day -> GoalSessionFact in
            var value = session(day: day, hour: 9, extended: 30)
            value.completedAt = nil
            return value
        }
        XCTAssertNil(engine.sessionOverrun(open, now: now), "Only completed sessions say how long they took")
    }

    func testALateDoneCountsButOneLoggedHoursLaterDoesNot() {
        var value = session(day: 18, hour: 9, extended: 0)
        value.completedAt = date(18, 10, 20)
        XCTAssertEqual(engine.overrunMinutes(value), 20)
        value.completedAt = date(18, 13, 0)
        XCTAssertEqual(engine.overrunMinutes(value), 0, "Three hours later is a late log, not a long session")
        value = session(day: 18, hour: 9, extended: 15)
        value.completedAt = value.endAt.addingTimeInterval(5 * 60)
        XCTAssertEqual(engine.overrunMinutes(value), 15, "A few minutes after the end isn't running over")
    }

    func testTheProposedLengthIsRoundedAndCapped() throws {
        let short = (14...18).map { day -> GoalSessionFact in
            var value = session(day: day, hour: 9, extended: 90)
            value.goalSessionMinutes = 30
            return value
        }
        let observation = try XCTUnwrap(engine.sessionOverrun(short, now: now))
        XCTAssertEqual(observation.subject, .goalSessionMinutes(goalID: goalID, goalTitle: "Study", from: 30, to: 60),
                       "At most twice the current length")
        let rounded = (14...18).map { session(day: $0, hour: 9, extended: 20) }
        XCTAssertEqual(try XCTUnwrap(engine.sessionOverrun(rounded, now: now)).subject,
                       .goalSessionMinutes(goalID: goalID, goalTitle: "Study", from: 60, to: 90), "Rounded up to 15 min")
    }

    func testAnOldPatternStaysSilent() {
        let old = (5...9).map { session(day: $0, hour: 9, extended: 30) }
        XCTAssertNil(engine.sessionOverrun(old, now: now), "Nothing in the last 7 days")
    }

    // MARK: - Best time of day

    func testSessionsDoneInTheMorningAndMissedInTheEveningProposeMorning() throws {
        var sessions = [8, 10, 15, 17].map { session(day: $0, hour: 8, extended: 0) }
        sessions += [9, 12, 16].map { day -> GoalSessionFact in
            var value = session(day: day, hour: 19, extended: 0)
            value.completedAt = nil
            return value
        }
        sessions = sessions.map { var value = $0; value.goalPreferredTime = .evening; return value }
        let observation = try XCTUnwrap(engine.timeOfDayFit(sessions, now: now))
        XCTAssertEqual(observation.subject, .goalPreferredTime(goalID: goalID, goalTitle: "Study", from: .evening, to: .morning))
        XCTAssertEqual(observation.reason, "You finished 4 of 4 Study sessions in the morning, and 0 of 3 in the evening.")
        XCTAssertEqual(observation.confidence, .moderate)
        assertNeutral(observation)

        let alreadyMorning = sessions.map { var value = $0; value.goalPreferredTime = .morning; return value }
        XCTAssertNil(engine.timeOfDayFit(alreadyMorning, now: now), "Nothing to change")
    }

    func testBestTimeOfDayLooksBackThreeWeeks() throws {
        XCTAssertEqual(SuggestionPolicy.timeOfDayLookbackDays, 21, "Your decision at the end-of-phase review")
        var sessions = [10, 15, 17].map { session(day: $0, hour: 8, extended: 0) }
        // Four weeks ago: outside the window, so it isn't counted.
        sessions.append(shifted(session(day: 18, hour: 8, extended: 0), days: -28))
        sessions += [9, 12, 16].map { day -> GoalSessionFact in
            var value = session(day: day, hour: 19, extended: 0)
            value.completedAt = nil
            return value
        }
        sessions = sessions.map { var value = $0; value.goalPreferredTime = .evening; return value }
        let observation = try XCTUnwrap(engine.timeOfDayFit(sessions, now: now))
        XCTAssertEqual(observation.reason, "You finished 3 of 3 Study sessions in the morning, and 0 of 3 in the evening.")
        XCTAssertEqual(observation.evidence.windowDays, 21)
    }

    private func shifted(_ value: GoalSessionFact, days: Int) -> GoalSessionFact {
        var value = value
        let offset = TimeInterval(days * 86_400)
        value.startAt += offset
        value.endAt += offset
        value.completedAt = value.completedAt.map { $0 + offset }
        return value
    }

    func testUpcomingSessionsDontCountAsMissed() {
        var sessions = [8, 10, 15, 17].map { session(day: $0, hour: 8, extended: 0) }
        sessions += [12, 16].map { day -> GoalSessionFact in
            var value = session(day: day, hour: 19, extended: 0)
            value.completedAt = nil
            return value
        }
        var tonight = session(day: 20, hour: 21, extended: 0)
        tonight.completedAt = nil
        sessions.append(tonight)
        XCTAssertNil(engine.timeOfDayFit(sessions, now: now), "Tonight's session hasn't happened yet: only two evenings")
    }

    func testPartOfDayFollowsTheLocalClockOnADaylightSavingDay() throws {
        var london = Calendar(identifier: .gregorian)
        london.timeZone = try XCTUnwrap(TimeZone(identifier: "Europe/London"))
        let engine = ObservationEngine(calendar: london)
        // Clocks go back at 02:00 on 25 October 2026.
        let morning = try XCTUnwrap(london.date(from: DateComponents(year: 2026, month: 10, day: 25, hour: 11, minute: 30)))
        let evening = try XCTUnwrap(london.date(from: DateComponents(year: 2026, month: 10, day: 25, hour: 17, minute: 0)))
        XCTAssertEqual(engine.partOfDay(morning), .morning)
        XCTAssertEqual(engine.partOfDay(evening), .evening)
    }

    // MARK: - Workouts after late work

    func testEveningWorkoutsMissedAfterLateWorkProposeMorning() throws {
        let workouts = [14, 16, 18].map { workout(day: $0, done: false, lateWork: true) }
            + [15, 17].map { workout(day: $0, done: true, lateWork: false) }
        let fitness = FitnessGoalFact(goalID: goalID, title: "Fitness", preferredTime: .evening)
        let observation = try XCTUnwrap(engine.workoutAfterLateWork(workouts, fitness: fitness, now: now))
        XCTAssertEqual(observation.subject, .goalPreferredTime(goalID: goalID, goalTitle: "Fitness", from: .evening, to: .morning))
        XCTAssertEqual(observation.evidence.supportingCount, 3)
        XCTAssertEqual(observation.evidence.sampleCount, 3, "Only late-work evenings are the sample")
        assertNeutral(observation)

        var morning = fitness
        morning.preferredTime = .morning
        XCTAssertNil(engine.workoutAfterLateWork(workouts, fitness: morning, now: now))
        XCTAssertNil(engine.workoutAfterLateWork(workouts, fitness: nil, now: now))
        let mostlyDone = workouts + [11, 12].map { workout(day: $0, done: true, lateWork: true) }
        XCTAssertNil(engine.workoutAfterLateWork(mostlyDone, fitness: fitness, now: now), "3 of 5 isn't enough")
    }

    // MARK: - Ignored reminders

    func testAReminderTypeAlmostNeverAnsweredProposesTurningItOff() throws {
        let reminders = (14...19).map { ReminderFact(kind: .movement, deliveredAt: date($0, 15, 0), answered: $0 == 14) }
        let observation = try XCTUnwrap(engine.ignoredReminders(reminders, on: [.movement], now: now))
        XCTAssertEqual(observation.subject, .reminderKind(.movement))
        XCTAssertEqual(observation.reason, "5 of the last 6 movement reminders went without a response.")
        assertNeutral(observation)
        XCTAssertNil(engine.ignoredReminders(reminders, on: [], now: now), "Already off")
    }

    func testBatchedHouseTaskRemindersCountAsHouseTaskReminders() throws {
        let reminders = (14...19).map {
            ReminderFact(kind: $0.isMultiple(of: 2) ? .periodicTaskBatch : .periodicTask, deliveredAt: date($0, 9, 0), answered: false)
        }
        let observation = try XCTUnwrap(engine.ignoredReminders(reminders, on: [.periodicTask], now: now))
        XCTAssertEqual(observation.subject, .reminderKind(.periodicTask))
    }

    func testARecentReminderIsNotIgnoredYet() {
        let reminders = (15...19).map { ReminderFact(kind: .gym, deliveredAt: date($0, 18, 0), answered: false) }
            + [ReminderFact(kind: .gym, deliveredAt: date(20, 20, 30), answered: false)]
        XCTAssertNil(engine.ignoredReminders(reminders, on: [.gym], now: now), "The 20:30 one still has time; five isn't enough")
    }

    // MARK: - From the store, and accept/undo

    func testAcceptLongerSessionsChangesTheGoalAndUndoRestoresIt() throws {
        let (store, context) = try makeStore()
        let goal = insertOverrunningGoal(context)

        let coordinator = SuggestionCoordinator(store: store)
        let suggestion = try XCTUnwrap(coordinator.evaluate())
        XCTAssertEqual(suggestion.observationKind, .sessionOverrun)
        XCTAssertEqual(suggestion.subject, .goalSessionMinutes(goalID: goal.id, goalTitle: "Study", from: 60, to: 90))
        XCTAssertEqual(suggestion.title, "Plan longer Study sessions?")
        XCTAssertEqual(suggestion.editTarget, .goalSettings)

        let token = coordinator.accept(suggestion)
        XCTAssertEqual(goal.sessionMinutes, 90)
        XCTAssertEqual(coordinator.learnedPreferences().map(\.key), [.longerGoalSessions])
        XCTAssertNil(coordinator.evaluate(), "Accepted: not asked again")

        coordinator.undoAccept(suggestionID: learnedID(token))
        XCTAssertEqual(goal.sessionMinutes, 60)
        XCTAssertTrue(coordinator.learnedPreferences().isEmpty)
    }

    func testAcceptWorksFromTheStoredSuggestionWithoutItsSubject() throws {
        let (store, context) = try makeStore()
        insertIgnoredMovementReminders(context)
        let coordinator = SuggestionCoordinator(store: store)
        var suggestion = try XCTUnwrap(coordinator.evaluate())
        XCTAssertEqual(suggestion.subject, .reminderKind(.movement))
        suggestion.subject = nil // as rebuilt from the stored record
        let token = coordinator.accept(suggestion)
        let prefs = try XCTUnwrap(store.fetch(NotificationPreferences.self).first)
        XCTAssertFalse(prefs.movementEnabled)
        XCTAssertTrue(prefs.gymEnabled, "Nothing else changes")

        coordinator.undoAccept(suggestionID: learnedID(token))
        XCTAssertTrue(prefs.movementEnabled)
    }

    func testTurningAPatternOffHidesIt() throws {
        let (store, context) = try makeStore()
        insertIgnoredMovementReminders(context)
        let coordinator = SuggestionCoordinator(store: store)
        coordinator.suggestionPreferences().ignoredRemindersEnabled = false
        coordinator.persistSuggestionPreferences()
        XCTAssertNil(coordinator.evaluate())
    }

    func testDoingTheThingAnswersAReminder() throws {
        let (store, context) = try makeStore()
        for day in 14...19 {
            let block = TimeBlock(startAt: date(day, 9, 0), endAt: date(day, 10, 0), kind: .task)
            context.insert(block)
            context.insert(NotificationEvent(requestIdentifier: "anchor.block.\(day)", kind: .timeBlock, title: "Block",
                                             body: "", plannedFireAt: date(day, 9, 0), relatedRecordID: block.id,
                                             outcome: .delivered, createdAt: date(day, 9, 0)))
            context.insert(ActivityCompletionEvent(kind: .completed, timeBlockID: block.id, plannedTitle: "Block",
                                                   actualTitle: "Block", occurredAt: date(day, 9, 50)))
        }
        try context.save()
        let facts = store.executionFacts(now: now)
        XCTAssertEqual(facts.reminders.count, 6)
        XCTAssertTrue(facts.reminders.allSatisfy(\.answered))
        XCTAssertNil(SuggestionCoordinator(store: store).evaluate())
    }

    func testLateWorkCoversAnEveningWorkout() throws {
        let (store, context) = try makeStore()
        let fitness = Goal(title: "Fitness", kind: .fitness, weeklySessions: 3, sessionMinutes: 60, preferredTime: .evening)
        context.insert(fitness)
        for day in [14, 16, 18] {
            context.insert(TimeBlock(startAt: date(day, 19, 0), endAt: date(day, 20, 0), kind: .task, goalID: fitness.id))
            let status = StatusEvent(kind: .working, startedAt: date(day, 9, 0))
            status.endedAt = date(day, 20, 30)
            context.insert(status)
        }
        context.insert(TimeBlock(startAt: date(19, 19, 0), endAt: date(19, 20, 0), kind: .task, goalID: fitness.id))
        try context.save()

        let facts = store.executionFacts(now: now)
        XCTAssertEqual(facts.eveningWorkouts.filter(\.lateWork).count, 3)
        XCTAssertEqual(facts.eveningWorkouts.count, 4)
        XCTAssertEqual(facts.fitnessGoal?.goalID, fitness.id)

        let coordinator = SuggestionCoordinator(store: store)
        let suggestion = try XCTUnwrap(coordinator.evaluate())
        XCTAssertEqual(suggestion.observationKind, .workoutAfterLateWork)
        _ = coordinator.accept(suggestion)
        XCTAssertEqual(fitness.preferredTime, .morning)
    }

    func testAnEditedValueIsAppliedButNeverAnotherGoal() throws {
        let (store, context) = try makeStore()
        let goal = insertOverrunningGoal(context)
        let coordinator = SuggestionCoordinator(store: store)
        let suggestion = try XCTUnwrap(coordinator.evaluate())
        let otherGoal = SuggestionCoordinator.sameTarget(
            .goalSessionMinutes(goalID: UUID(), goalTitle: "Other", from: 60, to: 120), suggestion.subject)
        XCTAssertFalse(otherGoal)
        let token = coordinator.accept(suggestion, editedSubject:
            .goalSessionMinutes(goalID: goal.id, goalTitle: "Study", from: 60, to: 75))
        XCTAssertEqual(goal.sessionMinutes, 75)
        coordinator.undoAccept(suggestionID: learnedID(token))
        XCTAssertEqual(goal.sessionMinutes, 60)
    }

    func testUndoKeepsAChangeYouMadeYourselfSince() throws {
        let (store, context) = try makeStore()
        let goal = insertOverrunningGoal(context)
        let coordinator = SuggestionCoordinator(store: store)
        let token = coordinator.accept(try XCTUnwrap(coordinator.evaluate()))
        XCTAssertEqual(goal.sessionMinutes, 90)
        goal.sessionMinutes = 75 // edited in the goal editor afterwards
        coordinator.undoAccept(suggestionID: learnedID(token))
        XCTAssertEqual(goal.sessionMinutes, 75, "Your edit wins over the undo")
    }

    func testUndoLeavesAReminderYouTurnedBackOnAlone() throws {
        let (store, context) = try makeStore()
        insertIgnoredMovementReminders(context)
        let coordinator = SuggestionCoordinator(store: store)
        let token = coordinator.accept(try XCTUnwrap(coordinator.evaluate()))
        let prefs = try XCTUnwrap(store.fetch(NotificationPreferences.self).first)
        prefs.movementEnabled = true
        prefs.gymEnabled = false
        coordinator.undoAccept(suggestionID: learnedID(token))
        XCTAssertTrue(prefs.movementEnabled)
        XCTAssertFalse(prefs.gymEnabled, "Undo touches only the reminder type it changed")
    }

    func testAcceptWhenTheGoalIsAlreadySetChangesNothingAndSaysSo() throws {
        let (store, context) = try makeStore()
        let goal = insertOverrunningGoal(context)
        let coordinator = SuggestionCoordinator(store: store)
        let suggestion = try XCTUnwrap(coordinator.evaluate())
        goal.sessionMinutes = 90 // changed by hand while the card was showing
        let token = coordinator.accept(suggestion)
        XCTAssertEqual(token.message, SuggestionCopy.nothingToChange)
        XCTAssertTrue(coordinator.learnedPreferences().isEmpty, "Nothing learned, nothing to undo")
        XCTAssertNil(coordinator.evaluate(), "Set aside like Not now")
    }

    func testAcceptAfterYouChangedTheGoalAppliesNothingAndRechecks() throws {
        let (store, context) = try makeStore()
        let goal = insertOverrunningGoal(context)
        let coordinator = SuggestionCoordinator(store: store)
        let suggestion = try XCTUnwrap(coordinator.evaluate()) // 60 → 90
        goal.sessionMinutes = 45 // changed by hand while the card was showing
        let token = coordinator.accept(suggestion)
        XCTAssertEqual(token.message, SuggestionCopy.goalChanged)
        XCTAssertTrue(SuggestionCoordinator.changedNothing(token), "No Undo for it")
        XCTAssertEqual(goal.sessionMinutes, 45, "Your value is kept")
        XCTAssertTrue(coordinator.learnedPreferences().isEmpty)
        let fresh = try XCTUnwrap(coordinator.evaluate(), "Not set aside: Today checks it again")
        XCTAssertEqual(fresh.subject, .goalSessionMinutes(goalID: goal.id, goalTitle: goal.title, from: 45, to: 75),
                       "Re-checked against the new value")
    }

    // MARK: - One per pattern and target (M3)

    func testAcceptingOneGoalLeavesAnotherGoalsSuggestion() throws {
        let (store, context) = try makeStore()
        let study = insertOverrunningGoal(context)
        let reading = insertOverrunningGoal(context, title: "Reading", hour: 14)
        let coordinator = SuggestionCoordinator(store: store)
        let first = try XCTUnwrap(coordinator.evaluate())
        _ = coordinator.accept(first)
        let second = try XCTUnwrap(coordinator.evaluate(), "Another goal can still get its own suggestion")
        XCTAssertEqual(second.observationKind, .sessionOverrun)
        XCTAssertNotEqual(second.subject?.targetKey, first.subject?.targetKey, "Not the goal you already answered")
        _ = coordinator.accept(second)
        XCTAssertEqual(study.sessionMinutes, 90)
        XCTAssertEqual(reading.sessionMinutes, 90)
        XCTAssertEqual(coordinator.learnedPreferences().count, 2, "Each accepted change is listed on its own")
        XCTAssertNil(coordinator.evaluate(), "Both goals answered")
    }

    func testNotNowOnOneGoalLeavesAnotherGoalsSuggestion() throws {
        let (store, context) = try makeStore()
        _ = insertOverrunningGoal(context)
        _ = insertOverrunningGoal(context, title: "Reading", hour: 14)
        let coordinator = SuggestionCoordinator(store: store)
        let first = try XCTUnwrap(coordinator.evaluate())
        coordinator.dismiss(first)
        let second = try XCTUnwrap(coordinator.evaluate())
        XCTAssertNotEqual(second.subject?.targetKey, first.subject?.targetKey)
        coordinator.dismiss(second)
        XCTAssertNil(coordinator.evaluate(), "Each set aside for 14 days")
    }

    func testResettingOneChangeLeavesTheOther() throws {
        let (store, context) = try makeStore()
        let study = insertOverrunningGoal(context)
        let reading = insertOverrunningGoal(context, title: "Reading", hour: 14)
        let coordinator = SuggestionCoordinator(store: store)
        _ = coordinator.accept(try XCTUnwrap(coordinator.evaluate()))
        _ = coordinator.accept(try XCTUnwrap(coordinator.evaluate()))
        let readingChange = try XCTUnwrap(coordinator.learnedPreferences().first { $0.explanation.contains("Reading") })
        coordinator.reset(readingChange)
        XCTAssertEqual(reading.sessionMinutes, 60, "Reset puts Reading back")
        XCTAssertEqual(study.sessionMinutes, 90, "Study keeps its accepted change")
        XCTAssertEqual(coordinator.learnedPreferences().count, 1)
    }

    func testUndoRemovesOnlyItsOwnChange() throws {
        let (store, context) = try makeStore()
        let study = insertOverrunningGoal(context)
        let reading = insertOverrunningGoal(context, title: "Reading", hour: 14)
        let coordinator = SuggestionCoordinator(store: store)
        _ = coordinator.accept(try XCTUnwrap(coordinator.evaluate()))
        let second = coordinator.accept(try XCTUnwrap(coordinator.evaluate()))
        coordinator.undoAccept(suggestionID: learnedID(second))
        XCTAssertEqual(coordinator.learnedPreferences().count, 1)
        XCTAssertEqual([study.sessionMinutes, reading.sessionMinutes].sorted(), [60, 90])
    }

    func testAChangeAcceptedBeforeTargetsStillSilencesThePattern() throws {
        let (store, context) = try makeStore()
        _ = insertOverrunningGoal(context)
        // Accepted on an M1/M2 build: the stored change names no target.
        context.insert(LearnedPreference(key: .longerGoalSessions, rollbackJSON: "", explanation: "Earlier", createdAt: now))
        try context.save()
        XCTAssertNil(SuggestionCoordinator(store: store).evaluate())
    }

    // MARK: - Deliveries from the ledger (M3)

    func testLedgerDeliveriesCountOnceAndCanBeIgnored() throws {
        let (store, context) = try makeStore()
        context.insert(NotificationPreferences())
        for day in 14...19 {
            let id = "anchor.movement.\(day)"
            // Scheduled in the morning; fired at 15:00 and cleared before Anchor ran.
            context.insert(NotificationEvent(requestIdentifier: id, kind: .movement, title: "Move", body: "",
                                             plannedFireAt: date(day, 15, 0), outcome: .scheduled,
                                             createdAt: date(day, 8, 0)))
        }
        // One the app did see: the same delivery, counted once.
        context.insert(NotificationEvent(requestIdentifier: "anchor.movement.19", kind: .movement, title: "Move", body: "",
                                         plannedFireAt: date(19, 15, 0), outcome: .delivered, createdAt: date(19, 15, 0)))
        try context.save()
        let movement = store.executionFacts(now: now).reminders.filter { $0.kind == .movement }
        XCTAssertEqual(movement.count, 6)
        let suggestion = try XCTUnwrap(SuggestionCoordinator(store: store).evaluate())
        XCTAssertEqual(suggestion.subject, .reminderKind(.movement))
    }

    // MARK: - The morning briefing (M3)

    func testTheBriefingIsOfferedOffOnlyWhileItsAlarmIsOff() throws {
        let (store, context) = try makeStore()
        let prefs = insertDeliveredBriefings(context)
        prefs.briefingAlarmEnabled = true
        let coordinator = SuggestionCoordinator(store: store)
        XCTAssertNil(coordinator.evaluate(), "Turning the briefing off would also stop your wake alarm")

        prefs.briefingAlarmEnabled = false
        let suggestion = try XCTUnwrap(coordinator.evaluate())
        XCTAssertEqual(suggestion.subject, .reminderKind(.morningBriefing))
        XCTAssertEqual(suggestion.title, "Turn off morning briefings?")
        let token = coordinator.accept(suggestion)
        XCTAssertFalse(prefs.briefingEnabled)
        coordinator.undoAccept(suggestionID: learnedID(token))
        XCTAssertTrue(prefs.briefingEnabled, "Undo turns it back on")
    }

    func testOpeningTheMorningSheetAnswersThatDaysBriefing() throws {
        let (store, context) = try makeStore()
        let prefs = insertDeliveredBriefings(context)
        prefs.briefingAlarmEnabled = false
        store.recordBriefingOpenedInApp(now: date(15, 7, 40)) // before the notification, same day
        store.recordBriefingOpenedInApp(now: date(16, 11, 0))
        store.recordBriefingOpenedInApp(now: date(16, 11, 30)) // once a day
        let opened = try context.fetch(FetchDescriptor<NotificationEvent>()).filter {
            $0.requestIdentifier == LocalSwiftDataStore.briefingOpenedInAppIdentifier
        }
        XCTAssertEqual(opened.count, 2)
        let briefings = store.executionFacts(now: now).reminders.filter { $0.kind == .morningBriefing }
        XCTAssertEqual(briefings.count, 6)
        XCTAssertEqual(briefings.filter(\.answered).count, 2)
        XCTAssertNil(SuggestionCoordinator(store: store).evaluate(), "4 of 6 ignored isn't enough")
    }

    func testBedtimeIsNeverOfferedOff() throws {
        let (store, context) = try makeStore()
        context.insert(NotificationPreferences())
        for day in 14...19 {
            context.insert(NotificationEvent(requestIdentifier: "anchor.bedtime.\(day)", kind: .bedtime, title: "Bed",
                                             body: "", plannedFireAt: date(day, 22, 0), outcome: .delivered,
                                             createdAt: date(day, 22, 0)))
        }
        try context.save()
        XCTAssertNil(SuggestionCoordinator(store: store).evaluate())
    }

    /// Six delivered briefings at 7:00, days 14–19, none tapped.
    private func insertDeliveredBriefings(_ context: ModelContext) -> NotificationPreferences {
        let prefs = NotificationPreferences()
        prefs.briefingEnabled = true
        context.insert(prefs)
        for day in 14...19 {
            context.insert(NotificationEvent(requestIdentifier: "anchor.briefing.morning.\(day)", kind: .morningBriefing,
                                             title: "Your morning", body: "", plannedFireAt: date(day, 7, 0),
                                             outcome: .delivered, createdAt: date(day, 7, 0)))
        }
        try? context.save()
        return prefs
    }

    func testTheFitnessGoalsTimeIsLeftToTheWorkoutPatterns() {
        var sessions = [8, 10, 15, 17].map { session(day: $0, hour: 8, extended: 0) }
        sessions += [9, 12, 16].map { day -> GoalSessionFact in
            var value = session(day: day, hour: 19, extended: 0)
            value.completedAt = nil
            return value
        }
        sessions = sessions.map { var value = $0; value.goalPreferredTime = .evening; return value }
        var facts = ExecutionFacts(goalSessions: sessions)
        XCTAssertEqual(engine.executionObservations(facts, now: now).map(\.kind), [.timeOfDayFit])
        facts.fitnessGoal = FitnessGoalFact(goalID: goalID, title: "Study", preferredTime: .evening)
        XCTAssertTrue(engine.executionObservations(facts, now: now).isEmpty)
    }

    func testTheGoalWithTheClearestOverrunIsChosen() throws {
        let other = UUID()
        var sessions = (14...18).map { session(day: $0, hour: 9, extended: $0 == 18 ? 0 : 30) }
        sessions += (14...18).map { day -> GoalSessionFact in
            var value = session(day: day, hour: 14, extended: 45)
            value.goalID = other
            value.goalTitle = "Reading"
            return value
        }
        let observation = try XCTUnwrap(engine.sessionOverrun(sessions, now: now))
        XCTAssertEqual(observation.subject, .goalSessionMinutes(goalID: other, goalTitle: "Reading", from: 60, to: 105))
    }

    func testASnoozedReminderCountsOnceAndAsAnswered() throws {
        let (store, context) = try makeStore()
        context.insert(NotificationPreferences())
        let id = "anchor.movement.14"
        context.insert(NotificationEvent(requestIdentifier: id, kind: .movement, title: "Move", body: "",
                                         plannedFireAt: date(14, 15, 0), outcome: .delivered, createdAt: date(14, 15, 0)))
        context.insert(NotificationEvent(requestIdentifier: id, kind: .movement, title: "Move", body: "",
                                         plannedFireAt: date(14, 15, 0), outcome: .snoozed, createdAt: date(14, 15, 5)))
        context.insert(NotificationEvent(requestIdentifier: NotificationPlanner.snoozePrefix + id, kind: .movement,
                                         title: "Move", body: "", plannedFireAt: date(14, 15, 0), outcome: .delivered,
                                         createdAt: date(14, 15, 50)))
        try context.save()
        let reminders = store.executionFacts(now: now).reminders
        XCTAssertEqual(reminders.count, 1)
        XCTAssertEqual(reminders.first?.answered, true)
    }

    /// PLAN-012: a "Still on?" follow-up isn't a reminder of its own, and a response to it answers the original.
    func testAFollowUpIsNotCountedAndItsResponseAnswersTheOriginal() throws {
        let (store, context) = try makeStore()
        context.insert(NotificationPreferences())
        let id = "anchor.gym.day.20260914"
        let again = id + NotificationPlanner.followUpSuffix
        context.insert(NotificationEvent(requestIdentifier: id, kind: .gym, title: "Gym", body: "",
                                         plannedFireAt: date(14, 15, 0), outcome: .delivered, createdAt: date(14, 15, 0)))
        context.insert(NotificationEvent(requestIdentifier: again, kind: .gym, title: "Still on? Gym", body: "",
                                         plannedFireAt: date(14, 15, 20), outcome: .delivered, createdAt: date(14, 15, 20)))
        context.insert(NotificationEvent(requestIdentifier: again, kind: .gym, title: "Still on? Gym", body: "",
                                         plannedFireAt: date(14, 15, 20), outcome: .opened, createdAt: date(14, 15, 25)))
        try context.save()
        let reminders = store.executionFacts(now: now).reminders
        XCTAssertEqual(reminders.count, 1)
        XCTAssertEqual(reminders.first?.answered, true)
    }

    func testANormalWorkingDayDoesntMakeAnEarlyEveningWorkoutLate() throws {
        let (store, context) = try makeStore()
        let fitness = Goal(title: "Fitness", kind: .fitness, weeklySessions: 3, sessionMinutes: 60, preferredTime: .evening)
        context.insert(fitness)
        context.insert(TimeBlock(startAt: date(14, 16, 0), endAt: date(14, 17, 0), kind: .task, goalID: fitness.id))
        let status = StatusEvent(kind: .working, startedAt: date(14, 9, 0))
        status.endedAt = date(14, 17, 0)
        context.insert(status)
        // Never ended: runs to the end of its day.
        context.insert(TimeBlock(startAt: date(15, 19, 0), endAt: date(15, 20, 0), kind: .task, goalID: fitness.id))
        context.insert(StatusEvent(kind: .runningLate, startedAt: date(15, 17, 30)))
        try context.save()
        let workouts = store.executionFacts(now: now).eveningWorkouts
        XCTAssertEqual(workouts.count, 1, "Only workouts from 17:00")
        XCTAssertEqual(workouts.first?.lateWork, true, "An open status still covers the evening")
    }

    /// TD-019: an undone status or late-work exception doesn't count as late work. Each is saved
    /// first and then soft-deleted, as undo does.
    func testUndoneLateWorkDoesntCoverAnEveningWorkout() throws {
        let (store, context) = try makeStore()
        let fitness = Goal(title: "Fitness", kind: .fitness, weeklySessions: 3, sessionMinutes: 60, preferredTime: .evening)
        context.insert(fitness)
        context.insert(TimeBlock(startAt: date(14, 19, 0), endAt: date(14, 20, 0), kind: .task, goalID: fitness.id))
        let status = StatusEvent(kind: .working, startedAt: date(14, 9, 0))
        status.endedAt = date(14, 20, 30)
        context.insert(status)
        context.insert(TimeBlock(startAt: date(15, 19, 0), endAt: date(15, 20, 0), kind: .task, goalID: fitness.id))
        let exception = DayException(title: "Work ran late", kind: .workRanLate, startAt: date(15, 17, 0), endAt: date(15, 21, 0))
        context.insert(exception)
        try context.save()
        XCTAssertEqual(store.executionFacts(now: now).eveningWorkouts.filter(\.lateWork).count, 2)

        status.markDeleted(at: now)
        exception.markDeleted(at: now)
        try context.save()
        let workouts = store.executionFacts(now: now).eveningWorkouts
        XCTAssertEqual(workouts.count, 2)
        XCTAssertTrue(workouts.allSatisfy { !$0.lateWork })
    }

    // MARK: - Helpers

    @discardableResult
    private func insertOverrunningGoal(_ context: ModelContext, title: String = "Study", hour: Int = 9) -> Goal {
        let goal = Goal(title: title, kind: .learning, weeklySessions: 5, sessionMinutes: 60)
        context.insert(goal)
        for day in 14...18 {
            let block = TimeBlock(startAt: date(day, hour, 0), endAt: date(day, hour + 1, 30), kind: .task, goalID: goal.id)
            context.insert(block)
            context.insert(ScheduleChangeEvent(timeBlockID: block.id, kind: .resized, beforeStartAt: date(day, hour, 0),
                                               beforeEndAt: date(day, hour + 1, 0), afterStartAt: date(day, hour, 0),
                                               afterEndAt: date(day, hour + 1, 30), reason: NowActions.extendedReason,
                                               createdAt: date(day, hour, 55)))
            context.insert(ActivityCompletionEvent(kind: .completed, timeBlockID: block.id, plannedTitle: title,
                                                   actualTitle: title, occurredAt: date(day, hour + 1, 30)))
        }
        try? context.save()
        return goal
    }

    private func session(day: Int, hour: Int, extended: Int) -> GoalSessionFact {
        let start = date(day, hour, 0)
        let end = start.addingTimeInterval(TimeInterval((60 + extended) * 60))
        return GoalSessionFact(goalID: goalID, goalTitle: "Study", goalSessionMinutes: 60, goalPreferredTime: .any,
                               startAt: start, endAt: end, extendedMinutes: extended, completedAt: end)
    }

    private func workout(day: Int, done: Bool, lateWork: Bool) -> EveningWorkoutFact {
        EveningWorkoutFact(startAt: date(day, 19, 0), endAt: date(day, 20, 0), isDone: done, lateWork: lateWork)
    }

    private func insertIgnoredMovementReminders(_ context: ModelContext) {
        context.insert(NotificationPreferences())
        for day in 14...19 {
            context.insert(NotificationEvent(requestIdentifier: "anchor.movement.\(day)", kind: .movement, title: "Move",
                                             body: "", plannedFireAt: date(day, 15, 0), outcome: .delivered,
                                             createdAt: date(day, 15, 0)))
        }
        try? context.save()
    }

    private func learnedID(_ token: UndoToken) -> UUID {
        guard case .learnedPreference(let id) = token.kind else {
            XCTFail("Expected a learned-preference undo token")
            return UUID()
        }
        return id
    }

    private func makeStore() throws -> (LocalSwiftDataStore, ModelContext) {
        let container = try ModelContainer(for: AnchorSchema.make(), configurations: [ModelConfiguration(isStoredInMemoryOnly: true)])
        containers.append(container)
        let clock = FixedAnchorClock(now: now, calendar: calendar)
        return (LocalSwiftDataStore(context: container.mainContext, clock: clock), container.mainContext)
    }

    /// Kept alive for the test: a released container takes its context's data with it.
    private var containers: [ModelContainer] = []

    private func assertNeutral(_ observation: RoutineObservation) {
        for text in [observation.reason, observation.confidenceCopy] + titleAndAction(observation) {
            let lowered = text.lowercased()
            for word in ["failed", "lazy", "discipline", "missed", "you are a", "streak"] {
                XCTAssertFalse(lowered.contains(word), "\"\(text)\" contains \"\(word)\"")
            }
        }
    }

    private func titleAndAction(_ observation: RoutineObservation) -> [String] {
        let copy = SuggestionEngine.executionCopy(observation)
        return [copy.title, copy.action]
    }

    private var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(secondsFromGMT: 0)!
        return value
    }

    private func date(_ day: Int, _ hour: Int, _ minute: Int) -> Date {
        calendar.date(from: DateComponents(calendar: calendar, year: 2026, month: 9, day: day, hour: hour, minute: minute))!
    }
}
