import Foundation
import SwiftData
import XCTest
@testable import Anchor

/// Proves stores written by earlier schema versions still open with the current schema (ADR-001).
@MainActor
final class SchemaMigrationTests: XCTestCase {
    private var workDir: URL!

    override func setUpWithError() throws {
        workDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("SchemaMigrationTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: workDir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: workDir)
    }

    func testSchemaVersionsRegisterTheirModels() {
        XCTAssertEqual(AnchorSchemaV1.models.count, 27)
        XCTAssertEqual(AnchorSchemaV2.models.count, 29)
        XCTAssertEqual(AnchorSchemaV3.models.count, 32)
        XCTAssertEqual(AnchorSchemaV4.models.count, 32)
        XCTAssertEqual(AnchorSchemaV5.models.count, 32)
        XCTAssertEqual(AnchorSchemaV6.models.count, 32)
        XCTAssertEqual(AnchorSchemaV7.models.count, 33)
        XCTAssertEqual(AnchorSchemaV8.models.count, 34)
        XCTAssertEqual(AnchorSchema.make().entities.count, 34)
        XCTAssertEqual(AnchorMigrationPlan.schemas.count, 8)
        XCTAssertEqual(AnchorMigrationPlan.stages.count, 7)
    }

    /// PLAN-019: a store written by V7 migrates to V8, keeps its records, leaves every checklist item
    /// on, and has no usual days until something creates them.
    func testV7StoreMigratesToV8() throws {
        let url = try copyFixture(named: "AnchorStore-v7")
        do {
            let container = try makeContainer(url: url)
            let context = container.mainContext
            XCTAssertEqual(try context.fetch(FetchDescriptor<UserProfile>()).first?.age, MigrationFixture.profileAge)
            XCTAssertEqual(try context.fetch(FetchDescriptor<WorkoutSession>()).first?.setLogs.count, MigrationFixture.setLogCount)
            XCTAssertEqual(try context.fetchCount(FetchDescriptor<Goal>()), 1)
            XCTAssertEqual(try context.fetchCount(FetchDescriptor<ChecklistCompletionEvent>()), 1)
            XCTAssertEqual(try context.fetchCount(FetchDescriptor<NotificationPreferences>()), 1)
            let items = try context.fetch(FetchDescriptor<DailyChecklistItem>())
            XCTAssertEqual(items.count, 10)
            XCTAssertTrue(items.allSatisfy(\.isActive))
            XCTAssertEqual(try context.fetchCount(FetchDescriptor<UsualDay>()), 0)

            items[0].isActive = false
            UsualDay.ensure(in: context)
            try context.save()
        }
        let reopened = try makeContainer(url: url)
        let context = reopened.mainContext
        XCTAssertEqual(try context.fetch(FetchDescriptor<DailyChecklistItem>()).filter { !$0.isActive }.count, 1)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<UsualDay>()), 7)
    }

    func testUsualDayDefaults() {
        let days = UsualDay.defaults()
        XCTAssertEqual(days.map(\.weekday), Array(1...7))
        XCTAssertEqual(days.map(\.isWorkDay), [false, true, true, true, true, true, false])
        for day in days {
            XCTAssertEqual(day.workStartMinute, 600)
            XCTAssertEqual(day.workEndMinute, 1140)
            XCTAssertEqual(day.lunchMinute, 810)
            XCTAssertEqual(day.dinnerMinute, 1230)
            XCTAssertTrue(day.includesWorkout && day.includesGoalSessions && day.includesWindDown)
        }
    }

    func testUsualDayEnsureIsIdempotent() throws {
        let container = try ModelContainer(for: AnchorSchema.make(), configurations: [ModelConfiguration(isStoredInMemoryOnly: true)])
        let context = container.mainContext
        UsualDay.ensure(in: context)
        UsualDay.ensure(in: context)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<UsualDay>()), 7)

        // Edited days are left alone.
        let monday = try XCTUnwrap(try context.fetch(FetchDescriptor<UsualDay>()).first { $0.weekday == 2 })
        monday.workStartMinute = 540
        UsualDay.ensure(in: context)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<UsualDay>()), 7)
        XCTAssertEqual(monday.workStartMinute, 540)
    }

    /// PLAN-016: a store written by V6 migrates to V7, keeps its records, leaves every exercise and the
    /// profile on gym, gets the walk settings at their defaults, and accepts walk days.
    func testV6StoreMigratesToV7() throws {
        let url = try copyFixture(named: "AnchorStore-v6")
        let day = Calendar(identifier: .gregorian).startOfDay(for: MigrationFixture.referenceDate)
        do {
            let container = try makeContainer(url: url)
            let context = container.mainContext
            let profile = try XCTUnwrap(try context.fetch(FetchDescriptor<UserProfile>()).first)
            XCTAssertEqual(profile.age, MigrationFixture.profileAge)
            XCTAssertEqual(profile.trainingPlace, .gym)
            XCTAssertEqual(try context.fetch(FetchDescriptor<WorkoutSession>()).first?.setLogs.count, MigrationFixture.setLogCount)
            XCTAssertEqual(try context.fetchCount(FetchDescriptor<Goal>()), 1)
            XCTAssertEqual(try context.fetchCount(FetchDescriptor<GymScheduleDay>()), 7)
            let exercises = try context.fetch(FetchDescriptor<Exercise>())
            XCTAssertEqual(exercises.count, 25)
            XCTAssertTrue(exercises.allSatisfy { $0.place == .gym })
            let prefs = try XCTUnwrap(try context.fetch(FetchDescriptor<NotificationPreferences>()).first)
            XCTAssertTrue(prefs.walkEnabled)
            XCTAssertEqual(prefs.walkStepTarget, 8000)
            XCTAssertEqual(prefs.walkFirstHour, 13)
            XCTAssertEqual(prefs.walkFirstMinute, 30)
            XCTAssertEqual(prefs.walkSecondHour, 18)
            XCTAssertEqual(prefs.walkSecondMinute, 30)
            XCTAssertFalse(prefs.stepCountEnabled)
            XCTAssertTrue(prefs.wakeCheckEnabled && prefs.followUpEnabled, "V6 settings are kept")
            XCTAssertEqual(try context.fetchCount(FetchDescriptor<WalkDay>()), 0)

            context.insert(WalkDay(date: day, status: .done, stepCount: 9100))
            profile.trainingPlace = .home
            prefs.walkStepTarget = 10000
            try context.save()
        }
        let reopened = try makeContainer(url: url)
        let context = reopened.mainContext
        let walk = try XCTUnwrap(try context.fetch(FetchDescriptor<WalkDay>()).first)
        XCTAssertEqual(walk.date, day)
        XCTAssertEqual(walk.status, .done)
        XCTAssertEqual(walk.stepCount, 9100)
        XCTAssertEqual(try context.fetch(FetchDescriptor<UserProfile>()).first?.trainingPlace, .home)
        XCTAssertEqual(try context.fetch(FetchDescriptor<NotificationPreferences>()).first?.walkStepTarget, 10000)
    }

    func testWalkDayDateIsStartOfDay() {
        let calendar = Calendar(identifier: .gregorian)
        XCTAssertEqual(WalkDay(date: MigrationFixture.referenceDate, status: .done, calendar: calendar).date,
                       calendar.startOfDay(for: MigrationFixture.referenceDate))
    }

    /// The snapshot mirrors the V7 walk settings with the same defaults.
    func testWalkSettingsSnapshotDefaults() {
        let snapshot = NotificationPreferences().snapshot
        XCTAssertEqual(snapshot, .default)
        XCTAssertTrue(snapshot.walkEnabled)
        XCTAssertEqual(snapshot.walkStepTarget, 8000)
        XCTAssertEqual(snapshot.walkFirstHour, 13)
        XCTAssertEqual(snapshot.walkFirstMinute, 30)
        XCTAssertEqual(snapshot.walkSecondHour, 18)
        XCTAssertEqual(snapshot.walkSecondMinute, 30)
        XCTAssertFalse(snapshot.stepCountEnabled)
    }

    /// PLAN-012: a store written by V5 migrates to V6, keeps its records, and gets the wake check and
    /// sleep follow-up settings at their defaults.
    func testV5StoreMigratesToV6() throws {
        let url = try copyFixture(named: "AnchorStore-v5")
        do {
            let container = try makeContainer(url: url)
            let context = container.mainContext
            XCTAssertEqual(try context.fetch(FetchDescriptor<UserProfile>()).first?.age, MigrationFixture.profileAge)
            XCTAssertEqual(try context.fetch(FetchDescriptor<WorkoutSession>()).first?.setLogs.count, MigrationFixture.setLogCount)
            XCTAssertEqual(try context.fetchCount(FetchDescriptor<Goal>()), 1)
            XCTAssertEqual(try context.fetchCount(FetchDescriptor<RoutineSuggestionRecord>()), 1)
            let prefs = try XCTUnwrap(try context.fetch(FetchDescriptor<NotificationPreferences>()).first)
            XCTAssertTrue(prefs.wakeCheckEnabled)
            XCTAssertEqual(prefs.wakeCheckDelayMinutes, 10)
            XCTAssertTrue(prefs.sleepQuestionEnabled)
            XCTAssertTrue(prefs.followUpEnabled)
            XCTAssertTrue(try XCTUnwrap(try context.fetch(FetchDescriptor<SuggestionPreferences>()).first).sessionOverrunEnabled,
                          "V5 settings are kept")

            prefs.wakeCheckDelayMinutes = 20
            try context.save()
        }
        let reopened = try makeContainer(url: url)
        let prefs = try XCTUnwrap(try reopened.mainContext.fetch(FetchDescriptor<NotificationPreferences>()).first)
        XCTAssertEqual(prefs.wakeCheckDelayMinutes, 20)
    }

    /// PLAN-008: a store written by V4 (fixture generated from the Phase 5a build) migrates to V5,
    /// keeps its records and its briefing settings, and gets the new pattern switches, all on.
    func testV4StoreMigratesToV5() throws {
        let url = try copyFixture(named: "AnchorStore-v4")
        do {
            let container = try makeContainer(url: url)
            let context = container.mainContext
            XCTAssertEqual(try context.fetch(FetchDescriptor<UserProfile>()).first?.age, MigrationFixture.profileAge)
            XCTAssertEqual(try context.fetch(FetchDescriptor<WorkoutSession>()).first?.setLogs.count, MigrationFixture.setLogCount)
            XCTAssertEqual(try context.fetchCount(FetchDescriptor<Goal>()), 1)
            XCTAssertEqual(try context.fetchCount(FetchDescriptor<RoutineSuggestionRecord>()), 1)
            let notifications = try XCTUnwrap(try context.fetch(FetchDescriptor<NotificationPreferences>()).first)
            XCTAssertEqual(notifications.briefingOffsetMinutes, MigrationFixture.briefingOffsetMinutes, "V4 settings are kept")
            XCTAssertTrue(notifications.briefingAlarmCardAnswered)
            let prefs = try XCTUnwrap(try context.fetch(FetchDescriptor<SuggestionPreferences>()).first)
            XCTAssertTrue(prefs.sessionOverrunEnabled)
            XCTAssertTrue(prefs.timeOfDayFitEnabled)
            XCTAssertTrue(prefs.workoutAfterLateWorkEnabled)
            XCTAssertTrue(prefs.ignoredRemindersEnabled)
            XCTAssertTrue(prefs.morningGymEnabled, "Existing switches are kept")

            prefs.timeOfDayFitEnabled = false
            try context.save()
        }
        let reopenedContainer = try makeContainer(url: url)
        let prefs = try XCTUnwrap(try reopenedContainer.mainContext.fetch(FetchDescriptor<SuggestionPreferences>()).first)
        XCTAssertFalse(prefs.timeOfDayFitEnabled)
        XCTAssertTrue(prefs.sessionOverrunEnabled)
    }

    /// Rollback to a Phase 5a build after V5 has opened the store. Its plan (V1 → V4) doesn't
    /// know V5, so it can't open the store and shows the error screen; nothing is lost. Back on
    /// V5 everything is still there (ADR-001 rollback trade-off for V5).
    func testRollbackToPhase5aBuildAfterV5() throws {
        let url = try copyFixture(named: "AnchorStore-v4")
        do {
            let v5 = try makeContainer(url: url)
            v5.mainContext.insert(WeightEntry(date: MigrationFixture.referenceDate, weightKg: 80))
            try v5.mainContext.save()
        }
        let v4 = Schema(versionedSchema: AnchorSchemaV4.self)
        XCTAssertThrowsError(try ModelContainer(
            for: v4,
            migrationPlan: Phase5aMigrationPlan.self,
            configurations: [ModelConfiguration(schema: v4, url: url)]
        ))
        XCTAssertFalse(AnchorStoreOpener.mayUseV1Bridge(storeURL: url))
        let backContainer = try makeContainer(url: url)
        let back = backContainer.mainContext
        XCTAssertEqual(try back.fetchCount(FetchDescriptor<WeightEntry>()), 1)
        XCTAssertEqual(try back.fetchCount(FetchDescriptor<Goal>()), 1)
        XCTAssertEqual(try back.fetch(FetchDescriptor<NotificationPreferences>()).first?.briefingOffsetMinutes,
                       MigrationFixture.briefingOffsetMinutes)
    }

    /// PLAN-007: a store written by V3 (fixture generated from the Phase 4 build) migrates to V4,
    /// keeps its records including goals, and gets the briefing defaults.
    func testV3StoreMigratesToV4() throws {
        let url = try copyFixture(named: "AnchorStore-v3")
        do {
            let container = try makeContainer(url: url)
            let context = container.mainContext
            XCTAssertEqual(try context.fetch(FetchDescriptor<UserProfile>()).first?.age, MigrationFixture.profileAge)
            XCTAssertEqual(try context.fetch(FetchDescriptor<WorkoutSession>()).first?.setLogs.count, MigrationFixture.setLogCount)
            XCTAssertEqual(try context.fetchCount(FetchDescriptor<SleepSchedule>()), 1)
            XCTAssertEqual(try context.fetchCount(FetchDescriptor<Goal>()), 1)
            let prefs = try XCTUnwrap(try context.fetch(FetchDescriptor<NotificationPreferences>()).first)
            XCTAssertTrue(prefs.briefingEnabled)
            XCTAssertEqual(prefs.briefingOffsetMinutes, 0)
            XCTAssertTrue(prefs.briefingAlarmEnabled)
            XCTAssertFalse(prefs.briefingAlarmCardAnswered)
            XCTAssertTrue(prefs.gymEnabled, "Existing settings are kept")

            prefs.briefingOffsetMinutes = 20
            prefs.briefingAlarmEnabled = false
            prefs.briefingAlarmCardAnswered = true
            try context.save()
        }
        let reopenedContainer = try makeContainer(url: url)
        let reopened = reopenedContainer.mainContext
        let prefs = try XCTUnwrap(try reopened.fetch(FetchDescriptor<NotificationPreferences>()).first)
        XCTAssertEqual(prefs.briefingOffsetMinutes, 20)
        XCTAssertFalse(prefs.briefingAlarmEnabled)
        XCTAssertTrue(prefs.briefingAlarmCardAnswered)
        XCTAssertEqual(try reopened.fetchCount(FetchDescriptor<Goal>()), 1)
    }

    /// Rollback to a Phase 4 build after V4 has opened the store. That build's plan (V1 → V3)
    /// doesn't know V4, so it can't open the store, and its opener won't take the V1 bridge for a
    /// store with V2 or later models: it shows the error screen and nothing is lost. Back on V4
    /// everything is still there (ADR-001 rollback trade-off for V4).
    func testRollbackToPhase4BuildAfterV4() throws {
        let url = try copyFixture(named: "AnchorStore-v3")
        do {
            let v4 = try makeContainer(url: url)
            v4.mainContext.insert(WeightEntry(date: MigrationFixture.referenceDate, weightKg: 80))
            try v4.mainContext.save()
        }
        let v3 = Schema(versionedSchema: AnchorSchemaV3.self)
        XCTAssertThrowsError(try ModelContainer(
            for: v3,
            migrationPlan: Phase4MigrationPlan.self,
            configurations: [ModelConfiguration(schema: v3, url: url)]
        ))
        XCTAssertFalse(AnchorStoreOpener.mayUseV1Bridge(storeURL: url))
        let backContainer = try makeContainer(url: url)
        let back = backContainer.mainContext
        XCTAssertEqual(try back.fetchCount(FetchDescriptor<WeightEntry>()), 1)
        XCTAssertEqual(try back.fetchCount(FetchDescriptor<Goal>()), 1)
        XCTAssertEqual(try back.fetchCount(FetchDescriptor<UserProfile>()), 1)
    }

    /// PLAN-006: a store written by V2 (fixture generated from the Phase 3 build) migrates to V3,
    /// keeps its records including V2's sleep schedule, and accepts goals and goal sessions.
    func testV2StoreMigratesToV3() throws {
        let url = try copyFixture(named: "AnchorStore-v2")
        let goalID: UUID
        do {
            let container = try makeContainer(url: url)
            let context = container.mainContext
            XCTAssertEqual(try context.fetch(FetchDescriptor<UserProfile>()).first?.age, MigrationFixture.profileAge)
            let sessions = try context.fetch(FetchDescriptor<WorkoutSession>())
            XCTAssertEqual(sessions.first?.setLogs.count, MigrationFixture.setLogCount)
            XCTAssertEqual(try context.fetchCount(FetchDescriptor<SleepSchedule>()), 1)
            XCTAssertEqual(try context.fetchCount(FetchDescriptor<GymScheduleDay>()), 7)
            let planTask = try XCTUnwrap(try context.fetch(FetchDescriptor<PlanTask>()).first)
            let block = try XCTUnwrap(try context.fetch(FetchDescriptor<TimeBlock>()).first)
            XCTAssertEqual(block.planTaskID, planTask.id)
            XCTAssertNil(block.goalID, "New optional property must be empty")
            XCTAssertNil(block.goalSessionKind)
            XCTAssertEqual(try context.fetchCount(FetchDescriptor<Goal>()), 0)

            let goal = Goal(title: "Interview prep", kind: .interviewPrep, weeklySessions: 4, sessionMinutes: 60)
            goalID = goal.id
            context.insert(goal)
            context.insert(GoalTopic(goalID: goal.id, title: "Graphs"))
            context.insert(GoalMilestone(goalID: goal.id, title: "First mock"))
            block.goalID = goal.id
            block.goalSessionKind = .study
            try context.save()
        }
        let reopenedContainer = try makeContainer(url: url)
        let reopened = reopenedContainer.mainContext
        let goal = try XCTUnwrap(try reopened.fetch(FetchDescriptor<Goal>()).first)
        XCTAssertEqual(goal.id, goalID)
        XCTAssertEqual(goal.kind, .interviewPrep)
        XCTAssertEqual(goal.fixedWeekdays, [])
        XCTAssertEqual(try reopened.fetchCount(FetchDescriptor<GoalTopic>()), 1)
        XCTAssertEqual(try reopened.fetchCount(FetchDescriptor<GoalMilestone>()), 1)
        XCTAssertEqual(try reopened.fetch(FetchDescriptor<TimeBlock>()).first?.goalSessionKind, .study)
    }

    /// Only stores with nothing beyond V1's models may take the V1 bridge; a V2 or later store
    /// would lose its newer records there (found in PLAN-006 step 1).
    func testOnlyPreV2StoresMayUseTheV1Bridge() throws {
        XCTAssertTrue(AnchorStoreOpener.mayUseV1Bridge(storeURL: try copyFixture(named: "AnchorStore-v0-init")))
        XCTAssertTrue(AnchorStoreOpener.mayUseV1Bridge(storeURL: try copyFixture(named: "AnchorStore-v1")))
        XCTAssertFalse(AnchorStoreOpener.mayUseV1Bridge(storeURL: try copyFixture(named: "AnchorStore-v2")))
        XCTAssertFalse(AnchorStoreOpener.mayUseV1Bridge(storeURL: try copyFixture(named: "AnchorStore-v3")))
        let missing = workDir.appendingPathComponent("missing.store")
        XCTAssertFalse(AnchorStoreOpener.mayUseV1Bridge(storeURL: missing))
    }

    /// Every older fixture reaches the current version through the whole chain.
    func testEveryOlderFixtureOpensAsCurrent() throws {
        let goals = ["AnchorStore-v0": 0, "AnchorStore-v0-init": 0, "AnchorStore-v1": 0, "AnchorStore-v2": 0, "AnchorStore-v3": 1, "AnchorStore-v4": 1, "AnchorStore-v5": 1, "AnchorStore-v6": 1, "AnchorStore-v7": 1]
        for (name, goalCount) in goals.sorted(by: { $0.key < $1.key }) {
            let container = try makeContainer(url: copyFixture(named: name))
            let context = container.mainContext
            XCTAssertEqual(try context.fetchCount(FetchDescriptor<UserProfile>()), 1, name)
            XCTAssertEqual(try context.fetchCount(FetchDescriptor<Goal>()), goalCount, name)
            for prefs in try context.fetch(FetchDescriptor<NotificationPreferences>()) {
                XCTAssertTrue(prefs.briefingEnabled, name)
                XCTAssertTrue(prefs.briefingAlarmEnabled, name)
                XCTAssertEqual(prefs.briefingAlarmCardAnswered, name == "AnchorStore-v4", name)
                XCTAssertTrue(prefs.wakeCheckEnabled && prefs.sleepQuestionEnabled && prefs.followUpEnabled, name)
                XCTAssertEqual(prefs.wakeCheckDelayMinutes, 10, name)
                XCTAssertTrue(prefs.walkEnabled && !prefs.stepCountEnabled, name)
                XCTAssertEqual(prefs.walkStepTarget, 8000, name)
            }
            XCTAssertEqual(try context.fetch(FetchDescriptor<UserProfile>()).first?.trainingPlace, .gym, name)
            // V7 seeds 20 home exercises of its own; older stores have only the gym ones.
            XCTAssertEqual(try context.fetch(FetchDescriptor<Exercise>()).filter { $0.place == .home }.count,
                           name == "AnchorStore-v7" ? 20 : 0, name)
            XCTAssertEqual(try context.fetchCount(FetchDescriptor<WalkDay>()), 0, name)
            XCTAssertTrue(try context.fetch(FetchDescriptor<DailyChecklistItem>()).allSatisfy(\.isActive), name)
            XCTAssertEqual(try context.fetchCount(FetchDescriptor<UsualDay>()), 0, name)
            for prefs in try context.fetch(FetchDescriptor<SuggestionPreferences>()) {
                XCTAssertTrue(prefs.sessionOverrunEnabled && prefs.timeOfDayFitEnabled
                              && prefs.workoutAfterLateWorkEnabled && prefs.ignoredRemindersEnabled, name)
            }
        }
    }

    /// Rollback to a Phase 3 build after V3 has opened the store. That build's plan (V1 → V2)
    /// doesn't know V3, so its first open fails; its opener then retries through the V1 bridge.
    /// Records what survives that path (ADR-001 rollback trade-off for V3).
    func testRollbackToPhase3BuildAfterV3() throws {
        let url = try copyFixture(named: "AnchorStore-v2")
        do {
            let v3 = try makeContainer(url: url)
            v3.mainContext.insert(Goal(title: "Fitness", kind: .fitness, weeklySessions: 3, sessionMinutes: 60))
            v3.mainContext.insert(WeightEntry(date: MigrationFixture.referenceDate, weightKg: 80))
            try v3.mainContext.save()
        }
        let v2 = Schema(versionedSchema: AnchorSchemaV2.self)
        XCTAssertThrowsError(try ModelContainer(
            for: v2,
            migrationPlan: Phase3MigrationPlan.self,
            configurations: [ModelConfiguration(schema: v2, url: url)]
        ))
        // The Phase 3 opener's fallback: the V1 bridge, then the V1 → V2 plan again. The bridge
        // infers a lightweight migration down to V1's shape, so records of models V1 doesn't
        // have (statuses, the sleep schedule, goals) are dropped. V1 records survive.
        let v1 = Schema(versionedSchema: AnchorSchemaV1.self)
        _ = try ModelContainer(
            for: v1,
            migrationPlan: AnchorV1BridgePlan.self,
            configurations: [ModelConfiguration(schema: v1, url: url)]
        )
        do {
            let older = try ModelContainer(
                for: v2,
                migrationPlan: Phase3MigrationPlan.self,
                configurations: [ModelConfiguration(schema: v2, url: url)]
            )
            let context = older.mainContext
            XCTAssertEqual(try context.fetchCount(FetchDescriptor<AnchorSchemaV2.UserProfile>()), 1)
            XCTAssertEqual(try context.fetchCount(FetchDescriptor<AnchorSchemaV2.WeightEntry>()), 1)
            XCTAssertEqual(try context.fetchCount(FetchDescriptor<AnchorSchemaV2.SetLog>()), MigrationFixture.setLogCount)
            XCTAssertEqual(try context.fetchCount(FetchDescriptor<AnchorSchemaV2.SleepSchedule>()), 0)
        }
        let back = try makeContainer(url: url)
        XCTAssertEqual(try back.mainContext.fetchCount(FetchDescriptor<UserProfile>()), 1)
        XCTAssertEqual(try back.mainContext.fetchCount(FetchDescriptor<Goal>()), 0)
    }

    /// PLAN-005: a store written by V1 (fixture generated before V2 existed) migrates (now through to V3),
    /// keeps its records, gets the new defaults, and accepts the new models.
    func testV1StoreMigratesToV2() throws {
        let url = try copyFixture(named: "AnchorStore-v1")
        do {
            let container = try makeContainer(url: url)
            let context = container.mainContext
            let profiles = try context.fetch(FetchDescriptor<UserProfile>())
            XCTAssertEqual(profiles.count, 1)
            XCTAssertEqual(profiles.first?.age, MigrationFixture.profileAge)
            let sessions = try context.fetch(FetchDescriptor<WorkoutSession>())
            XCTAssertEqual(sessions.first?.setLogs.count, MigrationFixture.setLogCount)
            let planTask = try XCTUnwrap(try context.fetch(FetchDescriptor<PlanTask>()).first)
            XCTAssertEqual(planTask.title, MigrationFixture.planTaskTitle)
            XCTAssertEqual(try context.fetch(FetchDescriptor<TimeBlock>()).first?.planTaskID, planTask.id)
            for prefs in try context.fetch(FetchDescriptor<NotificationPreferences>()) {
                XCTAssertTrue(prefs.blockRemindersEnabled, "New property must default to on")
            }
            XCTAssertEqual(try context.fetchCount(FetchDescriptor<StatusEvent>()), 0)
            XCTAssertEqual(try context.fetchCount(FetchDescriptor<SleepSchedule>()), 0)

            context.insert(StatusEvent(kind: .working, startedAt: MigrationFixture.referenceDate))
            context.insert(SleepSchedule())
            try context.save()
        }
        let reopened = try makeContainer(url: url)
        XCTAssertEqual(try reopened.mainContext.fetchCount(FetchDescriptor<StatusEvent>()), 1)
        XCTAssertEqual(try reopened.mainContext.fetchCount(FetchDescriptor<SleepSchedule>()), 1)
        XCTAssertEqual(try reopened.mainContext.fetchCount(FetchDescriptor<UserProfile>()), 1)
    }

    func testUnversionedV0StoreOpensAsV1AndKeepsRecords() throws {
        let container = try openFixtureCopy()
        let context = container.mainContext

        let profiles = try context.fetch(FetchDescriptor<UserProfile>())
        XCTAssertEqual(profiles.count, 1)
        XCTAssertEqual(profiles.first?.age, MigrationFixture.profileAge)
        XCTAssertEqual(profiles.first?.currentMode, .livingAlone)

        let sessions = try context.fetch(FetchDescriptor<WorkoutSession>())
        XCTAssertEqual(sessions.count, 1)
        XCTAssertEqual(sessions.first?.notes, MigrationFixture.sessionNotes)
        XCTAssertEqual(sessions.first?.setLogs.count, MigrationFixture.setLogCount)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<SetLog>()), MigrationFixture.setLogCount)

        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Exercise>()), 25)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<ChecklistCompletionEvent>()), 1)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<PeriodicTaskCompletionEvent>()), 1)

        let planTask = try XCTUnwrap(try context.fetch(FetchDescriptor<PlanTask>()).first)
        XCTAssertEqual(planTask.title, MigrationFixture.planTaskTitle)
        let block = try XCTUnwrap(try context.fetch(FetchDescriptor<TimeBlock>()).first)
        XCTAssertEqual(block.planTaskID, planTask.id)

        let suggestion = try XCTUnwrap(try context.fetch(FetchDescriptor<RoutineSuggestionRecord>()).first)
        XCTAssertEqual(suggestion.title, MigrationFixture.suggestionTitle)
    }

    func testMigratedStoreReopensAndAcceptsWrites() throws {
        let url = try copyFixture()
        do {
            let first = try makeContainer(url: url)
            first.mainContext.insert(WeightEntry(date: MigrationFixture.referenceDate, weightKg: 80))
            try first.mainContext.save()
        }
        let second = try makeContainer(url: url)
        XCTAssertEqual(try second.mainContext.fetchCount(FetchDescriptor<WeightEntry>()), 1)
        XCTAssertEqual(try second.mainContext.fetchCount(FetchDescriptor<UserProfile>()), 1)
    }

    /// The very first build (92a465f) had 20 of the 27 models. A device that last ran that build must still
    /// open: its shape matches no version, so it goes through the V1 bridge, then V1 → V2.
    func testInitCommitStoreOpensThroughBridge() throws {
        let url = try copyFixture(named: "AnchorStore-v0-init")
        let container = try makeContainer(url: url)
        XCTAssertEqual(try container.mainContext.fetchCount(FetchDescriptor<UserProfile>()), 1)
        XCTAssertEqual(try container.mainContext.fetchCount(FetchDescriptor<Exercise>()), 25)
        XCTAssertEqual(try container.mainContext.fetchCount(FetchDescriptor<RoutineStep>()), 0)
    }

    /// Rollback safety (ADR-001): a store opened through the V1 plan must still open with the
    /// pre-versioning container that builds up to 8da4ee3 used.
    func testV1OpenedStoreStillOpensWithPreVersioningContainer() throws {
        let url = try copyFixture()
        do {
            let versioned = try makeContainer(url: url)
            versioned.mainContext.insert(WeightEntry(date: MigrationFixture.referenceDate, weightKg: 80))
            try versioned.mainContext.save()
        }
        let legacySchema = Schema(AnchorSchemaV1.models)
        let legacy = try ModelContainer(
            for: legacySchema,
            configurations: [ModelConfiguration(schema: legacySchema, url: url)]
        )
        XCTAssertEqual(try legacy.mainContext.fetchCount(FetchDescriptor<UserProfile>()), 1)
        XCTAssertEqual(try legacy.mainContext.fetchCount(FetchDescriptor<WeightEntry>()), 1)
        XCTAssertEqual(try legacy.mainContext.fetchCount(FetchDescriptor<SetLog>()), MigrationFixture.setLogCount)
    }

    /// Rollback to a Phase 0–2 build (V1-only plan) after V2 has opened the store: the older build
    /// still opens it and keeps every V1 record. Records only V2 knows about (statuses, the sleep
    /// schedule) don't survive the round trip. Documents the ADR-001 rollback trade-off for V2.
    func testRollbackToV1BuildKeepsV1RecordsAndDropsV2OnlyRecords() throws {
        let url = try copyFixture(named: "AnchorStore-v1")
        do {
            let v2 = try makeContainer(url: url)
            v2.mainContext.insert(StatusEvent(kind: .working, startedAt: MigrationFixture.referenceDate))
            v2.mainContext.insert(WeightEntry(date: MigrationFixture.referenceDate, weightKg: 80))
            try v2.mainContext.save()
        }
        do {
            let v1 = Schema(versionedSchema: AnchorSchemaV1.self)
            let older = try ModelContainer(
                for: v1,
                migrationPlan: AnchorV1BridgePlan.self,
                configurations: [ModelConfiguration(schema: v1, url: url)]
            )
            XCTAssertEqual(try older.mainContext.fetchCount(FetchDescriptor<AnchorSchemaV1.UserProfile>()), 1)
            XCTAssertEqual(try older.mainContext.fetchCount(FetchDescriptor<AnchorSchemaV1.WeightEntry>()), 1)
        }
        let back = try makeContainer(url: url)
        XCTAssertEqual(try back.mainContext.fetchCount(FetchDescriptor<UserProfile>()), 1)
        XCTAssertEqual(try back.mainContext.fetchCount(FetchDescriptor<WeightEntry>()), 1)
        XCTAssertEqual(try back.mainContext.fetchCount(FetchDescriptor<StatusEvent>()), 0)
    }

    // MARK: - Helpers

    private func openFixtureCopy() throws -> ModelContainer {
        try makeContainer(url: copyFixture())
    }

    private func copyFixture(named name: String = "AnchorStore-v0") throws -> URL {
        let bundle = Bundle(for: Self.self)
        let source = try XCTUnwrap(
            bundle.url(forResource: name, withExtension: "store", subdirectory: "Fixtures"),
            "Fixture store \(name) missing from test bundle"
        )
        let destination = workDir.appendingPathComponent("\(name).store")
        try FileManager.default.copyItem(at: source, to: destination)
        return destination
    }

    /// The same open path the app uses, including the V1 bridge.
    private func makeContainer(url: URL) throws -> ModelContainer {
        try AnchorStoreOpener.open { schema in
            ModelConfiguration(schema: schema, url: url)
        }
    }
}

/// The migration plan Phase 3 builds shipped: V1 and V2 with one lightweight stage.
private enum Phase3MigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [AnchorSchemaV1.self, AnchorSchemaV2.self] }
    static var stages: [MigrationStage] { [AnchorMigrationPlan.v1ToV2] }
}

/// The migration plan Phase 4 builds shipped: V1 to V3 with two lightweight stages.
private enum Phase4MigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [AnchorSchemaV1.self, AnchorSchemaV2.self, AnchorSchemaV3.self] }
    static var stages: [MigrationStage] { [AnchorMigrationPlan.v1ToV2, AnchorMigrationPlan.v2ToV3] }
}

/// The migration plan Phase 5a builds shipped: V1 to V4 with three lightweight stages.
private enum Phase5aMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] {
        [AnchorSchemaV1.self, AnchorSchemaV2.self, AnchorSchemaV3.self, AnchorSchemaV4.self]
    }
    static var stages: [MigrationStage] {
        [AnchorMigrationPlan.v1ToV2, AnchorMigrationPlan.v2ToV3, AnchorMigrationPlan.v3ToV4]
    }
}
