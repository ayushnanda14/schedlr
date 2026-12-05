import SwiftData

/// Single entry point for the persisted schema. See ADR-001.
enum AnchorSchema {
    /// The schema version the app currently reads and writes.
    typealias Current = AnchorSchemaV1

    static func make() -> Schema {
        Schema(versionedSchema: Current.self)
    }
}

/// Version 1: the 27 models as they existed at commit 8da4ee3, before versioning was introduced.
///
/// These are the live top-level model types. Per ADR-001, before adding V2 this version must be
/// frozen by copying the V1 model definitions into this namespace unchanged.
enum AnchorSchemaV1: VersionedSchema {
    static let versionIdentifier = Schema.Version(1, 0, 0)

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
        ]
    }
}

/// Ordered schema history and migration stages. Stores created before versioning open as V1.
enum AnchorMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] {
        [AnchorSchemaV1.self]
    }

    static var stages: [MigrationStage] {
        []
    }
}
