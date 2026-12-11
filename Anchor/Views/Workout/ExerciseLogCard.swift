import SwiftUI
import SwiftData

struct ExerciseLogCard: View {
    let exercise: Exercise
    let todaySession: WorkoutSession?
    let lastSets: [SetLog]
    let onEnsureSession: () -> WorkoutSession

    @Environment(LocalSwiftDataStore.self) private var store
    @State private var drafts: [SetDraft] = []

    private var readyToIncrease: Bool {
        WorkoutProgression.isReadyToIncreaseWeight(exercise: exercise, lastSets: lastSets)
    }

    private var targetLine: String {
        lastSets.isEmpty
            ? exercise.targetLabel
            : "\(exercise.targetLabel) · last \(WorkoutProgression.formattedSets(lastSets, isRepBased: exercise.isRepBased))"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AnchorSpacing.sm) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(exercise.name)
                        .font(AnchorFont.title)
                        .foregroundStyle(AnchorColor.textPrimary)
                    Text(targetLine)
                        .font(AnchorFont.footnote)
                        .foregroundStyle(AnchorColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: AnchorSpacing.sm)
                NavigationLink {
                    ExerciseHistoryView(exercise: exercise)
                } label: {
                    Text("History")
                }
                .buttonStyle(.anchorQuiet)
                .accessibilityLabel("History for \(exercise.name)")
            }

            if readyToIncrease {
                StatusPill(text: "Ready to increase weight", tone: .accent)
            }

            VStack(spacing: 0) {
                ForEach($drafts) { $draft in
                    setRow(draft: $draft)
                }
            }
        }
        .padding(.vertical, AnchorSpacing.lg)
        .onAppear { rebuildDrafts() }
        .onChange(of: loggedSetCount) { _, _ in rebuildDrafts() }
    }

    private var loggedSetCount: Int {
        WorkoutProgression.todaySets(for: exercise.name, in: todaySession)
            .filter { !$0.isDeleted }
            .count
    }

    private func setRow(draft: Binding<SetDraft>) -> some View {
        HStack(spacing: 8) {
            Text("Set \(draft.wrappedValue.setNumber)")
                .font(AnchorFont.footnote.monospacedDigit())
                .foregroundStyle(draft.wrappedValue.isLogged ? AnchorColor.accentStrong : AnchorColor.textSecondary)
                .fixedSize()
                .frame(minWidth: 48, alignment: .leading)

            if exercise.isRepBased {
                TextField("–", value: draft.weightKg, format: .number.precision(.fractionLength(0...1)))
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.center)
                    .anchorField()
                    .frame(width: 72)
                    .accessibilityLabel("Set \(draft.wrappedValue.setNumber) weight, kg")
                Text("kg")
                    .font(AnchorFont.caption)
                    .foregroundStyle(AnchorColor.textSecondary)
            }

            TextField("–", value: draft.reps.emptyWhenZero, format: .number)
                .keyboardType(.numberPad)
                .multilineTextAlignment(.center)
                .anchorField()
                .frame(width: 64)
                .accessibilityLabel("Set \(draft.wrappedValue.setNumber) \(exercise.isRepBased ? "reps" : "seconds")")
            Text(exercise.isRepBased ? "reps" : "s")
                .font(AnchorFont.caption)
                .foregroundStyle(AnchorColor.textSecondary)

            Spacer(minLength: 0)

            AnchorCompactActionButton(
                title: draft.wrappedValue.isLogged ? "Update" : "Log",
                isProminent: !draft.wrappedValue.isLogged
            ) {
                log(draft.wrappedValue)
            }
            .disabled(draft.wrappedValue.reps <= 0)
            .opacity(draft.wrappedValue.reps <= 0 ? 0.45 : 1)
        }
    }

    private func rebuildDrafts() {
        let todaySets = WorkoutProgression.todaySets(for: exercise.name, in: todaySession)
            .filter { !$0.isDeleted }
        drafts = (1...exercise.targetSetCount).map { number in
            if let logged = todaySets.first(where: { $0.setNumber == number }) {
                return SetDraft(
                    setNumber: number,
                    weightKg: WorkoutProgression.weight(logged.weightKg, for: exercise),
                    reps: logged.reps,
                    isLogged: true
                )
            }
            if let previous = lastSets.first(where: { $0.setNumber == number }) ?? lastSets.last {
                return SetDraft(
                    setNumber: number,
                    weightKg: WorkoutProgression.weight(previous.weightKg, for: exercise),
                    reps: previous.reps,
                    isLogged: false
                )
            }
            return SetDraft(setNumber: number, weightKg: 0, reps: 0, isLogged: false)
        }
    }

    private func log(_ draft: SetDraft) {
        let session = todaySession ?? onEnsureSession()
        store.logSet(
            session: session,
            exerciseName: exercise.name,
            weightKg: WorkoutProgression.weight(draft.weightKg, for: exercise),
            reps: draft.reps,
            setNumber: draft.setNumber
        )
        Haptics.light()
        if let index = drafts.firstIndex(where: { $0.setNumber == draft.setNumber }) {
            drafts[index].isLogged = true
        }
    }
}

struct SetDraft: Identifiable {
    var id: Int { setNumber }
    var setNumber: Int
    var weightKg: Double
    var reps: Int
    var isLogged: Bool
}
