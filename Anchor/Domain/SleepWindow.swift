import Foundation

/// The user's sleep settings as plain values (PLAN-005 step 2). Pure, so the planner and the
/// notification planner can use it with an injected calendar and be tested.
struct SleepPlan: Equatable, Sendable {
    var bedtimeHour: Int
    var bedtimeMinute: Int
    var wakeHour: Int
    var wakeMinute: Int
    var minimumSleepMinutes: Int
    var windDownMinutes: Int
    var maxLateShiftMinutes: Int

    /// P3-D defaults: bedtime 22:30, wake 07:00, 7 h minimum, 45 min wind-down, up to 90 min later after late work.
    static let `default` = SleepPlan(
        bedtimeHour: 22,
        bedtimeMinute: 30,
        wakeHour: 7,
        wakeMinute: 0,
        minimumSleepMinutes: 420,
        windDownMinutes: 45,
        maxLateShiftMinutes: 90
    )

    /// Clock time the wind-down starts on a normal night: bedtime minus wind-down. The bedtime
    /// reminder fires here.
    var windDownStart: (hour: Int, minute: Int) {
        let minutes = ((bedtimeHour * 60 + bedtimeMinute - windDownMinutes) % 1440 + 1440) % 1440
        return (minutes / 60, minutes % 60)
    }

    /// The night that follows the evening of `day`.
    ///
    /// Late work (`workEndsAt` later than the wind-down start) moves bedtime to the end of work
    /// plus the wind-down, by at most `maxLateShiftMinutes`; past that cap the wind-down is shortened
    /// instead (bedtime never comes before work ends). The wake time only moves if the minimum sleep
    /// would otherwise be lost. Durations are real time, so DST nights are handled.
    func night(of day: Date, workEndsAt: Date? = nil, calendar: Calendar) -> SleepWindow {
        let evening = calendar.startOfDay(for: day)
        // A bedtime before noon (e.g. 00:30) belongs to the early hours after this evening.
        let bedtimeDay = bedtimeHour < 12 ? (calendar.date(byAdding: .day, value: 1, to: evening) ?? evening) : evening
        let nominalBedtime = calendar.date(bySettingHour: bedtimeHour, minute: bedtimeMinute, second: 0, of: bedtimeDay) ?? bedtimeDay
        var nominalWake = calendar.date(bySettingHour: wakeHour, minute: wakeMinute, second: 0, of: bedtimeDay) ?? bedtimeDay
        if nominalWake <= nominalBedtime {
            nominalWake = calendar.date(byAdding: .day, value: 1, to: nominalWake) ?? nominalWake
        }

        let windDown = TimeInterval(windDownMinutes * 60)
        var bedtime = nominalBedtime
        var lateEnd: Date?
        if let workEndsAt, workEndsAt.addingTimeInterval(windDown) > nominalBedtime {
            let cap = nominalBedtime.addingTimeInterval(TimeInterval(maxLateShiftMinutes * 60))
            bedtime = max(min(workEndsAt.addingTimeInterval(windDown), cap), workEndsAt)
            lateEnd = workEndsAt
        }
        let wake = max(nominalWake, bedtime.addingTimeInterval(TimeInterval(minimumSleepMinutes * 60)))
        var windDownStart = bedtime.addingTimeInterval(-windDown)
        if let lateEnd { windDownStart = min(max(windDownStart, lateEnd), bedtime) }

        return SleepWindow(
            windDownStart: windDownStart,
            bedtime: bedtime,
            wake: wake,
            bedtimeMoved: bedtime != nominalBedtime,
            wakeMoved: wake != nominalWake
        )
    }

    /// The time that can be planned on `day`: from this morning's wake (after last night, which
    /// late work may have moved) to tonight's wind-down.
    func plannableDay(
        on day: Date,
        lastNightWorkEndedAt: Date? = nil,
        tonightWorkEndsAt: Date? = nil,
        calendar: Calendar
    ) -> DateInterval {
        let today = calendar.startOfDay(for: day)
        let yesterday = calendar.date(byAdding: .day, value: -1, to: today) ?? today
        let morning = night(of: yesterday, workEndsAt: lastNightWorkEndedAt, calendar: calendar).wake
        let evening = night(of: today, workEndsAt: tonightWorkEndsAt, calendar: calendar).windDownStart
        return DateInterval(start: morning, end: max(morning, evening))
    }
}

/// One night's protected sleep: nothing is planned between `windDownStart` and `wake`.
struct SleepWindow: Equatable, Sendable {
    var windDownStart: Date
    var bedtime: Date
    var wake: Date
    var bedtimeMoved: Bool
    var wakeMoved: Bool

    var protected: DateInterval { DateInterval(start: windDownStart, end: max(windDownStart, wake)) }
}
