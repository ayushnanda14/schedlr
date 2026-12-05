#if DEBUG
import SwiftUI

/// Debug-only gallery of the PLAN-004 design system, used for the palette and copy approval
/// gate (P2-A, P2-B). Reachable from Settings in debug builds, or at launch with
/// `-anchor-gallery <page>`. Uses sample text only; it never reads or writes the store.
struct ComponentGallery: View {
    enum Page: Int, CaseIterable, Identifiable {
        case palette
        case controls
        case today
        case copy

        var id: Int { rawValue }

        var title: String {
            switch self {
            case .palette: return "Palette"
            case .controls: return "Controls"
            case .today: return "Today"
            case .copy: return "Copy"
            }
        }
    }

    @State var page: Page = .palette
    @State private var checks: Set<String> = ["Vitamins"]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AnchorSpacing.xl) {
                Picker("Page", selection: $page) {
                    ForEach(Page.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)

                switch page {
                case .palette: paletteSection
                case .controls: controlsSection
                case .today: todaySection
                case .copy: copySection
                }
            }
            .padding(.horizontal, AnchorSpacing.lg)
            .padding(.vertical, AnchorSpacing.md)
        }
        .anchorScreen()
        .navigationTitle("Design gallery")
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: Palette

    private var paletteSection: some View {
        VStack(alignment: .leading, spacing: AnchorSpacing.lg) {
            AnchorSectionHeader(title: "Green")
            swatchRow([
                ("accentStrong", "Text, icons, primary button", AnchorColor.accentStrong, AnchorColor.onAccentStrong),
                ("accent", "Fills: Now rail, progress", AnchorColor.accent, AnchorColor.onAccent),
                ("accentSoft", "Washes: Now card, selection", AnchorColor.accentSoft, AnchorColor.accentStrong)
            ])
            AnchorSectionHeader(title: "Neutrals")
            swatchRow([
                ("background", "Page", AnchorColor.background, AnchorColor.textPrimary),
                ("surface", "Raised", AnchorColor.surface, AnchorColor.textPrimary),
                ("surfaceMuted", "Fields, chips", AnchorColor.surfaceMuted, AnchorColor.textPrimary)
            ])
            AnchorSectionHeader(title: "Status")
            swatchRow([
                ("attention", "Needs a look", AnchorColor.attentionSoft, AnchorColor.attention),
                ("danger", "Destructive", AnchorColor.surface, AnchorColor.danger),
                ("border", "Hairlines", AnchorColor.border, AnchorColor.textPrimary)
            ])
            AnchorSectionHeader(title: "Type")
            VStack(alignment: .leading, spacing: AnchorSpacing.sm) {
                Text("Saturday, 6 December").font(AnchorFont.display)
                Text("Heading").font(AnchorFont.heading)
                Text("Title").font(AnchorFont.title)
                Text("Body text reads comfortably at every size.").font(AnchorFont.body)
                Text("Secondary text stays readable.").font(AnchorFont.subheadline).foregroundStyle(AnchorColor.textSecondary)
                Text("Footnote and captions").font(AnchorFont.footnote).foregroundStyle(AnchorColor.textSecondary)
            }
            .foregroundStyle(AnchorColor.textPrimary)
        }
    }

    private func swatchRow(_ items: [(String, String, Color, Color)]) -> some View {
        HStack(spacing: AnchorSpacing.sm) {
            ForEach(items, id: \.0) { name, use, fill, ink in
                VStack(alignment: .leading, spacing: 2) {
                    Text("Aa").font(AnchorFont.heading).foregroundStyle(ink)
                    Spacer(minLength: AnchorSpacing.sm)
                    Text(name).font(AnchorFont.captionEmphasized).foregroundStyle(ink)
                    Text(use).font(AnchorFont.micro).foregroundStyle(ink.opacity(0.85))
                }
                .padding(AnchorSpacing.sm)
                .frame(maxWidth: .infinity, minHeight: 104, alignment: .topLeading)
                .background(fill)
                .overlay(
                    RoundedRectangle(cornerRadius: AnchorRadius.control, style: .continuous)
                        .strokeBorder(AnchorColor.border, lineWidth: 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: AnchorRadius.control, style: .continuous))
            }
        }
    }

    // MARK: Controls

    private var controlsSection: some View {
        VStack(alignment: .leading, spacing: AnchorSpacing.lg) {
            AnchorSectionHeader(title: "Buttons")
            HStack(spacing: AnchorSpacing.sm) {
                Button("Done") {}.buttonStyle(.anchorPrimary)
                Button("Adjust") {}.buttonStyle(.anchorSecondary)
                Button("Skip") {}.buttonStyle(.anchorQuiet)
            }
            Button("Start workout") {}.buttonStyle(AnchorButtonStyle(kind: .primary, fullWidth: true))

            AnchorSectionHeader(title: "Notices (one at a time)")
            AnchorNotice(systemImage: "arrow.uturn.backward", message: "Marked “Vitamins” done.", tone: .accent, actionTitle: "Undo") {}
            AnchorNotice(systemImage: "bell.slash", message: "Reminders are off. Turn them on in Settings.", tone: .attention, showsDisclosure: true)
            AnchorNotice(systemImage: "sparkles", message: "Your afternoon is full. Move laundry to tomorrow?", actionTitle: "Review") {}

            AnchorSectionHeader(title: "Rows", actionTitle: "Edit") {}
            VStack(spacing: 0) {
                AnchorRow(systemImage: "dumbbell", title: "Push day", detail: "4 exercises · last time 52 min") {
                    Image(systemName: "chevron.right").foregroundStyle(AnchorColor.textSecondary)
                }
                AnchorHairline()
                AnchorRow(systemImage: "washer", title: "Laundry", detail: "Due today") {
                    StatusPill(text: "Due", tone: .attention)
                }
                AnchorHairline()
                AnchorRow(systemImage: "drop", title: "Evening skincare", detail: "Done at 21:40", isDimmed: true) {
                    StatusPill(text: "Done", tone: .accent)
                }
            }

            AnchorSectionHeader(title: "Pills and chips")
            HStack(spacing: AnchorSpacing.sm) {
                StatusPill(text: "Planned", tone: .accent)
                StatusPill(text: "Overdue", tone: .attention)
                StatusPill(text: "Optional")
                Text("Normal").font(AnchorFont.captionEmphasized).padding(.horizontal, 12).padding(.vertical, 6).anchorChoiceChip(selected: true)
                Text("Light").font(AnchorFont.captionEmphasized).padding(.horizontal, 12).padding(.vertical, 6).anchorChoiceChip(selected: false)
            }
        }
    }

    // MARK: Today sample

    private var todaySection: some View {
        VStack(alignment: .leading, spacing: AnchorSpacing.lg) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Saturday, 6 December")
                    .font(AnchorFont.display)
                    .foregroundStyle(AnchorColor.textPrimary)
                Text("Push day · Normal")
                    .font(AnchorFont.subheadline)
                    .foregroundStyle(AnchorColor.textSecondary)
            }

            AnchorNowCard(title: "Deep work: quarterly report", timeRange: "10:00 – 11:30 · 50 min left", progress: 0.45) {
                Button("Done") {}.buttonStyle(.anchorPrimary)
                Button("Adjust") {}.buttonStyle(.anchorSecondary)
                Button("Not doing this") {}.buttonStyle(.anchorQuiet)
            }

            AnchorNotice(systemImage: "arrow.uturn.backward", message: "Marked “Vitamins” done.", tone: .accent, actionTitle: "Undo") {}

            VStack(alignment: .leading, spacing: AnchorSpacing.xs) {
                AnchorSectionHeader(title: "Next")
                AnchorTimeBlockRow(time: "11:30", title: "Lunch", detail: "45 min", state: .upcoming)
            }

            VStack(alignment: .leading, spacing: AnchorSpacing.xs) {
                AnchorSectionHeader(title: "Later", actionTitle: "Plan") {}
                AnchorTimeBlockRow(time: "13:00", title: "Admin and email", state: .upcoming)
                AnchorTimeBlockRow(time: "18:00", title: "Gym: push", detail: "Log workout", state: .upcoming) {
                    Image(systemName: "chevron.right").foregroundStyle(AnchorColor.textSecondary)
                }
                AnchorTimeBlockRow(time: "22:30", title: "Wind down", state: .upcoming)
            }

            VStack(alignment: .leading, spacing: AnchorSpacing.xs) {
                AnchorSectionHeader(title: "Also today")
                ForEach(["Vitamins", "Morning skincare", "Water plants"], id: \.self) { item in
                    AnchorCheckRow(title: item, detail: item == "Water plants" ? "Due today" : nil, isDone: checks.contains(item)) {
                        if checks.contains(item) { checks.remove(item) } else { checks.insert(item) }
                    }
                }
            }
        }
    }

    // MARK: Proposed copy (P2-B)

    private var copySection: some View {
        VStack(alignment: .leading, spacing: AnchorSpacing.lg) {
            AnchorSectionHeader(title: "Tab and screen labels")
            VStack(spacing: 0) {
                AnchorRow(systemImage: "sun.max", title: "Today", detail: "Now, next and later")
                AnchorHairline()
                AnchorRow(systemImage: "calendar", title: "Plan", detail: "Timeline · Routines: Workout, Nutrition, Skincare · House tasks")
                AnchorHairline()
                AnchorRow(systemImage: "chart.line.uptrend.xyaxis", title: "Progress", detail: "History · Insights · Workout progression · Weight")
                AnchorHairline()
                AnchorRow(systemImage: "gearshape", title: "Settings", detail: "Profile, schedule, reminders")
            }

            AnchorSectionHeader(title: "Today empty states")
            AnchorEmptyState(
                systemImage: "sun.max",
                title: "Nothing planned right now",
                message: "Your next block will show here. Add one, or enjoy the gap.",
                actionTitle: "Add to today"
            ) {}
            AnchorEmptyState(
                systemImage: "checkmark.circle",
                title: "All done for today",
                message: "Everything on today’s list is checked off."
            )
            AnchorSectionHeader(title: "Plan and Progress empty states")
            AnchorEmptyState(
                systemImage: "calendar",
                title: "No plan for today yet",
                message: "Add a time block or capture something to plan around.",
                actionTitle: "Capture"
            ) {}
            AnchorEmptyState(
                systemImage: "chart.line.uptrend.xyaxis",
                title: "Progress builds over a few days",
                message: "Complete a few items and your history will appear here."
            )
        }
    }
}

#Preview("Gallery") {
    NavigationStack { ComponentGallery() }
}
#endif
