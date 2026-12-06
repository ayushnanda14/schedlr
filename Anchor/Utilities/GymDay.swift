import Foundation

enum GymDay {
    static func split(for date: Date = Date(), schedule: [GymScheduleDay], calendar: Calendar = .current) -> SplitDay {
        let weekday = calendar.component(.weekday, from: date)
        return schedule.first(where: { $0.weekday == weekday })?.splitDay ?? .rest
    }
}
