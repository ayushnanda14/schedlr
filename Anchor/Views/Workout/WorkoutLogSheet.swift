import SwiftUI

/// "Log today's workout" at home (PLAN-019 P19-D, gallery screen 5): tick what you did last time,
/// or type it. Opened from Today; the Workout screen at home shows the same form.
struct WorkoutLogSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: AnchorSpacing.lg) {
                    Text("Log today's workout")
                        .font(AnchorFont.heading)
                        .foregroundStyle(AnchorColor.textPrimary)
                        .accessibilityAddTraits(.isHeader)
                    WorkoutLogForm(onSaved: { dismiss() })
                }
                .padding(.horizontal, AnchorSpacing.xl)
                .padding(.vertical, AnchorSpacing.md)
            }
            .scrollDismissesKeyboard(.interactively)
            .anchorScreen()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }
}

/// The log itself: "Same as last time" toggles, "Something else" typed, and Save. Save is off
/// while nothing is chosen or a typed line can't be read; it never guesses.
struct WorkoutLogForm: View {
    var onSaved: () -> Void = {}

    @Environment(LocalSwiftDataStore.self) private var store
    @Environment(UndoCoordinator.self) private var undoCoordinator
    @State private var remembered: [LoggedExercise] = []
    @State private var known = HomeExerciseNames()
    @State private var ticked: Set<String> = []
    @State private var typed = ""

    private var lines: [ParsedLine] { WorkoutTextParser.parse(typed, known: known) }

    private var chosen: [LoggedExercise] {
        let typedEntries = lines.compactMap { line -> LoggedExercise? in
            if case .entry(let entry) = line { return entry.logged }
            return nil
        }
        return remembered.filter { ticked.contains($0.name) } + typedEntries
    }

    private var canSave: Bool {
        !chosen.isEmpty && !lines.contains { if case .entry = $0 { return false } else { return true } }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AnchorSpacing.lg) {
            if !remembered.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    AnchorSectionHeader(title: "Same as last time")
                    ForEach(remembered) { exercise in
                        Toggle(exercise.label, isOn: Binding(
                            get: { ticked.contains(exercise.name) },
                            set: { if $0 { ticked.insert(exercise.name) } else { ticked.remove(exercise.name) } }
                        ))
                        .font(AnchorFont.body)
                        .foregroundStyle(AnchorColor.textPrimary)
                        .padding(.vertical, AnchorSpacing.sm)
                        .frame(minHeight: 44)
                        .accessibilityLabel(exercise.spokenLabel)
                        .accessibilityIdentifier("workoutLog.same.\(exercise.name)")
                        AnchorHairline()
                    }
                }
            }
            VStack(alignment: .leading, spacing: AnchorSpacing.sm) {
                AnchorSectionHeader(title: "Something else")
                // Grows instead of truncating, at AX5 too; Return starts the next entry.
                TextField("3 sets of 12 squats", text: $typed, axis: .vertical)
                    .lineLimit(1...8)
                    .anchorField()
                    .accessibilityLabel("Something else")
                    .accessibilityIdentifier("workoutLog.text")
                ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                    previewLine(line)
                }
            }
            Button("Save", action: save)
                .buttonStyle(AnchorButtonStyle(kind: .primary, fullWidth: true))
                .disabled(!canSave)
                .accessibilityIdentifier("workoutLog.save")
        }
        .onAppear(perform: reload)
        // An Undo of a log changes what was last logged.
        .onChange(of: undoCoordinator.token) { _, _ in reload() }
    }

    private func previewLine(_ line: ParsedLine) -> some View {
        let readable: Bool
        let text: String
        switch line {
        case .entry(let entry): (readable, text) = (true, entry.summary)
        case .unreadable(let raw): (readable, text) = (false, WorkoutTextParser.unreadableMessage(raw))
        case .wrongUnit(let raw, let name, let inSeconds):
            (readable, text) = (false, WorkoutTextParser.wrongUnitMessage(raw, name: name, inSeconds: inSeconds))
        }
        return HStack(alignment: .firstTextBaseline, spacing: AnchorSpacing.sm) {
            Image(systemName: readable ? "checkmark" : "questionmark")
                .foregroundStyle(readable ? AnchorColor.accentStrong : AnchorColor.attention)
                .accessibilityHidden(true)
            Text(text)
                .foregroundStyle(readable ? AnchorColor.textPrimary : AnchorColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(AnchorFont.footnote)
        .accessibilityElement(children: .combine)
    }

    private func save() {
        let exercises = chosen
        let saved = store.logHomeWorkout(exercises)
        undoCoordinator.register(UndoToken(
            message: "Logged \(exercises.map(\.name).joined(separator: ", "))",
            kind: .homeWorkout(saved)
        ))
        Haptics.light()
        typed = ""
        ticked = []
        reload()
        onSaved()
    }

    private func reload() {
        remembered = store.rememberedHomeExercises()
        known = store.homeExerciseNames()
        ticked.formIntersection(remembered.map(\.name))
    }
}

#Preview {
    WorkoutLogSheet()
        .anchorPreview()
}
