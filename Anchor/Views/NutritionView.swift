import SwiftUI
import SwiftData

struct NutritionView: View {
    @Environment(LocalSwiftDataStore.self) private var store
    @Query(filter: #Predicate<UserProfile> { $0.isDeleted == false }) private var profiles: [UserProfile]
    @Query(
        filter: #Predicate<WeightEntry> { $0.isDeleted == false },
        sort: \WeightEntry.date
    ) private var weightEntries: [WeightEntry]
    @Query(filter: #Predicate<DailyChecklistItem> { $0.isDeleted == false }) private var checklistItems: [DailyChecklistItem]

    @State private var weightInput = ""

    private var profile: UserProfile? { profiles.first }
    private var proteinItem: DailyChecklistItem? {
        // Turned off in Settings → Checklist: no row, so no new completions (PLAN-019).
        checklistItems.first { $0.title == "Hit protein target" && $0.isActive }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AnchorSpacing.section) {
                AnchorPageHeader(eyebrow: "Routine", title: "Nutrition", detail: "Targets follow your latest weigh-in.")
                if let profile {
                    targets(profile)
                    VStack(alignment: .leading, spacing: 0) {
                        AnchorHairline()
                        proteinToggle
                        AnchorHairline()
                    }
                    weighIn(profile)
                }
            }
            .padding(.horizontal, AnchorSpacing.xl)
            .padding(.top, AnchorSpacing.sm)
            .padding(.bottom, AnchorSpacing.xl)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(AnchorScreenBackground())
        .navigationTitle("Nutrition")
        .anchorHeaderOwnsTitle()
        .anchorTabRoot()
        .onAppear {
            if let profile {
                weightInput = String(format: "%.1f", profile.weightKg)
            }
        }
    }

    private func targets(_ profile: UserProfile) -> some View {
        AnchorMetricStrip {
            AnchorMetric(
                label: "Protein",
                value: String(format: "%.0f", NutritionMath.proteinTargetG(weightKg: profile.weightKg)),
                unit: "g",
                context: "Daily target"
            )
            AnchorMetric(
                label: "Calories",
                value: String(format: "%.0f", NutritionMath.calorieTarget(profile: profile)),
                unit: "kcal",
                context: "Daily target"
            )
        }
    }

    @ViewBuilder
    private var proteinToggle: some View {
        if let proteinItem, let profile {
            AnchorCheckRow(
                title: "Hit protein target",
                detail: String(format: "%.0f g today", NutritionMath.proteinTargetG(weightKg: profile.weightKg)),
                isDone: proteinItem.isCompletedToday(),
                detailIsAttention: false
            ) {
                store.toggleChecklistItem(itemID: proteinItem.id, mode: profile.currentMode)
            }
        }
    }

    /// The weekly weigh-in. The weight trend itself lives in Progress.
    private func weighIn(_ profile: UserProfile) -> some View {
        VStack(alignment: .leading, spacing: AnchorSpacing.sm) {
            AnchorSectionHeader(title: "Weigh-in")
            Text("Log a weekly weigh-in. It updates your protein and calorie targets; the trend is in Progress.")
                .font(AnchorFont.footnote)
                .foregroundStyle(AnchorColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: AnchorSpacing.sm) {
                TextField("kg", text: $weightInput)
                    .keyboardType(.decimalPad)
                    .anchorField()
                    .frame(maxWidth: 120)
                Text("kg")
                    .font(AnchorFont.subheadline)
                    .foregroundStyle(AnchorColor.textSecondary)
                Spacer(minLength: 0)
                Button("Save") { saveWeight(profile: profile) }
                    .buttonStyle(.anchorSecondary)
                    .disabled(parsedWeight == nil)
                    .accessibilityIdentifier(AnchorAID.nutritionSave)
            }
            if let latest = weightEntries.last {
                Text("Last logged \(latest.date.formatted(date: .abbreviated, time: .omitted)): \(String(format: "%.1f", latest.weightKg)) kg")
                    .font(AnchorFont.footnote)
                    .foregroundStyle(AnchorColor.textSecondary)
            }
        }
    }

    private var parsedWeight: Double? {
        let normalized = weightInput.replacingOccurrences(of: ",", with: ".")
        guard let value = Double(normalized), value > 0, value < 400 else { return nil }
        return value
    }

    private func saveWeight(profile: UserProfile) {
        guard let value = parsedWeight else { return }
        store.saveWeight(kg: value, on: Date(), profile: profile)
    }
}

#Preview {
    NutritionView()
        .anchorPreview()
}
