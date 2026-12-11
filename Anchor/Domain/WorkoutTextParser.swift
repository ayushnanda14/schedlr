import Foundation

/// One typed exercise (PLAN-019 P19-D): `reps` holds seconds when `isTimed`, as `SetLog.reps` does.
struct ParsedEntry: Equatable {
    var name: String
    var sets: Int
    var reps: Int
    var isTimed: Bool

    /// "Squats · 3 sets × 12 reps", "Cardio · 1 set × 20 min".
    var summary: String {
        "\(name) · \(sets) \(sets == 1 ? "set" : "sets") × \(Self.amount(reps, isTimed: isTimed))"
    }

    /// "12 reps", "1 rep", "45 s", "20 min".
    static func amount(_ value: Int, isTimed: Bool) -> String {
        guard isTimed else { return value == 1 ? "1 rep" : "\(value) reps" }
        return value >= 60 && value % 60 == 0 ? "\(value / 60) min" : "\(value) s"
    }

    var logged: LoggedExercise {
        LoggedExercise(name: name, reps: Array(repeating: reps, count: sets), isTimed: isTimed)
    }
}

/// What one home workout save wrote, for its Undo.
struct HomeWorkoutSave: Equatable {
    var setIDs: [UUID]
    /// The session the save started; nil when today's already existed.
    var createdSessionID: UUID?
    /// The Workout checklist item the save ticked, if it did.
    var tickedItemID: UUID?
}

/// One exercise's sets as saved, or as last saved ("Same as last time"): reps per set, in order.
struct LoggedExercise: Equatable, Identifiable {
    var name: String
    var reps: [Int]
    var isTimed: Bool
    var id: String { name }

    private var isUniform: Bool { Set(reps).count == 1 }
    private func unit(_ value: Int) -> String { isTimed ? "\(value) s" : "\(value)" }

    /// "Squats · 3 × 12", "Plank · 3 × 45 s", or each set: "Squats · 12, 10, 8".
    var label: String {
        guard isUniform, let first = reps.first else { return "\(name) · \(reps.map(unit).joined(separator: ", "))" }
        return "\(name) · \(reps.count) × \(unit(first))"
    }

    /// "Squats, 3 sets of 12, same as last time".
    var spokenLabel: String {
        let sets = reps.count == 1 ? "1 set" : "\(reps.count) sets"
        let amounts = reps.map { isTimed ? "\($0) seconds" : "\($0)" }
        let detail = isUniform ? "\(sets) of \(amounts[0])" : "\(sets): \(amounts.joined(separator: ", "))"
        return "\(name), \(detail), same as last time"
    }
}

enum ParsedLine: Equatable {
    case entry(ParsedEntry)
    /// Shown back as typed; never guessed at.
    case unreadable(String)
}

/// Reads a home workout typed in free text: one entry per line or comma. Pure.
enum WorkoutTextParser {
    static func parse(_ text: String) -> [ParsedLine] {
        text.split(whereSeparator: { $0 == "\n" || $0 == "," })
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .map { piece in parseEntry(piece).map(ParsedLine.entry) ?? .unreadable(piece) }
    }

    static func unreadableMessage(_ text: String) -> String {
        "Couldn't read “\(text)” — try “20 min cardio” or “3 sets of 12 squats”"
    }

    /// One entry, or nil when it isn't one of the formats below.
    static func parseEntry(_ text: String) -> ParsedEntry? {
        let line = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        for (pattern, groups) in patterns {
            guard let match = pattern.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)) else { continue }
            func group(_ index: Int?) -> String? {
                guard let index, let range = Range(match.range(at: index), in: line) else { return nil }
                return String(line[range])
            }
            let sets: Int? = groups.sets == nil ? 1 : group(groups.sets).flatMap { Int($0) }
            guard let name = displayName(group(groups.name)),
                  let amount = group(groups.amount).flatMap({ Int($0) }), amount > 0,
                  let sets, sets > 0
            else { return nil }
            let unit = group(groups.unit)?.lowercased() ?? ""
            if unit.hasPrefix("m") { return ParsedEntry(name: name, sets: sets, reps: amount * 60, isTimed: true) }
            return ParsedEntry(name: name, sets: sets, reps: amount, isTimed: unit.hasPrefix("s"))
        }
        return nil
    }

    private struct Groups { var sets: Int?; var amount: Int; var unit: Int; var name: Int }

    private static let name = #"(\p{L}[\p{L}'’ \-]*?)"#
    private static let quantity = #"(\d+) ?(s|secs?|seconds?|mins?|minutes?|reps?)?\b"#

    private static let patterns: [(NSRegularExpression, Groups)] = [
        // 3 sets of 12 squats · 3 sets of 45 s plank
        (#"^(\d+) sets? of \#(quantity) \#(name)$"#, Groups(sets: 1, amount: 2, unit: 3, name: 4)),
        // 3 sets of squats of 12 reps
        (#"^(\d+) sets? of \#(name) of \#(quantity)$"#, Groups(sets: 1, amount: 3, unit: 4, name: 2)),
        // squats 3x12 · plank 3 x 45 sec
        (#"^\#(name) (\d+) ?x ?\#(quantity)$"#, Groups(sets: 2, amount: 3, unit: 4, name: 1)),
        // 12 squats · 20 min cardio
        (#"^\#(quantity) \#(name)$"#, Groups(sets: nil, amount: 1, unit: 2, name: 3)),
        // cardio 20 minutes
        (#"^\#(name) \#(quantity)$"#, Groups(sets: nil, amount: 2, unit: 3, name: 1)),
    ].map { pattern, groups in
        // The patterns are constants; a typo fails every parser test.
        (try! NSRegularExpression(pattern: pattern, options: [.caseInsensitive]), groups)
    }

    private static let unitWords: Set<String> = ["s", "sec", "secs", "second", "seconds", "min", "mins", "minute", "minutes", "rep", "reps"]

    /// Trimmed, first letter capitalised, otherwise as typed. Nil for a name that is really a
    /// leftover of the format ("sets of squats", "reps").
    private static func displayName(_ raw: String?) -> String? {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespaces), !trimmed.isEmpty else { return nil }
        let words = trimmed.lowercased().split(separator: " ").map(String.init)
        guard !words.contains(where: { ["set", "sets", "of", "x"].contains($0) }),
              !(words.count == 1 && unitWords.contains(words[0]))
        else { return nil }
        return trimmed.prefix(1).uppercased() + trimmed.dropFirst()
    }
}
