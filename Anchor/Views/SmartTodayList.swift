import SwiftUI

/// Today's checklist and due house tasks, under "Also today". The current time-of-day window
/// is open; earlier completions and later windows fold away.
struct SmartTodayList: View {
    let profile: UserProfile
    let items: [DailyChecklistItem]
    let dueTasks: [PeriodicTask]
    let now: Date
    let onToggleItem: (DailyChecklistItem) -> Void
    let onMarkTask: (PeriodicTask) -> Void
    /// Today's walk (PLAN-016), last in the open "Also today" section. Nil when walks are off.
    var walk: WalkTodayRow?

    private var period: DayPeriod { DayPeriod.current(at: now) }
    private var groups: (morning: [DailyChecklistItem], day: [DailyChecklistItem], evening: [DailyChecklistItem]) {
        TodayGrouping.grouped(items, lateNight: profile.lateNightModeActiveToday)
    }

    private var windowItems: [DailyChecklistItem] {
        switch period {
        case .morning: return groups.morning
        case .day: return groups.day
        case .evening: return groups.evening
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AnchorSpacing.xl) {
            if profile.currentMode == .away {
                section(title: "Also today", items: items)
            } else {
                section(title: "Also today · \(TodayGrouping.inWindow(period).rawValue)", items: windowItems)
                if !dueTasks.isEmpty {
                    houseSection
                }
                folded(title: "Done earlier", items: earlierBuckets)
                folded(title: "Later today", items: laterBuckets)
            }
        }
    }

    @ViewBuilder
    private func section(title: String, items: [DailyChecklistItem]) -> some View {
        if !items.isEmpty || walk != nil {
            VStack(alignment: .leading, spacing: 0) {
                AnchorSectionHeader(title: title)
                rows(items)
                if let walk {
                    if !items.isEmpty { AnchorHairline() }
                    walk
                }
            }
        }
    }

    private func rows(_ items: [DailyChecklistItem]) -> some View {
        ForEach(items, id: \.persistentModelID) { item in
            let workoutAtHome = item.isSeededWorkout && profile.trainingPlace == .home
            AnchorCheckRow(
                title: item.displayTitle(trainingPlace: profile.trainingPlace),
                detail: workoutAtHome ? "Ticked when you log a workout" : nil,
                trailing: item.streakCount > 0 ? (item.streakCount == 1 ? "1 day" : "\(item.streakCount) days") : nil,
                isDone: item.isCompletedToday(),
                detailIsAttention: false
            ) {
                onToggleItem(item)
            }
        }
    }

    private var houseSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            AnchorSectionHeader(title: "House")
            ForEach(dueTasks, id: \.persistentModelID) { task in
                AnchorCheckRow(title: task.title, detail: taskSubtitle(task), isDone: false) {
                    onMarkTask(task)
                }
            }
        }
    }

    @ViewBuilder
    private func folded(title: String, items: [DailyChecklistItem]) -> some View {
        if !items.isEmpty {
            DisclosureGroup {
                rows(items)
            } label: {
                Text("\(title) · \(items.count)")
                    .font(AnchorFont.label)
                    .tracking(1.2)
                    .textCase(.uppercase)
                    .foregroundStyle(AnchorColor.textSecondary)
                    .frame(minHeight: 44)
            }
            .tint(AnchorColor.textSecondary)
        }
    }

    private var earlierBuckets: [DailyChecklistItem] {
        switch period {
        case .morning:
            return []
        case .day:
            return groups.morning.filter { $0.isCompletedToday() }
        case .evening:
            return (groups.morning + groups.day).filter { $0.isCompletedToday() }
        }
    }

    private var laterBuckets: [DailyChecklistItem] {
        switch period {
        case .morning:
            return groups.day + groups.evening
        case .day:
            return groups.evening + groups.morning.filter { !$0.isCompletedToday() }
        case .evening:
            return (groups.morning + groups.day).filter { !$0.isCompletedToday() }
        }
    }

    private func taskSubtitle(_ task: PeriodicTask) -> String {
        if task.isSeverelyOverdue {
            return "\(task.daysOverdue) days overdue"
        }
        if let last = task.lastCompletedDate {
            let days = Calendar.current.daysBetween(last, and: Date())
            if days == 0 { return "Last done today" }
            if days == 1 { return "Last done yesterday" }
            return "Last done \(days) days ago"
        }
        return "Never done"
    }
}
