import Foundation

/// The morning briefing settings as plain values (PLAN-007; stored in `NotificationPreferences`, V4).
struct BriefingSettings: Equatable, Sendable {
    static let maxOffsetMinutes = 60

    var enabled: Bool = true
    /// Minutes after wake, clamped to 0…60 (P5-C).
    var offsetMinutes: Int = 0
    var alarmEnabled: Bool = true
    var alarmCardAnswered: Bool = false

    static let `default` = BriefingSettings()

    var clampedOffset: Int { min(max(offsetMinutes, 0), Self.maxOffsetMinutes) }
}

/// One morning's briefing time.
struct BriefingSlot: Equatable, Sendable {
    /// Start of the morning's day.
    var day: Date
    var fireAt: Date
    /// Late work the night before moved the wake time.
    var wakeMoved: Bool
}

/// Decides when each morning's briefing comes and which alarms should exist (PLAN-007 P5-B,
/// P5-C, P5-F). Pure: the caller supplies the nights, the mode and the alarm permission.
struct BriefingAlarmPlanner {
    /// Mornings ahead that get a briefing notification and an alarm, as for other reminders.
    static let horizonDays = NotificationPlanner.horizonDays

    let calendar: Calendar

    init(calendar: Calendar = .current) {
        self.calendar = calendar
    }

    /// The mornings to plan: today and the next days, each with the evening before it. The caller
    /// turns each evening into that night's sleep window (late work included).
    func mornings(from now: Date) -> [(morning: Date, evening: Date)] {
        let today = calendar.startOfDay(for: now)
        return (0..<Self.horizonDays).compactMap { offset in
            guard let morning = calendar.date(byAdding: .day, value: offset, to: today),
                  let evening = calendar.date(byAdding: .day, value: -1, to: morning) else { return nil }
            return (morning, evening)
        }
    }

    /// The briefing follows wake, which late work moves later and never earlier, plus the offset.
    /// Only future times count.
    func slots(now: Date, nights: [(morning: Date, night: SleepWindow)], settings: BriefingSettings) -> [BriefingSlot] {
        guard settings.enabled else { return [] }
        let offset = TimeInterval(settings.clampedOffset * 60)
        return nights
            .map { BriefingSlot(day: calendar.startOfDay(for: $0.morning), fireAt: $0.night.wake.addingTimeInterval(offset), wakeMoved: $0.night.wakeMoved) }
            .filter { $0.fireAt > now }
            .sorted { $0.fireAt < $1.fireAt }
    }

    /// Alarm times: one per briefing, only with the alarm on, permission given, and not in Away
    /// mode (P5-F: the notification still comes, the alarm doesn't).
    func alarmTimes(slots: [BriefingSlot], settings: BriefingSettings, mode: AppMode, authorization: AlarmAuthorization) -> [Date] {
        guard settings.enabled, settings.alarmEnabled, mode != .away, authorization == .authorized else { return [] }
        return slots.map(\.fireAt)
    }

    /// What to change so the scheduled alarms match `planned`: alarms at a planned minute are
    /// kept, the rest are cancelled, and missing times are added.
    func reconcile(scheduled: [UUID: Date], planned: [Date]) -> (cancel: [UUID], add: [Date]) {
        var unmatched = planned.map(minute)
        var cancel: [UUID] = []
        for (id, date) in scheduled.sorted(by: { $0.value < $1.value }) {
            if let index = unmatched.firstIndex(of: minute(date)) {
                unmatched.remove(at: index)
            } else {
                cancel.append(id)
            }
        }
        let add = planned.filter { date in unmatched.contains(minute(date)) }
        return (cancel, add)
    }

    private func minute(_ date: Date) -> Date {
        Date(timeIntervalSinceReferenceDate: (date.timeIntervalSinceReferenceDate / 60).rounded(.down) * 60)
    }
}
