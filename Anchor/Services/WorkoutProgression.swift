import Foundation
import SwiftData

@MainActor
enum WorkoutProgression {
    /// A day's program for where you train (PLAN-016): gym and home exercises share the table and
    /// the split, so every list filters by both.
    static func program(_ exercises: [Exercise], split: SplitDay, place: TrainingPlace) -> [Exercise] {
        exercises
            .filter { !$0.isDeleted && $0.splitDay == split && $0.place == place }
            .sorted { $0.orderIndex < $1.orderIndex }
    }

    /// The weight a set is prefilled or saved with: always 0 at home, never carried from gym sets.
    static func weight(_ weight: Double, for exercise: Exercise) -> Double {
        exercise.place == .home ? 0 : weight
    }

    /// Home sets have no weight: "15, 15, 15" or "45 s, 40 s".
    static func formattedHomeSets(_ sets: [SetLog], isTimed: Bool) -> String {
        sets.map { isTimed ? "\($0.reps) s" : "\($0.reps)" }.joined(separator: ", ")
    }

    /// One logged set in history: "60 kg × 8", or without weight "15 reps" / "45 s" (home holds).
    static func formattedHistorySet(_ set: SetLog, split: SplitDay) -> String {
        guard set.weightKg == 0 else { return "\(Int(set.weightKg)) kg × \(set.reps)" }
        return HomeProgram.entry(named: set.exerciseName, on: split)?.isTimed == true ? "\(set.reps) s" : "\(set.reps) reps"
    }

    static func lastSets(
        for exerciseName: String,
        in sessions: [WorkoutSession],
        excludingToday: Bool = true,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> [SetLog] {
        let matching = sessions
            .filter { session in
                if session.isDeleted { return false }
                if excludingToday, calendar.isDate(session.date, inSameDayAs: now) { return false }
                return session.setLogs.contains { !$0.isDeleted && $0.exerciseName == exerciseName }
            }
            .sorted { $0.date > $1.date }

        guard let last = matching.first else { return [] }
        return last.setLogs
            .filter { !$0.isDeleted && $0.exerciseName == exerciseName }
            .sorted { $0.setNumber < $1.setNumber }
    }

    static func todaySets(
        for exerciseName: String,
        in session: WorkoutSession?
    ) -> [SetLog] {
        guard let session else { return [] }
        return session.setLogs
            .filter { !$0.isDeleted && $0.exerciseName == exerciseName }
            .sorted { $0.setNumber < $1.setNumber }
    }

    /// Double progression: last session hit the top of the rep range on every logged set.
    static func isReadyToIncreaseWeight(exercise: Exercise, lastSets: [SetLog]) -> Bool {
        guard exercise.isRepBased, lastSets.count >= exercise.targetSetCount else { return false }
        return lastSets.allSatisfy { $0.reps >= exercise.repRangeHigh }
    }

    static func formattedSets(_ sets: [SetLog], isRepBased: Bool) -> String {
        guard !sets.isEmpty else { return "No previous log" }
        return sets.map { set in
            if isRepBased {
                let weight = set.weightKg == floor(set.weightKg)
                    ? String(format: "%.0f", set.weightKg)
                    : String(format: "%.1f", set.weightKg)
                return "\(weight) kg × \(set.reps)"
            }
            return set.reps > 0 ? "\(set.reps)s" : "Set \(set.setNumber)"
        }
        .joined(separator: "  ·  ")
    }

    static func lastDeloadDate(in sessions: [WorkoutSession]) -> Date? {
        sessions
            .filter { !$0.isDeleted }
            .filter { session in
                session.isDeload || (session.notes?.localizedCaseInsensitiveContains("deload") ?? false)
            }
            .map(\.date)
            .max()
    }

    static func shouldNudgeDeload(sessions: [WorkoutSession], now: Date = Date()) -> Bool {
        let sixWeeks: TimeInterval = 42 * 24 * 60 * 60
        if let lastDeload = lastDeloadDate(in: sessions) {
            return now.timeIntervalSince(lastDeload) >= sixWeeks
        }
        guard let oldest = sessions.map(\.date).min() else { return false }
        return now.timeIntervalSince(oldest) >= sixWeeks
    }

    static func todaySession(
        splitDay: SplitDay,
        sessions: [WorkoutSession],
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> WorkoutSession? {
        sessions.first { !$0.isDeleted && calendar.isDate($0.date, inSameDayAs: now) && $0.splitDay == splitDay }
    }
}
