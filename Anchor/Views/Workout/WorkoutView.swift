import SwiftUI
import SwiftData
import UIKit

struct WorkoutView: View {
    @Environment(LocalSwiftDataStore.self) private var store
    @Environment(UndoCoordinator.self) private var undoCoordinator

    @Query(filter: #Predicate<UserProfile> { $0.isDeleted == false }) private var profiles: [UserProfile]
    @Query(
        filter: #Predicate<Exercise> { $0.isDeleted == false },
        sort: \Exercise.orderIndex
    ) private var exercises: [Exercise]
    @Query(
        filter: #Predicate<WorkoutSession> { $0.isDeleted == false },
        sort: \WorkoutSession.date,
        order: .reverse
    ) private var sessions: [WorkoutSession]
    @Query(filter: #Predicate<GymScheduleDay> { $0.isDeleted == false }) private var gymSchedule: [GymScheduleDay]

    @State private var selectedSplit: SplitDay?
    @State private var notesText = ""

    private var profile: UserProfile? { profiles.first }
    private var scheduledSplit: SplitDay { GymDay.split(schedule: gymSchedule) }
    private var activeSplit: SplitDay { selectedSplit ?? scheduledSplit }

    private var place: TrainingPlace { profile?.trainingPlace ?? .gym }

    private var todayExercises: [Exercise] {
        WorkoutProgression.program(exercises, split: activeSplit, place: .gym)
    }

    private var todaySession: WorkoutSession? {
        WorkoutProgression.todaySession(splitDay: activeSplit, sessions: sessions)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AnchorSpacing.section) {
                if place == .home {
                    homeLog
                } else {
                    header
                }
                if let notice {
                    notice
                }

                if place == .home {
                    WorkoutLogForm()
                } else if activeSplit == .rest {
                    restState
                } else {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(todayExercises, id: \.persistentModelID) { exercise in
                            ExerciseLogCard(
                                exercise: exercise,
                                todaySession: todaySession,
                                lastSets: WorkoutProgression.lastSets(
                                    for: exercise.name,
                                    in: sessions
                                ),
                                onEnsureSession: ensureTodaySession
                            )
                            AnchorHairline()
                        }
                    }
                    sessionNotes
                }
            }
            .padding(.horizontal, AnchorSpacing.xl)
            .padding(.top, AnchorSpacing.sm)
            .padding(.bottom, AnchorSpacing.xl)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(AnchorScreenBackground())
        .navigationTitle("Workout")
        .anchorTabRoot()
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { hideKeyboard() }
            }
        }
        .safeAreaInset(edge: .bottom) {
            if place == .gym, activeSplit != .rest {
                VStack(spacing: 0) {
                    AnchorHairline()
                    CompactGymLogger(
                        split: activeSplit,
                        exercises: todayExercises,
                        sessions: sessions,
                        onEnsureSession: ensureTodaySession
                    )
                    .padding(.horizontal, AnchorSpacing.xl)
                    .padding(.vertical, AnchorSpacing.md)
                }
                .background(AnchorColor.background)
            }
        }
        .onAppear { syncNotes() }
        .onChange(of: activeSplit) { _, _ in syncNotes() }
    }

    // MARK: - Header

    private var header: some View {
        AnchorPageHeader(
            eyebrow: Date().formattedDayName(),
            title: scheduledSplit == .rest ? "Rest day" : scheduledSplit.displayName,
            detail: headerDetail
        ) {
            if scheduledSplit == .rest {
                Menu {
                    Picker("Log a split", selection: Binding(
                        get: { activeSplit },
                        set: { selectedSplit = $0 }
                    )) {
                        Text("Rest").tag(SplitDay.rest)
                        ForEach(SplitDay.allCases.filter { $0 != .rest }) { split in
                            Text(split.displayName).tag(split)
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(activeSplit == .rest ? "Log a makeup session" : "Logging \(activeSplit.displayName)")
                        Image(systemName: "chevron.up.chevron.down")
                            .font(AnchorFont.caption)
                            .accessibilityHidden(true)
                    }
                }
                .buttonStyle(.anchorQuiet)
                .padding(.leading, -AnchorSpacing.xs)
                .accessibilityLabel("Log a split")
                .accessibilityValue(activeSplit.displayName)
            }
        }
    }

    private var headerDetail: String? {
        guard activeSplit != .rest else { return nil }
        let count = todayExercises.count
        return count == 1 ? "1 exercise" : "\(count) exercises"
    }

    /// At home there's no program: the workout log (PLAN-019 P19-D), with its Undo.
    @ViewBuilder
    private var homeLog: some View {
        AnchorPageHeader(eyebrow: Date().formattedDayName(), title: "Log today's workout")
        if let token = undoCoordinator.token, case .homeWorkout = token.kind {
            UndoBanner(message: token.message) { undoCoordinator.undo(using: store) }
        }
    }

    /// One notice at a time: the deload nudge (it has an action) before the Away-mode note.
    private var notice: AnchorNotice? {
        // Deloads are for lifting weight.
        if place == .gym, WorkoutProgression.shouldNudgeDeload(sessions: sessions) {
            return AnchorNotice(
                systemImage: "arrow.down.right",
                message: "Six weeks since your last deload. A lighter week helps you keep progressing.",
                tone: .attention,
                actionTitle: "Logged a deload",
                action: markDeload
            )
        }
        if profile?.currentMode == .away {
            return AnchorNotice(
                systemImage: "airplane",
                message: "Workout reminders are paused while you're away. You can still log a session."
            )
        }
        return nil
    }

    private var restState: some View {
        AnchorEmptyState(
            systemImage: "moon",
            title: "No lifts today",
            message: "Rest is part of the programme. To log a makeup session, choose a split above."
        )
    }

    // MARK: - Notes

    private var sessionNotes: some View {
        VStack(alignment: .leading, spacing: 8) {
            AnchorSectionLabel(title: "Session notes")
            TextField("Optional notes", text: $notesText, axis: .vertical)
                .lineLimit(2...4)
                .anchorField()
                .onChange(of: notesText) { _, newValue in
                    guard todaySession != nil || !newValue.isEmpty else { return }
                    let session = todaySession ?? ensureTodaySession()
                    store.updateWorkoutNotes(session, notes: newValue.isEmpty ? nil : newValue)
                }
        }
    }

    // MARK: - Actions

    @discardableResult
    private func ensureTodaySession() -> WorkoutSession {
        store.ensureWorkoutSession(splitDay: activeSplit, notes: notesText.isEmpty ? nil : notesText)
    }

    private func markDeload() {
        let session = todaySession ?? ensureTodaySession()
        store.markSessionDeload(session)
        notesText = session.notes ?? "Deload"
    }

    private func syncNotes() {
        notesText = todaySession?.notes ?? ""
    }

    private func hideKeyboard() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
}

#Preview {
    WorkoutView()
        .anchorPreview()
}
