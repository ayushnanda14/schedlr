import CoreData
import SwiftData

/// Single entry point for the persisted schema. See ADR-001.
enum AnchorSchema {
    /// The schema version the app currently reads and writes.
    typealias Current = AnchorSchemaV8

    static func make() -> Schema {
        Schema(versionedSchema: Current.self)
    }
}

/// Version 1: the 27 models as they existed at commit 8da4ee3, before versioning was introduced.
///
/// Frozen in PLAN-005 step 1: its model definitions are the nested copies in
/// `AnchorSchemaV1.swift`, not the live top-level types (ADR-001 rule 2).
enum AnchorSchemaV1: VersionedSchema {
    static let versionIdentifier = Schema.Version(1, 0, 0)

    static var models: [any PersistentModel.Type] {
        [
            AnchorSchemaV1.UserProfile.self,
            AnchorSchemaV1.WeightEntry.self,
            AnchorSchemaV1.Exercise.self,
            AnchorSchemaV1.WorkoutSession.self,
            AnchorSchemaV1.SetLog.self,
            AnchorSchemaV1.PeriodicTask.self,
            AnchorSchemaV1.DailyChecklistItem.self,
            AnchorSchemaV1.SkincareNightLog.self,
            AnchorSchemaV1.GymScheduleDay.self,
            AnchorSchemaV1.NotificationPreferences.self,
            AnchorSchemaV1.ChecklistCompletionEvent.self,
            AnchorSchemaV1.PeriodicTaskCompletionEvent.self,
            AnchorSchemaV1.Activity.self,
            AnchorSchemaV1.PlanTask.self,
            AnchorSchemaV1.TimeBlock.self,
            AnchorSchemaV1.ScheduleConstraint.self,
            AnchorSchemaV1.ScheduleChangeEvent.self,
            AnchorSchemaV1.DayException.self,
            AnchorSchemaV1.NotificationEvent.self,
            AnchorSchemaV1.ActionEvent.self,
            AnchorSchemaV1.RoutineStep.self,
            AnchorSchemaV1.RoutineCompletionEvent.self,
            AnchorSchemaV1.ActivityCompletionEvent.self,
            AnchorSchemaV1.RoutineSuggestionRecord.self,
            AnchorSchemaV1.SuggestionResponseEvent.self,
            AnchorSchemaV1.LearnedPreference.self,
            AnchorSchemaV1.SuggestionPreferences.self,
        ]
    }
}

/// Version 2 (PLAN-005): adds `StatusEvent` and `SleepSchedule`, and
/// `NotificationPreferences.blockRemindersEnabled` (default true). All lightweight (ADR-001 rule 5).
///
/// Frozen in PLAN-006 step 1: its model definitions are the nested copies in
/// `AnchorSchemaV2.swift`, not the live top-level types (ADR-001 rule 2).
enum AnchorSchemaV2: VersionedSchema {
    static let versionIdentifier = Schema.Version(2, 0, 0)

    static var models: [any PersistentModel.Type] {
        [
            UserProfile.self,
            WeightEntry.self,
            Exercise.self,
            WorkoutSession.self,
            SetLog.self,
            PeriodicTask.self,
            DailyChecklistItem.self,
            SkincareNightLog.self,
            GymScheduleDay.self,
            NotificationPreferences.self,
            ChecklistCompletionEvent.self,
            PeriodicTaskCompletionEvent.self,
            Activity.self,
            PlanTask.self,
            TimeBlock.self,
            ScheduleConstraint.self,
            ScheduleChangeEvent.self,
            DayException.self,
            NotificationEvent.self,
            ActionEvent.self,
            RoutineStep.self,
            RoutineCompletionEvent.self,
            ActivityCompletionEvent.self,
            RoutineSuggestionRecord.self,
            SuggestionResponseEvent.self,
            LearnedPreference.self,
            SuggestionPreferences.self,
            StatusEvent.self,
            SleepSchedule.self,
        ]
    }
}

/// Version 3 (PLAN-006): adds `Goal`, `GoalTopic` and `GoalMilestone`, the optional
/// `TimeBlock.goalID`, `goalTopicID` and `goalSessionKindRaw`, and the optional
/// `ActivityCompletionEvent.note`. All lightweight (ADR-001 rule 5).
///
/// Frozen in PLAN-007 step 2: its model definitions are the nested copies in
/// `AnchorSchemaV3.swift`, not the live top-level types (ADR-001 rule 2).
enum AnchorSchemaV3: VersionedSchema {
    static let versionIdentifier = Schema.Version(3, 0, 0)

    static var models: [any PersistentModel.Type] {
        [
            UserProfile.self,
            WeightEntry.self,
            Exercise.self,
            WorkoutSession.self,
            SetLog.self,
            PeriodicTask.self,
            DailyChecklistItem.self,
            SkincareNightLog.self,
            GymScheduleDay.self,
            NotificationPreferences.self,
            ChecklistCompletionEvent.self,
            PeriodicTaskCompletionEvent.self,
            Activity.self,
            PlanTask.self,
            TimeBlock.self,
            ScheduleConstraint.self,
            ScheduleChangeEvent.self,
            DayException.self,
            NotificationEvent.self,
            ActionEvent.self,
            RoutineStep.self,
            RoutineCompletionEvent.self,
            ActivityCompletionEvent.self,
            RoutineSuggestionRecord.self,
            SuggestionResponseEvent.self,
            LearnedPreference.self,
            SuggestionPreferences.self,
            StatusEvent.self,
            SleepSchedule.self,
            Goal.self,
            GoalTopic.self,
            GoalMilestone.self,
        ]
    }
}

/// Version 4 (PLAN-007): adds the morning briefing settings to
/// `NotificationPreferences`: `briefingEnabled`, `briefingOffsetMinutes`, `briefingAlarmEnabled` and
/// `briefingAlarmCardAnswered`, all with defaults. Lightweight (ADR-001 rule 5).
///
/// Frozen in PLAN-008 step 1: its model definitions are the nested copies in
/// `AnchorSchemaV4.swift`, not the live top-level types (ADR-001 rule 2).
enum AnchorSchemaV4: VersionedSchema {
    static let versionIdentifier = Schema.Version(4, 0, 0)

    static var models: [any PersistentModel.Type] {
        [
            UserProfile.self,
            WeightEntry.self,
            Exercise.self,
            WorkoutSession.self,
            SetLog.self,
            PeriodicTask.self,
            DailyChecklistItem.self,
            SkincareNightLog.self,
            GymScheduleDay.self,
            NotificationPreferences.self,
            ChecklistCompletionEvent.self,
            PeriodicTaskCompletionEvent.self,
            Activity.self,
            PlanTask.self,
            TimeBlock.self,
            ScheduleConstraint.self,
            ScheduleChangeEvent.self,
            DayException.self,
            NotificationEvent.self,
            ActionEvent.self,
            RoutineStep.self,
            RoutineCompletionEvent.self,
            ActivityCompletionEvent.self,
            RoutineSuggestionRecord.self,
            SuggestionResponseEvent.self,
            LearnedPreference.self,
            SuggestionPreferences.self,
            StatusEvent.self,
            SleepSchedule.self,
            Goal.self,
            GoalTopic.self,
            GoalMilestone.self,
        ]
    }
}

/// Version 5 (PLAN-008): adds the execution-intelligence switches to
/// `SuggestionPreferences`: `sessionOverrunEnabled`, `timeOfDayFitEnabled`,
/// `workoutAfterLateWorkEnabled` and `ignoredRemindersEnabled`, all defaulting to true.
/// Lightweight (ADR-001 rule 5).
///
/// Frozen in PLAN-012 step 1: its model definitions are the nested copies in
/// `AnchorSchemaV5.swift`, not the live top-level types (ADR-001 rule 2).
enum AnchorSchemaV5: VersionedSchema {
    static let versionIdentifier = Schema.Version(5, 0, 0)

    static var models: [any PersistentModel.Type] {
        [
            AnchorSchemaV5.UserProfile.self,
            AnchorSchemaV5.WeightEntry.self,
            AnchorSchemaV5.Exercise.self,
            AnchorSchemaV5.WorkoutSession.self,
            AnchorSchemaV5.SetLog.self,
            AnchorSchemaV5.PeriodicTask.self,
            AnchorSchemaV5.DailyChecklistItem.self,
            AnchorSchemaV5.SkincareNightLog.self,
            AnchorSchemaV5.GymScheduleDay.self,
            AnchorSchemaV5.NotificationPreferences.self,
            AnchorSchemaV5.ChecklistCompletionEvent.self,
            AnchorSchemaV5.PeriodicTaskCompletionEvent.self,
            AnchorSchemaV5.Activity.self,
            AnchorSchemaV5.PlanTask.self,
            AnchorSchemaV5.TimeBlock.self,
            AnchorSchemaV5.ScheduleConstraint.self,
            AnchorSchemaV5.ScheduleChangeEvent.self,
            AnchorSchemaV5.DayException.self,
            AnchorSchemaV5.NotificationEvent.self,
            AnchorSchemaV5.ActionEvent.self,
            AnchorSchemaV5.RoutineStep.self,
            AnchorSchemaV5.RoutineCompletionEvent.self,
            AnchorSchemaV5.ActivityCompletionEvent.self,
            AnchorSchemaV5.RoutineSuggestionRecord.self,
            AnchorSchemaV5.SuggestionResponseEvent.self,
            AnchorSchemaV5.LearnedPreference.self,
            AnchorSchemaV5.SuggestionPreferences.self,
            AnchorSchemaV5.StatusEvent.self,
            AnchorSchemaV5.SleepSchedule.self,
            AnchorSchemaV5.Goal.self,
            AnchorSchemaV5.GoalTopic.self,
            AnchorSchemaV5.GoalMilestone.self,
        ]
    }
}

/// Version 6 (PLAN-012): adds the wake check and sleep follow-up settings to
/// `NotificationPreferences`: `wakeCheckEnabled`, `wakeCheckDelayMinutes`, `sleepQuestionEnabled` and
/// `followUpEnabled`, all defaulted. Lightweight (ADR-001 rule 5).
///
/// Frozen in PLAN-016 task 1: its model definitions are the nested copies in
/// `AnchorSchemaV6.swift`, not the live top-level types (ADR-001 rule 2).
enum AnchorSchemaV6: VersionedSchema {
    static let versionIdentifier = Schema.Version(6, 0, 0)

    static var models: [any PersistentModel.Type] {
        [
            AnchorSchemaV6.UserProfile.self,
            AnchorSchemaV6.WeightEntry.self,
            AnchorSchemaV6.Exercise.self,
            AnchorSchemaV6.WorkoutSession.self,
            AnchorSchemaV6.SetLog.self,
            AnchorSchemaV6.PeriodicTask.self,
            AnchorSchemaV6.DailyChecklistItem.self,
            AnchorSchemaV6.SkincareNightLog.self,
            AnchorSchemaV6.GymScheduleDay.self,
            AnchorSchemaV6.NotificationPreferences.self,
            AnchorSchemaV6.ChecklistCompletionEvent.self,
            AnchorSchemaV6.PeriodicTaskCompletionEvent.self,
            AnchorSchemaV6.Activity.self,
            AnchorSchemaV6.PlanTask.self,
            AnchorSchemaV6.TimeBlock.self,
            AnchorSchemaV6.ScheduleConstraint.self,
            AnchorSchemaV6.ScheduleChangeEvent.self,
            AnchorSchemaV6.DayException.self,
            AnchorSchemaV6.NotificationEvent.self,
            AnchorSchemaV6.ActionEvent.self,
            AnchorSchemaV6.RoutineStep.self,
            AnchorSchemaV6.RoutineCompletionEvent.self,
            AnchorSchemaV6.ActivityCompletionEvent.self,
            AnchorSchemaV6.RoutineSuggestionRecord.self,
            AnchorSchemaV6.SuggestionResponseEvent.self,
            AnchorSchemaV6.LearnedPreference.self,
            AnchorSchemaV6.SuggestionPreferences.self,
            AnchorSchemaV6.StatusEvent.self,
            AnchorSchemaV6.SleepSchedule.self,
            AnchorSchemaV6.Goal.self,
            AnchorSchemaV6.GoalTopic.self,
            AnchorSchemaV6.GoalMilestone.self,
        ]
    }
}

/// Version 7 (PLAN-016): adds `WalkDay`, `Exercise.placeRaw` and
/// `UserProfile.trainingPlaceRaw` (both default "gym"), and the walk settings on
/// `NotificationPreferences`, all defaulted. Lightweight (ADR-001 rule 5).
///
/// Frozen in PLAN-019 task 1: its model definitions are the nested copies in
/// `AnchorSchemaV7.swift`, not the live top-level types (ADR-001 rule 2).
enum AnchorSchemaV7: VersionedSchema {
    static let versionIdentifier = Schema.Version(7, 0, 0)

    static var models: [any PersistentModel.Type] {
        [
            AnchorSchemaV7.UserProfile.self,
            AnchorSchemaV7.WeightEntry.self,
            AnchorSchemaV7.Exercise.self,
            AnchorSchemaV7.WorkoutSession.self,
            AnchorSchemaV7.SetLog.self,
            AnchorSchemaV7.PeriodicTask.self,
            AnchorSchemaV7.DailyChecklistItem.self,
            AnchorSchemaV7.SkincareNightLog.self,
            AnchorSchemaV7.GymScheduleDay.self,
            AnchorSchemaV7.NotificationPreferences.self,
            AnchorSchemaV7.ChecklistCompletionEvent.self,
            AnchorSchemaV7.PeriodicTaskCompletionEvent.self,
            AnchorSchemaV7.Activity.self,
            AnchorSchemaV7.PlanTask.self,
            AnchorSchemaV7.TimeBlock.self,
            AnchorSchemaV7.ScheduleConstraint.self,
            AnchorSchemaV7.ScheduleChangeEvent.self,
            AnchorSchemaV7.DayException.self,
            AnchorSchemaV7.NotificationEvent.self,
            AnchorSchemaV7.ActionEvent.self,
            AnchorSchemaV7.RoutineStep.self,
            AnchorSchemaV7.RoutineCompletionEvent.self,
            AnchorSchemaV7.ActivityCompletionEvent.self,
            AnchorSchemaV7.RoutineSuggestionRecord.self,
            AnchorSchemaV7.SuggestionResponseEvent.self,
            AnchorSchemaV7.LearnedPreference.self,
            AnchorSchemaV7.SuggestionPreferences.self,
            AnchorSchemaV7.StatusEvent.self,
            AnchorSchemaV7.SleepSchedule.self,
            AnchorSchemaV7.Goal.self,
            AnchorSchemaV7.GoalTopic.self,
            AnchorSchemaV7.GoalMilestone.self,
            AnchorSchemaV7.WalkDay.self,
        ]
    }
}

/// Version 8 (PLAN-019): the live top-level models. Adds `UsualDay` and
/// `DailyChecklistItem.isActive` (default true). Lightweight (ADR-001 rule 5).
enum AnchorSchemaV8: VersionedSchema {
    static let versionIdentifier = Schema.Version(8, 0, 0)

    static var models: [any PersistentModel.Type] {
        [
            UserProfile.self,
            WeightEntry.self,
            Exercise.self,
            WorkoutSession.self,
            SetLog.self,
            PeriodicTask.self,
            DailyChecklistItem.self,
            SkincareNightLog.self,
            GymScheduleDay.self,
            NotificationPreferences.self,
            ChecklistCompletionEvent.self,
            PeriodicTaskCompletionEvent.self,
            Activity.self,
            PlanTask.self,
            TimeBlock.self,
            ScheduleConstraint.self,
            ScheduleChangeEvent.self,
            DayException.self,
            NotificationEvent.self,
            ActionEvent.self,
            RoutineStep.self,
            RoutineCompletionEvent.self,
            ActivityCompletionEvent.self,
            RoutineSuggestionRecord.self,
            SuggestionResponseEvent.self,
            LearnedPreference.self,
            SuggestionPreferences.self,
            StatusEvent.self,
            SleepSchedule.self,
            Goal.self,
            GoalTopic.self,
            GoalMilestone.self,
            WalkDay.self,
            UsualDay.self,
        ]
    }
}

/// Ordered schema history and migration stages. Stores created before versioning open as V1.
enum AnchorMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] {
        [AnchorSchemaV1.self, AnchorSchemaV2.self, AnchorSchemaV3.self, AnchorSchemaV4.self, AnchorSchemaV5.self, AnchorSchemaV6.self,
         AnchorSchemaV7.self, AnchorSchemaV8.self]
    }

    static var stages: [MigrationStage] {
        [v1ToV2, v2ToV3, v3ToV4, v4ToV5, v5ToV6, v6ToV7, v7ToV8]
    }

    /// New entities and a defaulted property only, so SwiftData can infer the mapping.
    static let v1ToV2 = MigrationStage.lightweight(fromVersion: AnchorSchemaV1.self, toVersion: AnchorSchemaV2.self)

    /// New entities and optional properties only.
    static let v2ToV3 = MigrationStage.lightweight(fromVersion: AnchorSchemaV2.self, toVersion: AnchorSchemaV3.self)

    /// Defaulted properties only.
    static let v3ToV4 = MigrationStage.lightweight(fromVersion: AnchorSchemaV3.self, toVersion: AnchorSchemaV4.self)

    /// Defaulted properties only.
    static let v4ToV5 = MigrationStage.lightweight(fromVersion: AnchorSchemaV4.self, toVersion: AnchorSchemaV5.self)

    /// Defaulted properties only.
    static let v5ToV6 = MigrationStage.lightweight(fromVersion: AnchorSchemaV5.self, toVersion: AnchorSchemaV6.self)

    /// A new entity and defaulted properties only.
    static let v6ToV7 = MigrationStage.lightweight(fromVersion: AnchorSchemaV6.self, toVersion: AnchorSchemaV7.self)

    /// A new entity and a defaulted property only.
    static let v7ToV8 = MigrationStage.lightweight(fromVersion: AnchorSchemaV7.self, toVersion: AnchorSchemaV8.self)
}

/// The plan builds up to PLAN-005 used: V1 only, no stages. With a single version SwiftData infers a
/// lightweight migration from any older store shape, which a multi-version plan won't do.
enum AnchorV1BridgePlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] {
        [AnchorSchemaV1.self]
    }

    static var stages: [MigrationStage] {
        []
    }
}

/// Opens the store through the migration plan. A store from before versioning whose shape matches
/// no known version (the first build had 20 models) can't be migrated in stages, so it is first
/// opened once through `AnchorV1BridgePlan`, exactly as earlier builds did, and then through the
/// full plan. Nothing is ever deleted or reset (ADR-001 rule 4); if both fail, the original error is thrown.
enum AnchorStoreOpener {
    static func open(configuration: (Schema) -> ModelConfiguration) throws -> ModelContainer {
        let schema = AnchorSchema.make()
        do {
            return try ModelContainer(
                for: schema,
                migrationPlan: AnchorMigrationPlan.self,
                configurations: [configuration(schema)]
            )
        } catch {
            guard mayUseV1Bridge(storeURL: configuration(schema).url) else { throw error }
            AnchorLog.persistenceFailure("open ModelContainer; retrying through the V1 bridge", error)
            let v1 = Schema(versionedSchema: AnchorSchemaV1.self)
            do {
                _ = try ModelContainer(
                    for: v1,
                    migrationPlan: AnchorV1BridgePlan.self,
                    configurations: [configuration(v1)]
                )
            } catch {
                AnchorLog.persistenceFailure("open ModelContainer through the V1 bridge", error)
            }
            return try ModelContainer(
                for: schema,
                migrationPlan: AnchorMigrationPlan.self,
                configurations: [configuration(schema)]
            )
        }
    }

    /// The bridge is only for stores from before V1's shape was fixed. It infers a lightweight
    /// migration down to V1, so a store that already has models V1 doesn't know (written by V2 or
    /// later) would lose those records. Such a store never takes the bridge (PLAN-006 step 1).
    static func mayUseV1Bridge(storeURL: URL) -> Bool {
        guard let metadata = try? NSPersistentStoreCoordinator.metadataForPersistentStore(
                type: .sqlite,
                at: storeURL
              ),
              let hashes = metadata[NSStoreModelVersionHashesKey] as? [String: Any] else { return false }
        let v1Entities = Set(Schema(versionedSchema: AnchorSchemaV1.self).entities.map(\.name))
        return Set(hashes.keys).isSubset(of: v1Entities)
    }
}
