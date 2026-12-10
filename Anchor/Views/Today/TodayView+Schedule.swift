import SwiftUI
import SwiftData

extension TodayView {

    // MARK: - Now / Next / Later

    @ViewBuilder
    func schedule(snapshot: TodaySnapshot, now: Date) -> some View {
        StatusLine(
            status: currentStatus(at: now),
            now: now,
            onOpen: {
                statusItem = snapshot.current
                showStatusSheet = true
            },
            onStillGoing: stillGoing,
            onEnd: endStatus,
            onResume: { resume(item: snapshot.current) }
        )
        if let current = snapshot.current {
            nowItem(current, now: now)
        } else if !snapshot.hasAnyPlannedItems {
            AnchorEmptyState(
                systemImage: "sun.max",
                title: "Nothing planned right now",
                message: "Your next block will show here. Add one, or enjoy the gap.",
                actionTitle: "Add to today"
            ) {
                capture.showCapture = true
            }
            .accessibilityIdentifier("today.emptyCapture")
        }

        if let next = snapshot.next {
            VStack(alignment: .leading, spacing: AnchorSpacing.xs) {
                AnchorSectionHeader(title: "Next")
                timelineRow(next, state: .upcoming)
            }
        }

        let night = ProposalCoordinator(repository: store, clock: store.clock).tonight(now: now)
        // After midnight, before the usual wake, "tonight" is the night already under way.
        let afterMidnight = store.usualNightDay(containing: now) < store.clock.calendar.startOfDay(for: now)
        if night.windDownStart <= now || afterMidnight {
            VStack(alignment: .leading, spacing: AnchorSpacing.xs) {
                AnchorSectionHeader(title: "Tonight")
                windDownRow(afterMidnight ? store.usualNight(containing: now) : night, now: now, identifier: "today.tonight")
            }
        }
        if !snapshot.later.isEmpty || night.windDownStart > now {
            VStack(alignment: .leading, spacing: AnchorSpacing.xs) {
                AnchorSectionHeader(title: "Later")
                ForEach(snapshot.later) { item in
                    timelineRow(item, state: .upcoming)
                }
                if night.windDownStart > now {
                    // After midnight the night under way has the button; this evening's row doesn't.
                    windDownRow(night, now: now, offersBed: !afterMidnight)
                }
            }
        }
    }

    private func nowItem(_ item: TodayTimelineItem, now: Date) -> some View {
        AnchorNowCard(
            title: item.title,
            timeRange: [item.goalContext, timeRangeText(item) ?? item.detail, remainingCopy(for: item)].compactMap { $0 }.joined(separator: " · "),
            progress: item.progress(at: now)
        ) {
            if item.timeBlockID != nil, item.kind != .buffer {
                Button("Done") { completeTimelineItem(item) }
                    .buttonStyle(.anchorPrimary)
                    .accessibilityIdentifier("today.completeCurrent")
            }
            Menu {
                if item.timeBlockID != nil, item.kind != .buffer {
                    Button("Add 15 min") { extend(item, by: 15) }
                    Button("Add 30 min") { extend(item, by: 30) }
                    Button("Pause") { pause(item) }
                    Button("Done for now") { doneForNow(item) }
                    Divider()
                }
                Button("Edit or move…") { editingItem = item }
            } label: {
                Text("Adjust")
            }
            .buttonStyle(.anchorSecondary)
            .accessibilityHint(item.timeBlockID != nil && item.kind != .buffer
                ? "Add time, pause, stop for now, or edit"
                : "Edit or move")
            .accessibilityIdentifier("today.adjustCurrent")
            if item.kind != .buffer {
                Menu {
                    Button("I'm not doing \(item.plannedTitle ?? item.title)") {
                        correctCurrent(item, .notThis)
                    }
                    Button("I'm cleaning") { correctCurrent(item, .cleaning) }
                    Button("I'm outside") { correctCurrent(item, .outside) }
                    Button("I'm doing something else") { correctCurrent(item, .other) }
                } label: {
                    Text("Not this")
                        .font(AnchorFont.subheadlineEmphasized)
                        .foregroundStyle(AnchorColor.accentStrong)
                        .padding(.horizontal, AnchorSpacing.xs)
                        .frame(minHeight: 44)
                }
                .accessibilityIdentifier("today.correctCurrent")
            }
        }
        .contextMenu { shiftMenu(item) }
    }

    /// Tonight's protected sleep, so the end of the plannable day is visible (PLAN-005), with
    /// "Going to bed" (PLAN-010). Once you've gone to bed it says since when.
    @ViewBuilder
    private func windDownRow(_ night: SleepWindow, now: Date, offersBed: Bool = true, identifier: String = "today.windDown") -> some View {
        let time = { (date: Date) in date.formatted(date: .omitted, time: .shortened) }
        let detail = night.bedtimeMoved
            ? "Bed \(time(night.bedtime)), later after a late finish"
            : "Bed \(time(night.bedtime)) · up \(time(night.wake))"
        if !offersBed {
            AnchorTimeBlockRow(time: time(night.windDownStart), title: "Wind-down", detail: detail, state: .upcoming)
            .accessibilityIdentifier(identifier)
        } else if let since = store.inBedSince(now: now) {
            AnchorTimeBlockRow(time: time(since), title: "In bed", detail: "Usual bed \(time(night.bedtime))", state: .current)
                .accessibilityIdentifier("today.inBed")
        } else {
            AnchorTimeBlockRow(
                time: time(night.windDownStart),
                title: "Wind-down",
                detail: detail,
                state: night.windDownStart > now ? .upcoming : .current
            ) {
                Button("Going to bed") {
                    if now < night.windDownStart {
                        confirmEarlyBed = true
                    } else {
                        goToBed()
                    }
                }
                .buttonStyle(.anchorQuiet)
                .accessibilityIdentifier("today.goingToBed")
            }
            .accessibilityIdentifier(identifier)
            .confirmationDialog(
                "Going to bed now?",
                isPresented: $confirmEarlyBed,
                titleVisibility: .visible
            ) {
                Button("Yes, going to bed") { goToBed() }
                Button("Not yet", role: .cancel) {}
            } message: {
                Text("It's before wind-down (\(time(night.windDownStart))). Anchor will log your bedtime now and skip tonight's bedtime reminder.")
            }
        }
    }

    private func goToBed() {
        let change = store.goToBed()
        let time = store.clock.now.formatted(date: .omitted, time: .shortened)
        registerStatusUndo(change, message: "In bed at \(time)")
    }

    private func timelineRow(_ item: TodayTimelineItem, state: AnchorTimeState) -> some View {
        Button {
            editingItem = item
        } label: {
            AnchorTimeBlockRow(
                time: item.startAt?.formatted(date: .omitted, time: .shortened) ?? "Any time",
                title: item.title,
                detail: [item.durationMinutes.map(TodayFormat.duration(minutes:)) ?? item.detail, item.goalContext]
                    .compactMap { $0 }.joined(separator: " · "),
                state: state
            ) {
                if item.kind == .dayException {
                    StatusPill(text: "Exception", tone: .attention)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Opens edit and remove")
        .contextMenu { shiftMenu(item) }
    }

    @ViewBuilder
    private func shiftMenu(_ item: TodayTimelineItem) -> some View {
        Button("Edit") { editingItem = item }
        if item.timeBlockID != nil, item.kind != .buffer {
            Button("Mark done") { completeTimelineItem(item) }
        }
        Button("Snooze 30 min") { shift(item, .snooze) }
        Button("Move to tonight") { shift(item, .tonight) }
        Button("Move to tomorrow") { shift(item, .tomorrow) }
        Button("Remove", role: .destructive) {
            let confirmation = CaptureCoordinator(repository: store, clock: store.clock).remove(item)
            handleScheduleMutation(confirmation)
        }
    }

    private func remainingCopy(for item: TodayTimelineItem) -> String? {
        guard let end = item.endAt else { return nil }
        let now = store.clock.now
        guard end > now else { return nil }
        let minutes = max(store.clock.calendar.dateComponents([.minute], from: now, to: end).minute ?? 1, 1)
        return "\(TodayFormat.duration(minutes: minutes)) left"
    }

    /// "3:30 – 5:00 AM"-style range for the Now item; nil for unscheduled items.
    private func timeRangeText(_ item: TodayTimelineItem) -> String? {
        guard let start = item.startAt, let end = item.endAt else { return nil }
        return (start..<end).formatted(.interval.hour().minute())
    }
}
