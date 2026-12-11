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
        ]
        for (text, expected) in table {
            XCTAssertEqual(WorkoutTextParser.parseEntry(text), expected, text)
        }
    }

    func testNeverGuesses() {
        for text in ["some cardio", "3 sets", "squats x", "", "   ", "3 sets of squats", "12 reps", "20 min", "3x12", "squats 0x12", "0 squats"] {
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
