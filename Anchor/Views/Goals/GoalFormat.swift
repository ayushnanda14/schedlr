import Foundation

/// Text for goal screens (PLAN-006). No "missed" wording anywhere (P4-D).
enum GoalFormat {
    static func systemImage(_ kind: GoalKind) -> String {
        switch kind {
        case .interviewPrep: return "brain.head.profile"
        case .fitness: return "dumbbell"
        case .learning: return "book"
        case .other: return "target"
        }
    }

    /// "4 × 60 min a week · Mornings · Mon, Wed".
    static func target(_ goal: Goal, calendar: Calendar) -> String {
        var parts = ["\(goal.weeklySessions) × \(TodayFormat.duration(minutes: goal.sessionMinutes)) a week"]
        if let minute = goal.preferredStartMinute {
            parts.append("at " + clock(minute))
        } else if goal.preferredTime != .any {
            parts.append(goal.preferredTime.displayName)
        }
        if !goal.fixedWeekdays.isEmpty {
            parts.append(weekdays(goal.fixedWeekdays, calendar: calendar))
        }
        return parts.joined(separator: " · ")
    }

    /// "2 of 4 this week".
    static func week(_ progress: GoalWeekProgress) -> String {
        "\(progress.completedSessions) of \(progress.target.sessions) this week"
    }

    static func weekdays(_ days: [Int], calendar: Calendar) -> String {
        let symbols = calendar.shortWeekdaySymbols
        let order = (0..<7).map { (calendar.firstWeekday - 1 + $0) % 7 + 1 }
        return order.filter { days.contains($0) }.map { symbols[$0 - 1] }.joined(separator: ", ")
    }

    static func clock(_ minuteOfDay: Int) -> String {
        var components = DateComponents()
        components.hour = minuteOfDay / 60
        components.minute = minuteOfDay % 60
        let date = Calendar.current.date(from: components) ?? Date()
        return date.formatted(date: .omitted, time: .shortened)
    }

    /// "Tue 8 Sep, 07:00".
    static func session(_ start: Date) -> String {
        start.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).hour().minute())
    }
}
