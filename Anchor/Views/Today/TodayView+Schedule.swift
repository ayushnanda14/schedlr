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
            onResume: { Haptics.light(); resume(item: snapshot.current) }
        )
        if let overrun = overrunWorkItem(at: now, current: snapshot.current) {
            overrunCard(overrun, now: now)
        } else if let current = snapshot.current {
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
        // A morning after a night up with last night unlogged (P19-A): the sleep question offers
        // going to bed, not a row here. Once you have, last night's row says since when.
        let lastNightOpen = store.countsAsLastNight(now) && store.inBedSince(now: now) == nil
        // After midnight, before the usual wake (or in bed after a night up), "tonight" is the
        // night already under way.
        let afterMidnight = store.isAfterMidnightOfTonight(at: now) && !lastNightOpen
        if night.windDownStart <= now || afterMidnight {
            VStack(alignment: .leading, spacing: AnchorSpacing.xs) {
                AnchorSectionHeader(title: "Tonight")
                windDownRow(
                    afterMidnight ? store.sleepPlan().night(of: store.bedNightDay(at: now), calendar: store.clock.calendar) : night,
                    now: now,
                    identifier: "today.tonight"
                )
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
                    // After a night up it files the bedtime as last night's, so it stays reachable
                    // once the Morning section is dismissed.
                    windDownRow(night, now: now, offersBed: !afterMidnight, bedIsLastNight: lastNightOpen)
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
            let canComplete = item.timeBlockID != nil && item.kind != .buffer
            let isPaused = currentStatus(at: now)?.kind == .onBreak
            AnchorNowActions(
                canComplete: canComplete,
                isPaused: isPaused,
                identifierPrefix: "today.now",
                done: { completeTimelineItem(item) },
                add15: { extend(item, by: 15) },
                pause: { isPaused ? resume(item: item) : pause(item) }
            ) {
                if canComplete {
                    Button("Add 30 min") { Haptics.light(); extend(item, by: 30) }
                    Button("Done for now") { Haptics.light(); doneForNow(item) }
                }
                Button("Edit or move…") { editingItem = item }
                if item.kind != .buffer {
                    Divider()
                    Button("I'm not doing \(item.plannedTitle ?? item.title)") { correctCurrent(item, .notThis) }
                    Button("I'm cleaning") { correctCurrent(item, .cleaning) }
                    Button("I'm outside") { correctCurrent(item, .outside) }
                    Button("I'm doing something else") { correctCurrent(item, .other) }
                }
            }
        }
        .contextMenu { shiftMenu(item) }
    }

    /// Tonight's protected sleep, so the end of the plannable day is visible (PLAN-005), with
    /// "Going to bed" (PLAN-010). Once you've gone to bed it says since when.
    @ViewBuilder
    private func windDownRow(
        _ night: SleepWindow, now: Date, offersBed: Bool = true, bedIsLastNight: Bool = false, identifier: String = "today.windDown"
    ) -> some View {
        let time = { (date: Date) in date.formatted(date: .omitted, time: .shortened) }
        let detail = night.bedtimeMoved
            ? "Bed \(time(night.bedtime)), later after a late finish"
            : "Bed \(time(night.bedtime)) · up \(time(night.wake))"
        if !offersBed {
            AnchorTimeBlockRow(time: time(night.windDownStart), title: "Wind down", detail: detail, state: .upcoming)
            .accessibilityIdentifier(identifier)
        } else if let since = store.inBedSince(now: now)
                    // Any open sleep, so the row never offers a button that would do nothing.
                    ?? currentStatus(at: now).flatMap({ $0.kind == .asleep ? $0.startedAt : nil }) {
            // After a night up the time alone could read as tonight's, so the title says it.
            let title = since >= night.wake ? "In bed at \(time(since))" : "In bed"
            AnchorTimeBlockRow(time: time(since), title: title, detail: "Usual bed \(time(night.bedtime))", state: .current)
                .accessibilityIdentifier("today.inBed")
        } else {
            AnchorTimeBlockRow(
                time: time(night.windDownStart),
                title: "Wind down",
                detail: detail,
                state: night.windDownStart > now ? .upcoming : .current
            ) {
                Button("Going to bed") {
                    // Last night's bedtime isn't early for tonight: no confirmation.
                    if now < night.windDownStart && !bedIsLastNight {
                        confirmEarlyBed = true
                    } else {
                        goToBed()
                    }
                }
                .buttonStyle(.anchorQuiet)
                .accessibilityHint(bedIsLastNight ? "Logs last night's bedtime" : "")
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
                Text("It's before wind down (\(time(night.windDownStart))). Anchor will log your bedtime now and skip tonight's bedtime reminder.")
            }
        }
    }

    func goToBed() {
        let now = store.clock.now
        let lastNight = store.countsAsLastNight(now)
        let change = store.goToBed()
        let time = now.formatted(date: .omitted, time: .shortened)
        registerStatusUndo(change, message: lastNight ? "Bedtime logged for last night" : "In bed at \(time)")
    }

    private func timelineRow(_ item: TodayTimelineItem, state: AnchorTimeState) -> some View {
        AnchorTimeBlockRow(
            time: item.startAt?.formatted(date: .omitted, time: .shortened) ?? "Any time",
            title: item.title,
            detail: [item.durationMinutes.map(TodayFormat.duration(minutes:)) ?? item.detail, item.goalContext]
                .compactMap { $0 }.joined(separator: " · "),
            state: state,
            onSelect: { editingItem = item }
        ) {
            if item.kind == .dayException {
                StatusPill(text: "Changed", tone: .attention)
            }
            if item.timeBlockID != nil, item.kind != .buffer {
                AnchorCompleteButton(title: item.title, isDone: false) { completeTimelineItem(item) }
                    .accessibilityIdentifier("today.timeline.complete.\(item.id.uuidString)")
            }
        }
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
