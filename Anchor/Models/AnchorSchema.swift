import SwiftData

/// Single entry point for the persisted schema. See ADR-001.
enum AnchorSchema {
    /// The schema version the app currently reads and writes.
    typealias Current = AnchorSchemaV2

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

/// Version 2 (PLAN-005): the live top-level models. Adds `StatusEvent` and `SleepSchedule`, and
/// `NotificationPreferences.blockRemindersEnabled` (default true). All lightweight (ADR-001 rule 5).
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

/// Ordered schema history and migration stages. Stores created before versioning open as V1.
enum AnchorMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] {
        [AnchorSchemaV1.self, AnchorSchemaV2.self]
    }

    static var stages: [MigrationStage] {
        [v1ToV2]
    }

    /// New entities and a defaulted property only, so SwiftData can infer the mapping.
    static let v1ToV2 = MigrationStage.lightweight(fromVersion: AnchorSchemaV1.self, toVersion: AnchorSchemaV2.self)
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
}
