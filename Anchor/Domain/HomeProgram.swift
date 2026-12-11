import Foundation

/// The no-equipment home program (PLAN-016): exercises per split day, sets × rep range (seconds for
/// timed holds), and each exercise's variations from easier to harder. Pure data; the seed copies
/// it into `Exercise` rows with `place = .home`. Sets link to exercises by name, so no home name
/// (exercise or variation) may equal a gym exercise's; `HomeProgramTests` checks it.
enum HomeProgram {
    struct Exercise: Identifiable, Equatable {
        let name: String
        let sets: Int
        let low: Int
        let high: Int
        var isTimed = false
        var perSide: String? = nil
        /// Easier → harder, including `name`. Empty when the exercise has no variations.
        var variations: [String] = []
        var id: String { name }

        var target: String { HomeProgram.target(sets: sets, low: low, high: high, isTimed: isTimed, perSide: perSide) }
        var ladder: String? { variations.isEmpty ? nil : variations.map { $0.lowercased() }.joined(separator: " → ") }
    }

    struct Day: Identifiable {
        let split: SplitDay
        let exercises: [Exercise]
        var name: String { split.displayName }
        var id: String { split.rawValue }
    }

    static let days: [Day] = [
        Day(split: .upperA, exercises: [
            Exercise(name: "Push-up", sets: 3, low: 8, high: 15,
                     variations: ["Incline push-up", "Push-up", "Decline push-up", "Archer push-up"]),
            Exercise(name: "Pike push-up", sets: 3, low: 6, high: 12,
                     variations: ["Pike push-up", "Elevated pike push-up"]),
            Exercise(name: "Chair dip", sets: 3, low: 8, high: 15,
                     variations: ["Chair dip", "Straight-leg chair dip"]),
            Exercise(name: "Doorway towel row", sets: 3, low: 8, high: 12,
                     variations: ["Doorway towel row", "Leaning doorway towel row"]),
            Exercise(name: "Plank hold", sets: 3, low: 30, high: 60, isTimed: true),
        ]),
        Day(split: .lowerA, exercises: [
            Exercise(name: "Bodyweight squat", sets: 3, low: 12, high: 20,
                     variations: ["Bodyweight squat", "Pause squat", "Jump squat"]),
            Exercise(name: "Reverse lunge", sets: 3, low: 8, high: 12, perSide: "each leg"),
            Exercise(name: "Glute bridge", sets: 3, low: 12, high: 20,
                     variations: ["Glute bridge", "Glute bridge, one leg"]),
            Exercise(name: "Calf raise", sets: 3, low: 15, high: 25,
                     variations: ["Calf raise", "Single-leg calf raise"]),
            Exercise(name: "Bodyweight dead bug", sets: 3, low: 8, high: 12, perSide: "each side"),
        ]),
        Day(split: .upperB, exercises: [
            Exercise(name: "Incline diamond push-up", sets: 3, low: 6, high: 12,
                     variations: ["Incline diamond push-up", "Diamond push-up"]),
            // The same movements as Upper A, so one name, one history and one ladder.
            Exercise(name: "Doorway towel row", sets: 3, low: 8, high: 12,
                     variations: ["Doorway towel row", "Leaning doorway towel row"]),
            Exercise(name: "Pike push-up", sets: 3, low: 6, high: 12,
                     variations: ["Pike push-up", "Elevated pike push-up"]),
            Exercise(name: "Superman", sets: 3, low: 10, high: 15),
            Exercise(name: "Side plank", sets: 2, low: 20, high: 40, isTimed: true, perSide: "each side"),
        ]),
        Day(split: .lowerB, exercises: [
            Exercise(name: "Split squat, back foot on a chair", sets: 3, low: 8, high: 12, perSide: "each leg"),
            Exercise(name: "Single-leg Romanian deadlift", sets: 3, low: 8, high: 12, perSide: "each leg"),
            Exercise(name: "Wall sit", sets: 3, low: 30, high: 60, isTimed: true),
            Exercise(name: "Single-leg glute bridge", sets: 3, low: 8, high: 12, perSide: "each leg"),
            Exercise(name: "Hollow hold", sets: 3, low: 20, high: 40, isTimed: true),
        ]),
    ]

    /// The program entry an exercise on `split` came from, found by its name or any of its variations
    /// (a switched exercise carries the variation's name).
    static func entry(named name: String, on split: SplitDay) -> Exercise? {
        days.first { $0.split == split }?.exercises.first { $0.name == name || $0.variations.contains(name) }
    }

    /// The next harder variation, or nil on the last rung or for an exercise without variations.
    static func nextVariation(after name: String, on split: SplitDay) -> String? {
        guard let ladder = entry(named: name, on: split)?.variations,
              let index = ladder.firstIndex(of: name), ladder.indices.contains(index + 1) else { return nil }
        return ladder[index + 1]
    }

    /// "All sets at 15 — try decline push-ups next time." when every set of the last session reached
    /// the top of the range and a harder variation exists.
    static func variationHint(name: String, on split: SplitDay, targetSets: Int, top: Int, lastReps: [Int]) -> String? {
        guard let next = nextVariation(after: name, on: split),
              lastReps.count >= targetSets, lastReps.allSatisfy({ $0 >= top }) else { return nil }
        return "All sets at \(top) — try \(next.lowercased())s next time."
    }

    /// "3 × 8–15", "3 × 30–60 s", "3 × 8–12 each leg".
    static func target(sets: Int, low: Int, high: Int, isTimed: Bool, perSide: String?) -> String {
        let range = low == high ? "\(low)" : "\(low)–\(high)"
        return ["\(sets) × \(range)\(isTimed ? " s" : "")", perSide].compactMap { $0 }.joined(separator: " ")
    }
}

extension Exercise {
    private var homeEntry: HomeProgram.Exercise? {
        place == .home ? HomeProgram.entry(named: name, on: splitDay) : nil
    }

    /// A home timed hold: `reps` holds seconds.
    var isTimedHold: Bool { homeEntry?.isTimed == true }

    /// Sets are logged in seconds: home timed holds and the gym's rep-less exercises.
    var logsSeconds: Bool { place == .home ? isTimedHold : !isRepBased }

    /// The home target line, e.g. "3 × 30–60 s" or "3 × 8–12 each leg".
    var homeTargetLabel: String {
        HomeProgram.target(sets: targetSetCount, low: repRangeLow, high: repRangeHigh, isTimed: isTimedHold, perSide: homeEntry?.perSide)
    }
}
