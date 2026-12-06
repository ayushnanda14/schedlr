import SwiftUI

/// The status line at the top of Now (PLAN-005 step 7). One tap opens `StatusSheet`.
/// With an open status it shows what you said and until when, and asks "Still going?" once the
/// estimate has run out.
struct StatusLine: View {
    var status: StatusEvent?
    var now: Date
    var onOpen: () -> Void
    var onStillGoing: (Int) -> Void
    var onEnd: () -> Void
    var onResume: () -> Void = {}

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var needsCheckIn: Bool {
        guard let status, status.kind.occupiesTime, let end = status.expectedEndAt else { return false }
        return end <= now
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AnchorSpacing.xs) {
            Button(action: onOpen) {
                // At accessibility sizes "Change" beside the text squeezes it into a narrow
                // column, so it goes underneath instead.
                let layout = dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: AnchorSpacing.xs))
                    : AnyLayout(HStackLayout(spacing: AnchorSpacing.sm))
                layout {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(status?.title ?? "What are you doing?")
                            .font(status == nil ? AnchorFont.subheadline : AnchorFont.subheadlineEmphasized)
                            .foregroundStyle(status == nil ? AnchorColor.textSecondary : AnchorColor.textPrimary)
                        if let detail {
                            Text(detail)
                                .font(AnchorFont.footnote.monospacedDigit())
                                .foregroundStyle(AnchorColor.textSecondary)
                        }
                    }
                    if !dynamicTypeSize.isAccessibilitySize {
                        Spacer(minLength: AnchorSpacing.sm)
                    }
                    Text(status == nil ? "Set" : "Change")
                        .font(AnchorFont.subheadlineEmphasized)
                        .foregroundStyle(AnchorColor.accentStrong)
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(status.map { "Status: \($0.title)" } ?? "Status not set")
            .accessibilityValue(detail ?? "")
            .accessibilityHint("Opens the status list")
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier("today.status")

            if status?.kind == .onBreak {
                HStack {
                    if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 0) }
                    AnchorCompactActionButton(title: "Resume", action: onResume)
                        .accessibilityIdentifier("today.status.resume")
                    if dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 0) }
                }
            }

            if needsCheckIn, let status {
                let question = Text("Still \(status.kind == .runningLate ? "on the way" : "going")?")
                    .font(AnchorFont.footnote)
                    .foregroundStyle(AnchorColor.attention)
                let buttons = Group {
                    AnchorCompactActionButton(title: "+30 min") { onStillGoing(30) }
                        .accessibilityIdentifier("today.status.stillGoing")
                    AnchorCompactActionButton(title: "Done", isProminent: false, action: onEnd)
                        .accessibilityIdentifier("today.status.end")
                }
                if dynamicTypeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: AnchorSpacing.xs) {
                        question
                        HStack(spacing: AnchorSpacing.xs) { buttons }
                    }
                } else {
                    HStack(spacing: AnchorSpacing.xs) {
                        question
                        Spacer(minLength: 0)
                        buttons
                    }
                }
            }
        }
    }

    private var detail: String? {
        guard let status else { return nil }
        let time = { (date: Date) in date.formatted(date: .omitted, time: .shortened) }
        if status.kind == .onBreak {
            return "Paused since \(time(status.startedAt))"
        }
        guard let end = status.expectedEndAt else { return "Since \(time(status.startedAt))" }
        return "Since \(time(status.startedAt)) · until about \(time(end))"
    }
}

/// Pick a status: one tap here sets it (P3-C). Statuses that take time use the "Until about?"
/// choice above the list, which starts at "Not sure" (an hour, then you're asked again).
struct StatusSheet: View {
    var current: StatusEvent?
    var onSet: (StatusKind, String, Int?) -> Void
    var onEnd: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var minutes: Int?
    @State private var customTitle = ""
    @State private var enteringCustom = false

    private static let estimates: [(label: String, minutes: Int?)] = [
        ("30 min", 30), ("1 h", 60), ("2 h", 120), ("Not sure", nil)
    ]
    private static let order: [StatusKind] = [
        .working, .meeting, .studying, .exercising, .travelling, .unavailable, .runningLate, .onBreak, .custom
    ]

    var body: some View {
        NavigationStack {
            List {
                Section {
                    estimateChips
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                } header: {
                    Text("Until about?")
                } footer: {
                    Text("Not sure is an hour; Anchor asks again after it.")
                }

                Section {
                    ForEach(Self.order) { kind in
                        statusRow(kind)
                    }
                    if enteringCustom {
                        HStack {
                            TextField("What is it?", text: $customTitle)
                                .submitLabel(.done)
                                .onSubmit(setCustom)
                                .accessibilityIdentifier("status.customTitle")
                            Button("Set", action: setCustom)
                                .disabled(customTitle.trimmingCharacters(in: .whitespaces).isEmpty)
                                .accessibilityIdentifier("status.customSet")
                        }
                    }
                } footer: {
                    Text("Your plan is checked against this. Anything that needs to move is suggested, never moved for you.")
                }

                if let current {
                    Section {
                        Button("End \(current.title)", role: .destructive) {
                            onEnd()
                            dismiss()
                        }
                        .accessibilityIdentifier("status.end")
                    }
                }
            }
            .navigationTitle("What are you doing?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .presentationDetents([.large])
    }

    /// One scrolling row; at accessibility sizes a 2×2 grid, so the selected chip (Not sure,
    /// last) is never scrolled out of sight.
    @ViewBuilder
    private var estimateChips: some View {
        if dynamicTypeSize.isAccessibilitySize {
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: AnchorSpacing.xs) {
                ForEach(Self.estimates, id: \.label) { estimateChip($0, fillsWidth: true) }
            }
        } else {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: AnchorSpacing.xs) {
                    ForEach(Self.estimates, id: \.label) { estimateChip($0, fillsWidth: false) }
                }
            }
        }
    }

    private func estimateChip(_ estimate: (label: String, minutes: Int?), fillsWidth: Bool) -> some View {
        let selected = minutes == estimate.minutes
        return Button {
            minutes = estimate.minutes
        } label: {
            Text(estimate.label)
                .font(AnchorFont.captionEmphasized)
                .padding(.horizontal, 12)
                .frame(maxWidth: fillsWidth ? .infinity : nil, minHeight: 44)
                .anchorChoiceChip(selected: selected)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Until about \(estimate.label)")
        .accessibilityValue(selected ? "Selected" : "Not selected")
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("status.estimate.\(estimate.minutes.map(String.init) ?? "notSure")")
    }

    private func statusRow(_ kind: StatusKind) -> some View {
        Button {
            if kind == .custom {
                enteringCustom = true
            } else {
                onSet(kind, "", minutes)
                dismiss()
            }
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(kind.displayName)
                        .font(AnchorFont.body)
                        .foregroundStyle(AnchorColor.textPrimary)
                    if let note = note(for: kind) {
                        Text(note)
                            .font(AnchorFont.footnote)
                            .foregroundStyle(AnchorColor.textSecondary)
                    }
                }
                Spacer()
                if current?.kind == kind {
                    Image(systemName: "checkmark")
                        .foregroundStyle(AnchorColor.accentStrong)
                        .accessibilityHidden(true)
                }
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(current?.kind == kind ? "Current" : "")
        .accessibilityIdentifier("status.kind.\(kind.rawValue)")
    }

    private func note(for kind: StatusKind) -> String? {
        switch kind {
        case .onBreak: return "Pauses what you're doing; no end time"
        case .runningLate: return "What comes next is suggested later"
        case .exercising: return "Marks a planned workout done"
        case .custom: return "Name it"
        default: return nil
        }
    }

    private func setCustom() {
        let title = customTitle.trimmingCharacters(in: .whitespaces)
        guard !title.isEmpty else { return }
        onSet(.custom, title, minutes)
        dismiss()
    }
}
