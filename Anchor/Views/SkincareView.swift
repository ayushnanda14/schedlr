import SwiftUI
import SwiftData

struct SkincareView: View {
    @Environment(LocalSwiftDataStore.self) private var store
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Query(
        filter: #Predicate<SkincareNightLog> { $0.isDeleted == false },
        sort: \SkincareNightLog.date,
        order: .reverse
    ) private var nightLogs: [SkincareNightLog]
    @Query(filter: #Predicate<DailyChecklistItem> { $0.isDeleted == false }) private var checklistItems: [DailyChecklistItem]
    @Query(filter: #Predicate<UserProfile> { $0.isDeleted == false }) private var profiles: [UserProfile]
    @Query(
        filter: #Predicate<RoutineStep> { $0.isDeleted == false },
        sort: \RoutineStep.sortIndex
    ) private var routineSteps: [RoutineStep]

    private var tonightLog: SkincareNightLog? {
        nightLogs.first { Calendar.current.isDateInToday($0.date) }
    }

    private var lastNightLog: SkincareNightLog? {
        nightLogs.first { !Calendar.current.isDateInToday($0.date) }
    }

    private var selectedActive: SkincareActive {
        if tonightLog != nil {
            return SkincareActive.fromStored(tonightLog?.activeUsed)
        }
        return SkincareRotation.recommended(after: SkincareActive.fromStored(lastNightLog?.activeUsed))
    }

    private var recommendedActive: SkincareActive {
        SkincareRotation.recommended(after: SkincareActive.fromStored(lastNightLog?.activeUsed))
    }

    private var shouldWarnSpacing: Bool {
        let last = SkincareActive.fromStored(lastNightLog?.activeUsed)
        return last.needsSpacing && last == selectedActive
    }

    private var morningSteps: [RoutineStep] {
        routineSteps.filter { $0.category == .skincareAM }
    }

    private var eveningSteps: [RoutineStep] {
        routineSteps.filter { $0.category == .skincarePM }
    }

    private var highlightedMorningStepID: UUID? {
        morningSteps.first { !store.isRoutineStepCompleteToday(stepID: $0.id) }?.id
    }

    private var highlightedEveningStepID: UUID? {
        eveningSteps.first { !store.isRoutineStepCompleteToday(stepID: $0.id) }?.id
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AnchorSpacing.section) {
                AnchorPageHeader(eyebrow: "Routine", title: "Skincare", detail: "Tonight: \(selectedActive.displayName)")
                amSection
                pmSection
            }
            .padding(.horizontal, AnchorSpacing.xl)
            .padding(.top, AnchorSpacing.sm)
            .padding(.bottom, AnchorSpacing.xl)
        }
        .background(AnchorScreenBackground())
        .navigationTitle("Skincare")
        .anchorHeaderOwnsTitle()
        .anchorTabRoot()
        .anchorHardScrollEdge([.bottom])
        .onAppear {
            store.ensureRoutineCatalog()
            store.backfillRoutineCompletions()
            syncTodayChecklist()
        }
    }

    private var amSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            AnchorSectionHeader(title: "Morning")
            ForEach(morningSteps, id: \.persistentModelID) { step in
                AnchorHairline()
                stepToggle(step, highlighted: step.id == highlightedMorningStepID)
            }
            AnchorHairline()
        }
    }

    private var pmSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            AnchorSectionHeader(title: "Evening")

            ForEach(eveningSteps.filter { $0.key == "skincare.pm.cleanser" }, id: \.persistentModelID) { step in
                AnchorHairline()
                stepToggle(step, highlighted: step.id == highlightedEveningStepID)
            }

            AnchorHairline()
            activeRow

            if shouldWarnSpacing {
                AnchorNotice(
                    systemImage: "exclamationmark.circle",
                    message: "Same strong active two nights in a row. Adapalene and benzoyl peroxide usually need spacing while you ramp up.",
                    tone: .attention
                )
            }

            ForEach(eveningSteps.filter { $0.key != "skincare.pm.cleanser" }, id: \.persistentModelID) { step in
                AnchorHairline()
                stepToggle(step, highlighted: false)
            }

            AnchorHairline()
            Toggle(isOn: Binding(
                get: { tonightLog?.irritationFlag ?? false },
                set: { newValue in
                    store.upsertSkincareNightLog { log in
                        log.irritationFlag = newValue
                    }
                }
            )) {
                Text("Irritation today")
                    .font(AnchorFont.body)
                    .foregroundStyle(AnchorColor.textPrimary)
            }
            .tint(AnchorColor.accentStrong)
            .padding(.vertical, AnchorSpacing.sm)
            .frame(minHeight: 44)
            AnchorHairline()
        }
    }

    private var activeRow: some View {
        // At accessibility sizes the menu sits under the label so neither breaks mid-word.
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: AnchorSpacing.sm))
            : AnyLayout(HStackLayout(alignment: .center, spacing: AnchorSpacing.md))
        return layout {
            VStack(alignment: .leading, spacing: 2) {
                Text("Active")
                    .font(AnchorFont.body)
                    .foregroundStyle(AnchorColor.textPrimary)
                Text("Suggested tonight: \(recommendedActive.displayName)")
                    .font(AnchorFont.footnote)
                    .foregroundStyle(AnchorColor.textSecondary)
            }
            if !dynamicTypeSize.isAccessibilitySize {
                Spacer(minLength: AnchorSpacing.sm)
            }
            Menu {
                Picker("Active", selection: activeBinding) {
                    ForEach(SkincareActive.allCases) { active in
                        Text(active.displayName).tag(active)
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Text(selectedActive.displayName)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(AnchorFont.caption)
                        .accessibilityHidden(true)
                }
            }
            .buttonStyle(.anchorQuiet)
            .accessibilityLabel("Active")
            .accessibilityValue(selectedActive.displayName)
        }
        .padding(.vertical, AnchorSpacing.sm)
        .frame(minHeight: 44)
    }

    /// The next unfinished step carries a quiet "Next" marker instead of a highlighted border.
    private func stepToggle(_ step: RoutineStep, highlighted: Bool) -> some View {
        let complete = store.isRoutineStepCompleteToday(stepID: step.id)
        return AnchorCheckRow(
            title: step.title,
            trailing: (highlighted && !complete) ? "Next" : nil,
            isDone: complete
        ) {
            store.toggleRoutineStep(stepID: step.id)
            if !complete, step.category == .skincarePM, tonightLog == nil {
                store.upsertSkincareNightLog { log in
                    if log.activeUsed == nil {
                        log.activeUsed = recommendedActive.storedValue
                    }
                }
            }
            syncTodayChecklist()
        }
    }

    private var activeBinding: Binding<SkincareActive> {
        Binding(
            get: { selectedActive },
            set: { newValue in
                store.upsertSkincareNightLog { log in
                    log.activeUsed = newValue.storedValue
                }
                syncTodayChecklist()
            }
        )
    }

    private func syncTodayChecklist() {
        let amDone = morningSteps.filter { !$0.isOptional }.allSatisfy {
            store.isRoutineStepCompleteToday(stepID: $0.id)
        }
        setChecklist("AM skincare", completed: amDone)

        let pmDone = eveningSteps.filter { !$0.isOptional }.allSatisfy {
            store.isRoutineStepCompleteToday(stepID: $0.id)
        }
        setChecklist("PM skincare", completed: pmDone)
    }

    private func setChecklist(_ title: String, completed: Bool) {
        // A turned-off item takes no new completions (PLAN-019).
        guard let item = checklistItems.first(where: { $0.title == title }), item.isActive else { return }
        guard item.isCompletedToday() != completed else { return }
        let mode = profiles.first?.currentMode ?? .normal
        store.toggleChecklistItem(itemID: item.id, mode: mode)
    }
}

#Preview {
    SkincareView()
        .anchorPreview()
}
