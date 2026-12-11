import SwiftUI
import SwiftData

struct ExerciseHistoryView: View {
    let exercise: Exercise

    @Query(
        filter: #Predicate<WorkoutSession> { $0.isDeleted == false },
        sort: \WorkoutSession.date,
        order: .reverse
    ) private var sessions: [WorkoutSession]

    private var history: [(session: WorkoutSession, sets: [SetLog])] {
        sessions.compactMap { session in
            let sets = session.setLogs
                .filter { !$0.isDeleted && $0.exerciseName == exercise.name }
                .sorted { $0.setNumber < $1.setNumber }
            return sets.isEmpty ? nil : (session, sets)
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AnchorSpacing.section) {
                AnchorPageHeader(eyebrow: "History", title: exercise.name, detail: exercise.targetLabel)
                if history.isEmpty {
                    AnchorEmptyState(
                        systemImage: "clock",
                        title: "No history yet",
                        message: "Logged sets for \(exercise.name) will show up here."
                    )
                } else {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(history, id: \.session.persistentModelID) { entry in
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(alignment: .firstTextBaseline) {
                                    Text(entry.session.date, style: .date)
                                        .font(AnchorFont.body)
                                        .foregroundStyle(AnchorColor.textPrimary)
                                    Spacer(minLength: AnchorSpacing.sm)
                                    if entry.session.isDeload {
                                        StatusPill(text: "Deload", tone: .attention)
                                    }
                                }
                                Text(exercise.place == .home
                                    ? WorkoutProgression.formattedHomeSets(entry.sets, isTimed: exercise.isTimedHold)
                                    : WorkoutProgression.formattedSets(entry.sets, isRepBased: exercise.isRepBased))
                                    .font(AnchorFont.footnote)
                                    .foregroundStyle(AnchorColor.textSecondary)
                            }
                            .padding(.vertical, AnchorSpacing.md)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .accessibilityElement(children: .combine)
                            AnchorHairline()
                        }
                    }
                }
            }
            .padding(.horizontal, AnchorSpacing.xl)
            .padding(.top, AnchorSpacing.sm)
            .padding(.bottom, AnchorSpacing.xl)
        }
        .background(AnchorScreenBackground())
        .navigationTitle(exercise.name)
        .anchorHeaderOwnsTitle()
        .navigationBarTitleDisplayMode(.inline)
    }
}
