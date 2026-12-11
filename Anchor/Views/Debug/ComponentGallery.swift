#if DEBUG
import Charts
import SwiftUI

/// Debug-only gallery of the PLAN-004 design system, used for the palette and copy approval
/// gate (P2-A, P2-B). Reachable from Settings in debug builds, or at launch with
/// `-anchor-gallery <page>` (add `-anchor-gallery-detail` to open the Stats detail sheet, or
/// `-anchor-gallery-scroll <id>` to open scrolled to a section, for screenshots).
/// Uses sample text only; it never reads or writes the store.
struct ComponentGallery: View {
    enum Page: Int, CaseIterable, Identifiable {
        case palette
        case controls
        case today
        case stats
        case copy
        case todayProposed
        case widgets
        case homeWalks
        case dayPlan

        var id: Int { rawValue }

        var title: String {
            switch self {
            case .palette: return "Palette"
            case .controls: return "Controls"
            case .today: return "Today"
            case .stats: return "Stats"
            case .copy: return "Copy"
            case .todayProposed: return "Proposed"
            case .widgets: return "Widgets"
            case .homeWalks: return "Home & walks"
            case .dayPlan: return "Day plan & tracking"
            }
        }
    }

    @State var page: Page = .palette
    @State var showDetail = false
    @State private var checks: Set<String> = ["Vitamins"]
    @State private var completed: Set<String> = []
    @State private var motionChecked = false
    @State private var motionProgress = 0.3
    @State private var motionCount = 3

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: AnchorSpacing.xl) {
                    Picker("Page", selection: $page) {
                        ForEach(Page.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)

                    switch page {
                    case .palette: paletteSection
                    case .controls: controlsSection
                    case .today: todaySection
                    case .stats: statsSection
                    case .copy: copySection
                    case .todayProposed: todayProposedSection
                    case .widgets: widgetsSection
                    case .homeWalks: HomeWalksGallery()
                    case .dayPlan: DayPlanGallery()
                    }
                }
                .padding(.horizontal, AnchorSpacing.xl)
                .padding(.vertical, AnchorSpacing.md)
            }
            .onAppear {
                let args = ProcessInfo.processInfo.arguments
                if let i = args.firstIndex(of: "-anchor-gallery-scroll"), args.indices.contains(i + 1) {
                    proxy.scrollTo(args[i + 1], anchor: .top)
                }
            }
        }
        .anchorScreen()
        .navigationTitle("Design gallery")
        .navigationBarTitleDisplayMode(.inline)
        .anchorDetailSheet(isPresented: $showDetail, title: "Checklist") { checklistDetail }
    }

    // MARK: Palette

    private var paletteSection: some View {
        VStack(alignment: .leading, spacing: AnchorSpacing.xl) {
            VStack(alignment: .leading, spacing: 0) {
                AnchorSectionHeader(title: "Foundation")
                swatch("Background", "Page", AnchorColor.background)
                swatch("Ink", "Text, primary button", AnchorColor.textPrimary)
                swatch("Secondary", "Supporting text", AnchorColor.textSecondary)
                swatch("Hairline", "Separators", AnchorColor.border)
            }
            VStack(alignment: .leading, spacing: 0) {
                AnchorSectionHeader(title: "Accents, used sparingly")
                swatch("Sage", "Now, progress, checks, quiet actions", AnchorColor.accentStrong, mark: AnchorColor.accent)
                swatch("Ochre", "Needs a look: due, reminders off", AnchorColor.attention)
                swatch("Brick", "Destructive only", AnchorColor.danger)
            }
            VStack(alignment: .leading, spacing: AnchorSpacing.sm) {
                AnchorSectionHeader(title: "Type")
                Text("Saturday, 6 December").font(AnchorFont.display)
                Text("Deep work: quarterly report").font(AnchorFont.heading)
                Text("Title").font(AnchorFont.title)
                Text("Body text reads comfortably at every size.").font(AnchorFont.body)
                Text("Secondary text stays readable.").font(AnchorFont.subheadline).foregroundStyle(AnchorColor.textSecondary)
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text("12").font(AnchorFont.metric.monospacedDigit())
                    Text("days").font(AnchorFont.subheadline).foregroundStyle(AnchorColor.textSecondary)
                }
            }
            .foregroundStyle(AnchorColor.textPrimary)
        }
    }

    private func swatch(_ name: String, _ use: String, _ color: Color, mark: Color? = nil) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: AnchorSpacing.md) {
                HStack(spacing: 2) {
                    Rectangle().fill(color)
                    if let mark { Rectangle().fill(mark) }
                }
                .frame(width: 44, height: 28)
                .overlay(Rectangle().strokeBorder(AnchorColor.border, lineWidth: 1))
                VStack(alignment: .leading, spacing: 1) {
                    Text(name).font(AnchorFont.subheadlineEmphasized).foregroundStyle(AnchorColor.textPrimary)
                    Text(use).font(AnchorFont.footnote).foregroundStyle(AnchorColor.textSecondary)
                }
                Spacer()
            }
            .padding(.vertical, AnchorSpacing.sm)
            AnchorHairline()
        }
    }

    // MARK: Controls

    private var controlsSection: some View {
        VStack(alignment: .leading, spacing: AnchorSpacing.xl) {
            VStack(alignment: .leading, spacing: AnchorSpacing.sm) {
                AnchorSectionHeader(title: "Buttons")
                HStack(spacing: AnchorSpacing.sm) {
                    Button("Done") {}.buttonStyle(.anchorPrimary)
                    Button("Adjust") {}.buttonStyle(.anchorSecondary)
                    Button("Skip") {}.buttonStyle(.anchorQuiet)
                }
                Button("Start workout") {}.buttonStyle(AnchorButtonStyle(kind: .primary, fullWidth: true))
            }

            VStack(alignment: .leading, spacing: AnchorSpacing.sm) {
                AnchorSectionHeader(title: "Notices, one at a time")
                AnchorNotice(systemImage: "arrow.uturn.backward", message: "Marked “Vitamins” done.", tone: .accent, actionTitle: "Undo") {}
                AnchorNotice(systemImage: "bell.slash", message: "Reminders are off. Turn them on in Settings.", tone: .attention, showsDisclosure: true)
            }

            VStack(alignment: .leading, spacing: 0) {
                AnchorSectionHeader(title: "Rows", actionTitle: "Edit") {}
                AnchorRow(systemImage: "dumbbell", title: "Push day", detail: "4 exercises · last time 52 min") {
                    AnchorDisclosure()
                }
                AnchorHairline()
                AnchorRow(systemImage: "washer", title: "Laundry", detail: "Every 7 days") {
                    StatusPill(text: "Due", tone: .attention)
                }
                AnchorHairline()
                AnchorRow(systemImage: "drop", title: "Evening skincare", detail: "21:40", isDimmed: true) {
                    StatusPill(text: "Done", tone: .accent)
                }
                AnchorHairline()
                AnchorRow(systemImage: "leaf", title: "Stretching") {
                    StatusPill(text: "Optional")
                }
            }
        }
    }

    // MARK: Today sample

    private var todaySection: some View {
        VStack(alignment: .leading, spacing: AnchorSpacing.xl) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Saturday, 6 December")
                    .font(AnchorFont.display)
                    .foregroundStyle(AnchorColor.textPrimary)
                Text("Push day · Normal")
                    .font(AnchorFont.subheadline)
                    .foregroundStyle(AnchorColor.textSecondary)
            }

            AnchorNowCard(title: "Deep work: quarterly report", timeRange: "10:00 – 11:30 · 50 min left", progress: 0.45) {
                Button("Done") {}.buttonStyle(.anchorPrimary)
                Button("Adjust") {}.buttonStyle(.anchorSecondary)
                Button("Not this") {}.buttonStyle(.anchorQuiet)
            }

            AnchorNotice(systemImage: "arrow.uturn.backward", message: "Marked “Vitamins” done.", tone: .accent, actionTitle: "Undo") {}

            VStack(alignment: .leading, spacing: AnchorSpacing.xs) {
                AnchorSectionHeader(title: "Next")
                AnchorTimeBlockRow(time: "11:30", title: "Lunch", detail: "45 min", state: .upcoming)
            }

            VStack(alignment: .leading, spacing: AnchorSpacing.xs) {
                AnchorSectionHeader(title: "Later", actionTitle: "Plan") {}
                AnchorTimeBlockRow(time: "13:00", title: "Admin and email", state: .upcoming)
                AnchorTimeBlockRow(time: "18:00", title: "Gym · push", detail: "Log workout", state: .upcoming) {
                    AnchorDisclosure()
                }
                AnchorTimeBlockRow(time: "22:30", title: "Wind down", state: .upcoming)
            }

            VStack(alignment: .leading, spacing: 0) {
                AnchorSectionHeader(title: "Also today")
                ForEach(["Vitamins", "Morning skincare", "Water plants"], id: \.self) { item in
                    AnchorCheckRow(title: item, detail: item == "Water plants" ? "Due today" : nil, isDone: checks.contains(item)) {
                        if checks.contains(item) { checks.remove(item) } else { checks.insert(item) }
                    }
                }
            }
        }
    }

    // MARK: Today, proposed (PLAN-018)

    private var todayProposedSection: some View {
        VStack(alignment: .leading, spacing: AnchorSpacing.xl) {
            AnchorNowCard(title: "Deep work: quarterly report", timeRange: "10:00 – 11:30 · 50 min left", progress: 0.45) {
                nowActions(prefix: "gallery.now", title: "Deep work: quarterly report")
            }
            VStack(alignment: .leading, spacing: AnchorSpacing.xs) {
                AnchorSectionHeader(title: "Next")
                ForEach(["Lunch", "Admin and email", "Gym · push"], id: \.self) { title in
                    AnchorTimeBlockRow(time: title == "Lunch" ? "11:30" : (title == "Admin and email" ? "13:00" : "18:00"), title: title, state: .upcoming) {
                        AnchorCompleteButton(title: title, isDone: completed.contains(title)) {
                            if completed.contains(title) { completed.remove(title) } else { completed.insert(title) }
                        }
                        .accessibilityIdentifier("gallery.complete.\(title)")
                    }
                }
            }

            AnchorNowCard(title: "Deep work: quarterly report", timeRange: "10:00 – 11:30 · Paused", progress: 0.45) {
                nowActions(prefix: "gallery.paused", title: "Deep work: quarterly report", isPaused: true)
            }
            AnchorNowCard(title: "Buffer", timeRange: "11:30 – 11:45 · 12 min left", progress: 0.2) {
                nowActions(prefix: "gallery.buffer", title: "Buffer", canComplete: false)
            }

            VStack(alignment: .leading, spacing: AnchorSpacing.sm) {
                AnchorSectionHeader(title: "Today, current")
                AnchorNowCard(title: "Deep work: quarterly report", timeRange: "10:00 – 11:30 · 50 min left", progress: 0.45) {
                    Button("Done") {}.buttonStyle(.anchorPrimary)
                    Menu {
                        Button("Add 15 min") {}
                        Button("Add 30 min") {}
                        Button("Pause") {}
                        Button("Done for now") {}
                        Divider()
                        Button("Edit or move…") {}
                    } label: { Text("Adjust") }
                        .buttonStyle(.anchorSecondary)
                    Menu {
                        Button("I'm not doing Deep work: quarterly report") {}
                        Button("I'm cleaning") {}
                        Button("I'm outside") {}
                        Button("I'm doing something else") {}
                    } label: {
                        Text("Not this")
                            .font(AnchorFont.subheadlineEmphasized)
                            .foregroundStyle(AnchorColor.accentStrong)
                            .padding(.horizontal, AnchorSpacing.xs)
                            .frame(minHeight: 44)
                    }
                }
            }
        }
    }

    private func nowActions(prefix: String, title: String, isPaused: Bool = false, canComplete: Bool = true) -> some View {
        AnchorNowActions(canComplete: canComplete, isPaused: isPaused, identifierPrefix: prefix, done: {}, add15: {}, pause: {}) {
            Button("Add 30 min") {}
            Button("Done for now") {}
            Button("Edit or move…") {}
            Divider()
            Button("I'm not doing \(title)") {}
            Button("I'm cleaning") {}
            Button("I'm outside") {}
            Button("I'm doing something else") {}
        }
    }

    // MARK: Widgets (PLAN-018 step 12)

    /// Every widget family at its point size on a 390-pt-wide iPhone, with sample snapshots.
    private var widgetsSection: some View {
        let samples = WidgetSample.all
        let goals = WidgetSample.goals
        return VStack(alignment: .leading, spacing: AnchorSpacing.xl) {
            VStack(alignment: .leading, spacing: AnchorSpacing.sm) {
                AnchorSectionHeader(title: "Home screen, small")
                widgetBackdrop {
                    LazyVGrid(columns: [GridItem(.fixed(158), spacing: 22), GridItem(.fixed(158))], alignment: .leading, spacing: AnchorSpacing.md) {
                        ForEach(samples) { sample in
                            captioned(sample.name) {
                                homeWidget(width: 158) { NowSmallWidgetView(snapshot: sample.snapshot, date: WidgetSample.now) }
                            }
                        }
                    }
                }
            }
            VStack(alignment: .leading, spacing: AnchorSpacing.sm) {
                AnchorSectionHeader(title: "Home screen, medium").id("medium")
                widgetBackdrop {
                    VStack(alignment: .leading, spacing: AnchorSpacing.md) {
                        ForEach(samples) { sample in
                            captioned(sample.name) {
                                homeWidget(width: 338) { NowMediumWidgetView(snapshot: sample.snapshot, date: WidgetSample.now) }
                            }
                            .id("medium.\(sample.name)")
                        }
                    }
                }
            }
            VStack(alignment: .leading, spacing: AnchorSpacing.sm) {
                AnchorSectionHeader(title: "Lock screen").id("lock")
                lockBackdrop {
                    LazyVGrid(columns: [GridItem(.fixed(160), spacing: 18), GridItem(.fixed(160))], alignment: .leading, spacing: AnchorSpacing.md) {
                        ForEach(samples) { sample in
                            captioned(sample.name) {
                                NowRectangularWidgetView(snapshot: sample.snapshot, date: WidgetSample.now)
                                    .frame(width: 160, height: 72)
                            }
                        }
                        captioned("Goals") { GoalsRectangularWidgetView(snapshot: goals, date: WidgetSample.now).frame(width: 160, height: 72) }
                        captioned("No goals") { GoalsRectangularWidgetView(snapshot: nil, date: WidgetSample.now).frame(width: 160, height: 72) }
                    }
                    HStack(spacing: AnchorSpacing.lg) {
                        captioned("Goals") { GoalsCircularWidgetView(snapshot: goals, date: WidgetSample.now).frame(width: 72, height: 72) }
                        captioned("No goals") { GoalsCircularWidgetView(snapshot: nil, date: WidgetSample.now).frame(width: 72, height: 72) }
                    }
                    .id("lock.circular")
                    ForEach(samples) { sample in
                        captioned("Inline, \(sample.name.lowercased())") {
                            NowInlineWidgetView(snapshot: sample.snapshot, date: WidgetSample.now)
                                .font(.body)
                                .lineLimit(1)
                                .frame(width: 234, height: 26)
                        }
                    }
                }
            }
        }
    }

    private func homeWidget(width: CGFloat, @ViewBuilder content: () -> some View) -> some View {
        content()
            .padding(16)
            .frame(width: width, height: 158)
            .background(AnchorColor.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private func captioned(_ caption: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: AnchorSpacing.xs) {
            content()
            Text(caption).font(AnchorFont.caption).foregroundStyle(.secondary)
        }
    }

    private func widgetBackdrop(@ViewBuilder content: () -> some View) -> some View {
        content()
            .padding(AnchorSpacing.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(.systemGray4), in: RoundedRectangle(cornerRadius: AnchorRadius.hero, style: .continuous))
    }

    private func lockBackdrop(@ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: AnchorSpacing.lg) { content() }
            .foregroundStyle(.white)
            .padding(AnchorSpacing.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                LinearGradient(colors: [Color(red: 0.10, green: 0.16, blue: 0.22), Color(red: 0.22, green: 0.18, blue: 0.24), Color(red: 0.08, green: 0.09, blue: 0.10)],
                               startPoint: .topLeading, endPoint: .bottomTrailing),
                in: RoundedRectangle(cornerRadius: AnchorRadius.hero, style: .continuous)
            )
            .environment(\.colorScheme, .dark)
    }

    private struct WidgetSample: Identifiable {
        let name: String
        let snapshot: WidgetSnapshot?
        var id: String { name }

        /// 10:40 today: Deep work is a little under halfway.
        static let now = Calendar.current.date(bySettingHour: 10, minute: 40, second: 0, of: .now) ?? .now

        static func at(_ hour: Int, _ minute: Int = 0) -> Date {
            Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: now) ?? now
        }

        static let lunch = WidgetSnapshot.Item(title: "Lunch", startAt: at(12), endAt: at(12, 45))

        static let all: [WidgetSample] = [
            WidgetSample(name: "In progress", snapshot: WidgetSnapshot(
                generatedAt: now, current: .init(title: "Deep work", startAt: at(10), endAt: at(11, 30)), next: lunch
            )),
            WidgetSample(name: "Long title", snapshot: WidgetSnapshot(
                generatedAt: now,
                current: .init(title: "Quarterly report draft for the leadership review", startAt: at(10), endAt: at(11, 30)),
                next: .init(title: "Call with the accountant about the move", startAt: at(12), endAt: at(12, 30))
            )),
            WidgetSample(name: "Status only", snapshot: WidgetSnapshot(
                generatedAt: now, next: lunch, status: .init(title: "Cleaning", since: at(10, 15))
            )),
            WidgetSample(name: "Empty", snapshot: nil),
            WidgetSample(name: "Away", snapshot: WidgetSnapshot(generatedAt: now, isAway: true)),
        ]

        static let goals = WidgetSnapshot(generatedAt: now, goals: [
            .init(title: "Read", done: 1, target: 3),
            .init(title: "Gym", done: 4, target: 4),
            .init(title: "Spanish", done: 2, target: 5),
            .init(title: "Long walks", done: 0, target: 2),
        ])
    }

    // MARK: Stats: glance, then detail

    private var statsSection: some View {
        VStack(alignment: .leading, spacing: AnchorSpacing.xl) {
            Text("Glance first. Tap a figure for its breakdown.")
                .font(AnchorFont.footnote)
                .foregroundStyle(AnchorColor.textSecondary)

            Button { showDetail = true } label: {
                VStack(alignment: .leading, spacing: AnchorSpacing.md) {
                    AnchorMetricStrip {
                        AnchorMetric(label: "Checklist", value: "6/9", context: "3 left today")
                        AnchorMetric(label: "Streak", value: "12", unit: "days", context: "Best: 21", contextTone: .accent)
                    }
                    HStack {
                        Text("Breakdown")
                            .font(AnchorFont.footnote)
                            .foregroundStyle(AnchorColor.accentStrong)
                        AnchorDisclosure()
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens the breakdown")

            AnchorHairline()

            AnchorMetricStrip {
                AnchorMetric(label: "Weight", value: "72.4", unit: "kg", context: "−0.3 this week")
                AnchorMetric(label: "Workouts", value: "3", unit: "this week", context: "1 skipped", contextTone: .attention)
            }

            motionSection
        }
    }

    /// PLAN-018 step 5: the completion motion, to try by hand or record.
    private var motionSection: some View {
        VStack(alignment: .leading, spacing: AnchorSpacing.md) {
            AnchorSectionHeader(title: "Motion")
            AnchorCheckRow(title: "Check row", isDone: motionChecked) { motionChecked.toggle() }
                .accessibilityIdentifier("gallery.motion.check")
            AnchorProgressLine(value: motionProgress)
            Button("+10%") { motionProgress = motionProgress >= 1 ? 0 : motionProgress + 0.1 }
                .buttonStyle(.anchorSecondary)
                .accessibilityIdentifier("gallery.motion.progress")
            AnchorMetric(label: "Count", value: "\(motionCount)")
                .accessibilityIdentifier("gallery.motion.metric")
            Button("+1") { motionCount += 1 }
                .buttonStyle(.anchorSecondary)
                .accessibilityIdentifier("gallery.motion.increment")
        }
    }

    private struct DayValue: Identifiable {
        let id = UUID()
        let day: String
        let done: Int
    }

    private var checklistDetail: some View {
        let days = [DayValue(day: "Sun", done: 7), DayValue(day: "Mon", done: 9), DayValue(day: "Tue", done: 8),
                    DayValue(day: "Wed", done: 5), DayValue(day: "Thu", done: 9), DayValue(day: "Fri", done: 8),
                    DayValue(day: "Sat", done: 6)]
        return VStack(alignment: .leading, spacing: AnchorSpacing.xl) {
            AnchorMetric(label: "This week", value: "52/63", context: "83% of planned items")
            Chart(days) { day in
                BarMark(x: .value("Day", day.day), y: .value("Done", day.done), width: .ratio(0.35))
                    .foregroundStyle(day.day == "Sat" ? AnchorColor.accent : AnchorColor.textSecondary.opacity(0.35))
            }
            .chartYAxis(.hidden)
            .chartXAxis {
                AxisMarks { _ in AxisValueLabel().font(AnchorFont.caption).foregroundStyle(AnchorColor.textSecondary) }
            }
            .frame(height: 140)
            .accessibilityLabel("Items done per day this week")
            VStack(alignment: .leading, spacing: 0) {
                AnchorSectionHeader(title: "Most missed")
                AnchorRow(title: "Evening skincare", detail: "Missed 3 of 7") { StatusPill(text: "Evening", tone: .attention) }
                AnchorHairline()
                AnchorRow(title: "Stretching", detail: "Missed 2 of 7")
            }
            Text("Counts include items you marked optional. Skipped items don’t break a streak.")
                .font(AnchorFont.footnote)
                .foregroundStyle(AnchorColor.textSecondary)
        }
    }

    // MARK: Proposed copy (P2-B)

    private var copySection: some View {
        VStack(alignment: .leading, spacing: AnchorSpacing.xl) {
            VStack(alignment: .leading, spacing: 0) {
                AnchorSectionHeader(title: "Tabs")
                AnchorRow(systemImage: "sun.max", title: "Today", detail: "Now, next and later")
                AnchorHairline()
                AnchorRow(systemImage: "calendar", title: "Plan", detail: "Timeline, routines (workout, nutrition, skincare), house tasks")
                AnchorHairline()
                AnchorRow(systemImage: "chart.line.uptrend.xyaxis", title: "Progress", detail: "History, insights, workout progression, weight")
                AnchorHairline()
                AnchorRow(systemImage: "gearshape", title: "Settings", detail: "Profile, schedule, reminders")
            }

            VStack(alignment: .leading, spacing: 0) {
                AnchorSectionHeader(title: "Empty states")
                AnchorEmptyState(
                    systemImage: "sun.max",
                    title: "Nothing planned right now",
                    message: "Your next block will show here. Add one, or enjoy the gap.",
                    actionTitle: "Add to today"
                ) {}
                AnchorHairline()
                AnchorEmptyState(
                    systemImage: "checkmark.circle",
                    title: "All done for today",
                    message: "Everything on today’s list is checked off."
                )
                AnchorHairline()
                AnchorEmptyState(
                    systemImage: "calendar",
                    title: "No plan for today yet",
                    message: "Add a time block or capture something to plan around.",
                    actionTitle: "Capture"
                ) {}
                AnchorHairline()
                AnchorEmptyState(
                    systemImage: "chart.line.uptrend.xyaxis",
                    title: "Progress builds over a few days",
                    message: "Complete a few items and your history will appear here."
                )
            }
        }
    }
}

#Preview("Gallery") {
    NavigationStack { ComponentGallery() }
}
#endif
