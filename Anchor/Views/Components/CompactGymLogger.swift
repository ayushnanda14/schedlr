import SwiftUI
import SwiftData

/// Next unlogged set for today's split — used on Today and as Workout's thumb-zone bar.
struct CompactGymLogger: View {
    let split: SplitDay
    let exercises: [Exercise]
    let sessions: [WorkoutSession]
    let onEnsureSession: () -> WorkoutSession

    @Environment(LocalSwiftDataStore.self) private var store
    @State private var weight: Double = 0
    @State private var reps: Int = 0
    @State private var loggedPulse = false

    private var todaySession: WorkoutSession? {
        WorkoutProgression.todaySession(splitDay: split, sessions: sessions)
    }

    private var nextTarget: (exercise: Exercise, setNumber: Int, last: SetLog?)? {
        let ordered = exercises.filter { $0.splitDay == split }.sorted { $0.orderIndex < $1.orderIndex }
        for exercise in ordered {
            let logged = WorkoutProgression.todaySets(for: exercise.name, in: todaySession)
            if logged.count < exercise.targetSetCount {
                let number = logged.count + 1
                let last = WorkoutProgression.lastSets(for: exercise.name, in: sessions).last
                return (exercise, number, last)
            }
        }
        return nil
    }

    var body: some View {
        if split == .rest {
            EmptyView()
        } else if let target = nextTarget {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Next set")
                            .font(AnchorFont.label)
                            .tracking(1.2)
                            .textCase(.uppercase)
                            .foregroundStyle(AnchorColor.textSecondary)
                        Text("\(target.exercise.name)  ·  set \(target.setNumber)")
                            .font(AnchorFont.title)
                            .foregroundStyle(AnchorColor.textPrimary)
                    }
                    Spacer()
                    if let last = target.last {
                        Text("last \(lastText(last, for: target.exercise))")
                            .font(AnchorFont.footnote)
                            .foregroundStyle(AnchorColor.textSecondary)
                    }
                }

                HStack {
                    if target.exercise.isRepBased, target.exercise.place == .gym {
                        TextField("–", value: $weight, format: .number.precision(.fractionLength(0...1)))
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.center)
                            .anchorField()
                            .frame(width: 72)
                            .accessibilityLabel("Weight, kg")
                        Text("kg")
                            .font(AnchorFont.caption)
                            .foregroundStyle(AnchorColor.textSecondary)
                    }
                    TextField("–", value: $reps.emptyWhenZero, format: .number)
                        .keyboardType(.numberPad)
                        .multilineTextAlignment(.center)
                        .anchorField()
                        .frame(width: 64)
                        .accessibilityLabel(target.exercise.logsSeconds ? "Seconds" : "Reps")
                    Text(target.exercise.logsSeconds ? "s" : "reps")
                        .font(AnchorFont.caption)
                        .foregroundStyle(AnchorColor.textSecondary)
                    Spacer()
                    AnchorCompactActionButton(title: "Log") {
                        log(target)
                    }
                    .disabled(reps <= 0)
                    .opacity(reps <= 0 ? 0.45 : 1)
                }
            }
            .onAppear { prefill(target) }
            .onChange(of: "\(target.exercise.name)-\(target.setNumber)") { _, _ in
                if let next = nextTarget { prefill(next) }
            }
        } else {
            Text("All sets logged for \(split.displayName).")
                .font(AnchorFont.subheadline)
                .foregroundStyle(AnchorColor.textSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// "15 reps" or "45 s" at home; "60 kg × 8" at the gym.
    private func lastText(_ last: SetLog, for exercise: Exercise) -> String {
        guard exercise.place == .home else {
            return WorkoutProgression.formattedSets([last], isRepBased: exercise.isRepBased)
        }
        return exercise.isTimedHold ? "\(last.reps) s" : "\(last.reps) reps"
    }

    private func prefill(_ target: (exercise: Exercise, setNumber: Int, last: SetLog?)) {
        weight = WorkoutProgression.weight(target.last?.weightKg ?? 0, for: target.exercise)
        reps = target.last?.reps ?? 0
    }

    private func log(_ target: (exercise: Exercise, setNumber: Int, last: SetLog?)) {
        let session = todaySession ?? onEnsureSession()
        store.logSet(
            session: session,
            exerciseName: target.exercise.name,
            weightKg: WorkoutProgression.weight(weight, for: target.exercise),
            reps: reps,
            setNumber: target.setNumber
        )
        Haptics.light()
        if let next = nextTarget {
            prefill(next)
        }
    }
}

extension Binding where Value == Int {
    /// An unset count (0) shows the field's "–" placeholder instead of "0".
    var emptyWhenZero: Binding<Int?> {
        Binding<Int?>(get: { wrappedValue == 0 ? nil : wrappedValue }, set: { wrappedValue = $0 ?? 0 })
    }
}
