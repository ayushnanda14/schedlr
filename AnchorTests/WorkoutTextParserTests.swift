import XCTest
@testable import Anchor

/// PLAN-019 task 6: typed home workouts. Every accepted format, and what is never guessed.
final class WorkoutTextParserTests: XCTestCase {
    private func entry(_ name: String, _ sets: Int, _ reps: Int, timed: Bool = false) -> ParsedEntry {
        ParsedEntry(name: name, sets: sets, reps: reps, isTimed: timed)
    }

    func testEveryAcceptedFormat() {
        let table: [(String, ParsedEntry)] = [
            ("3 sets of 12 squats", entry("Squats", 3, 12)),
            ("3 sets of squats of 12 reps", entry("Squats", 3, 12)),
            ("squats 3x12", entry("Squats", 3, 12)),
            ("squats 3 x 12", entry("Squats", 3, 12)),
            ("12 squats", entry("Squats", 1, 12)),
            ("plank 3x45s", entry("Plank", 3, 45, timed: true)),
            ("plank 3 x 45 sec", entry("Plank", 3, 45, timed: true)),
            ("3 sets of 45 s plank", entry("Plank", 3, 45, timed: true)),
            ("20 min cardio", entry("Cardio", 1, 1200, timed: true)),
            ("cardio 20 minutes", entry("Cardio", 1, 1200, timed: true)),
            // Case, singular/plural and extra spaces.
            ("  1 SET OF 1 REP   Pull-up ", entry("Pull-up", 1, 1)),
            ("3  Sets  of  10  push-ups", entry("Push-ups", 3, 10)),
            ("Wall sit 2 X 1 minute", entry("Wall sit", 2, 60, timed: true)),
            ("squat 3x12 reps", entry("Squat", 3, 12)),
            ("pull-ups 12 reps", entry("Pull-ups", 1, 12)),
            ("50 sets of 1000 squats", entry("Squats", 50, 1000)),
            ("1440 min cardio", entry("Cardio", 1, 86400, timed: true)),
        ]
        for (text, expected) in table {
            XCTAssertEqual(WorkoutTextParser.parseEntry(text), expected, text)
        }
    }

    func testNeverGuesses() {
        for text in ["some cardio", "3 sets", "squats x", "", "   ", "3 sets of squats", "12 reps", "20 min", "3x12", "squats 0x12", "0 squats",
                     // A bare number after a name could be reps or seconds (fix 1).
                     "plank 45",
                     // Out of bounds: over 50 sets, 1000 reps or a day of seconds, or past Int (fix 1).
                     "51 sets of 12 squats", "3 sets of 1001 squats", "1441 min cardio", "86401 s plank",
                     "999999999999999999 min cardio", "1000000000 sets of 12 squats", "99999999999999999999999 squats"] {
            XCTAssertNil(WorkoutTextParser.parseEntry(text), "“\(text)” should be unreadable")
        }
    }

    func testLinesAndCommasAreSeparateEntriesAndUnreadableOnesComeBackVerbatim() {
        let lines = WorkoutTextParser.parse("3 sets of 12 squats, some cardio\n\nplank 3x45s ,")
        XCTAssertEqual(lines, [
            .entry(entry("Squats", 3, 12)),
            .unreadable("some cardio"),
            .entry(entry("Plank", 3, 45, timed: true)),
        ])
        XCTAssertEqual(WorkoutTextParser.parse("  \n , "), [])
    }

    /// Fix 1: one name is logged in reps or in seconds, never both; the other is shown back.
    func testAnExistingNameKeepsItsUnit() {
        var known = HomeExerciseNames()
        known.home = ["squats": .init(name: "Squats", isTimed: false), "plank": .init(name: "Plank", isTimed: true)]
        XCTAssertEqual(WorkoutTextParser.parse("squats 20 min, plank 3x12, plank 3x45s, squats 3x12", known: known), [
            .wrongUnit("squats 20 min", name: "Squats", inSeconds: false),
            .wrongUnit("plank 3x12", name: "Plank", inSeconds: true),
            .entry(entry("Plank", 3, 45, timed: true)),
            .entry(entry("Squats", 3, 12)),
        ])
        XCTAssertEqual(
            WorkoutTextParser.wrongUnitMessage("squats 20 min", name: "Squats", inSeconds: false),
            "Couldn't read “squats 20 min” — “Squats” is logged in reps."
        )
        XCTAssertEqual(
            WorkoutTextParser.wrongUnitMessage("plank 3x12", name: "Plank", inSeconds: true),
            "Couldn't read “plank 3x12” — “Plank” is logged in seconds."
        )
    }

    /// Fix 1: a gym exercise's name is saved as "<name> at home", so the histories stay apart.
    func testAGymNameIsSavedAtHome() {
        var known = HomeExerciseNames()
        known.gymNames = ["squat", "plank"]
        XCTAssertEqual(known.savedName(for: "Squat"), "Squat at home")
        XCTAssertEqual(known.savedName(for: "Squats"), "Squats")
        known.home = ["squat at home": .init(name: "Squat at home", isTimed: false)]
        XCTAssertEqual(known.savedName(for: "SQUAT"), "Squat at home", "Repeats reuse that row")
        XCTAssertEqual(known.known("squat")?.isTimed, false)
    }

    func testPreviewCopy() {
        XCTAssertEqual(entry("Squats", 3, 12).summary, "Squats · 3 sets × 12 reps")
        XCTAssertEqual(entry("Plank", 3, 45, timed: true).summary, "Plank · 3 sets × 45 s")
        XCTAssertEqual(entry("Cardio", 1, 1200, timed: true).summary, "Cardio · 1 set × 20 min")
        XCTAssertEqual(entry("Pull-up", 1, 1).summary, "Pull-up · 1 set × 1 rep")
        XCTAssertEqual(
            WorkoutTextParser.unreadableMessage("some cardio"),
            "Couldn't read “some cardio” — try “20 min cardio” or “3 sets of 12 squats”"
        )
    }
}
