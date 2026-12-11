import SwiftUI
import SwiftData

extension TodayView {

    // MARK: - Glance

    private func glanceItems(profile: UserProfile) -> [DailyChecklistItem] {
        DailyChecklistItem.today(checklistItems, mode: profile.currentMode)
    }

    /// Two glanceable figures; tapping them opens the checklist breakdown.
    @ViewBuilder
    func glance(profile: UserProfile) -> some View {
        let items = glanceItems(profile: profile)
        let summary = TodayGlance(items: items.map {
            .init(title: $0.displayTitle(trainingPlace: profile.trainingPlace), isDone: $0.isCompletedToday(), streakDays: $0.streakCount)
        })
        if summary.total > 0 {
            Button { showGlanceDetail = true } label: {
                AnchorMetricStrip {
                    AnchorMetric(
                        label: "Checklist",
                        value: "\(summary.done)/\(summary.total)",
                        context: summary.remaining == 0 ? "All done" : "\(summary.remaining) left",
                        contextTone: summary.remaining == 0 ? .accent : .neutral
                    )
                    AnchorMetric(
                        label: "Best streak",
                        value: "\(summary.bestStreak?.days ?? 0)",
                        unit: summary.bestStreak?.days == 1 ? "day" : "days",
                        context: summary.bestStreak?.title ?? "Starts with today"
                    )
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens today's checklist breakdown")
            .accessibilityIdentifier("today.glance")
        }
    }

    func glanceDetail(profile: UserProfile) -> some View {
        let items = glanceItems(profile: profile).sorted { $0.streakCount > $1.streakCount }
        return VStack(alignment: .leading, spacing: 0) {
            AnchorSectionHeader(title: "Today's checklist")
            ForEach(items, id: \.persistentModelID) { item in
                AnchorRow(
                    title: item.displayTitle(trainingPlace: profile.trainingPlace),
                    detail: item.streakCount > 0 ? "\(item.streakCount)-day streak" : "No streak yet",
                    isDimmed: item.isCompletedToday()
                ) {
                    if item.isCompletedToday() {
                        StatusPill(text: "Done", tone: .accent)
                    }
                }
                AnchorHairline()
            }
            Text("A streak counts consecutive days an item was completed. Undoing a completion removes it from the count.")
                .font(AnchorFont.footnote)
                .foregroundStyle(AnchorColor.textSecondary)
                .padding(.top, AnchorSpacing.lg)
        }
    }

    func dayLabelText(profile: UserProfile) -> some View {
        Text(dayLabel(profile: profile))
            .font(AnchorFont.subheadline)
            .foregroundStyle(AnchorColor.textSecondary)
    }

    private func dayLabel(profile: UserProfile) -> String {
        if profile.currentMode == .away { return "Away" }
        return todaySplit == .rest ? "Rest day" : "\(todaySplit.displayName) day"
    }

    /// Mode stays on Today (PLAN-004 navigation map), as a quiet menu instead of a picker.
    func modeMenu(profile: UserProfile) -> some View {
        Menu {
            Picker("Mode", selection: Binding(
                get: { profile.currentMode },
                set: { newMode in
                    profile.currentMode = newMode
                    store.persist(profile)
                    refreshNotifications()
                }
            )) {
                ForEach(AppMode.allCases) { mode in
                    Text(mode.displayName).tag(mode)
                }
            }
        } label: {
            HStack(spacing: 2) {
                Text(profile.currentMode.displayName)
                Image(systemName: "chevron.up.chevron.down")
                    .font(AnchorFont.caption)
                    .accessibilityHidden(true)
            }
            .font(AnchorFont.subheadlineEmphasized)
            .foregroundStyle(AnchorColor.accentStrong)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .accessibilityLabel("Mode")
        .accessibilityValue(profile.currentMode.displayName)
        .accessibilityIdentifier("today.mode")
    }
}
