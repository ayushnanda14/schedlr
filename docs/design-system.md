# Design System

## Design north star
Direction set by you on 2026-12-06 (PLAN-004 gallery review): **Scandinavian minimalism
blended with Japanese editorial design**. Calm, refined, intentional and timeless:
minimal without being sterile, expressive without being busy. Visually quiet,
functionally powerful. Every element has a purpose; attention is earned, not demanded.

Avoid generic productivity-app looks, heavy gamification, clutter and decoration.

## Principles
- **Clean, uninterrupted backgrounds:** warm white in light mode, deep charcoal in dark. No decorative gradients or textures.
- **Generous whitespace, precise alignment, restrained type, subtle hierarchy.**
- **Monochrome foundation** (ink on warm white). A muted sage accent, plus muted ochre and brick, appear only on icons, indicators and meaningful marks.
- **Typography and hairlines over containers:** few cards, borders, shadows or rounded boxes.
- **Glance, then detail (progressive disclosure):** primary screens show only what matters now. Metrics, history, explanations and breakdowns open in sheets, popovers or detail screens.
- **Statistics read instantly:** large numerals, a small tracked label, one line of context.
- **Subtle, purposeful motion;** consistent spacing, type, icons, colour meaning and behaviour; native iOS conventions and accessibility first.

## Color
Values live in `Anchor/Theme/AnchorColor.swift`. All text tokens are at least 4.5:1 on the
background in both modes. `accent` is at least 3:1 and is used only for marks, never text.

| Token | Light | Dark | Use |
|---|---|---|---|
| `background` | `#FAF9F6` | `#121312` | Page (warm white / charcoal) |
| `surface` | `#FFFFFF` | `#1A1B1A` | Sheets and the rare raised element |
| `surfaceMuted` | `#F1F0EC` | `#222321` | Fields, chips |
| `textPrimary` (ink) | `#1B1C1A` | `#ECEBE6` | Text, and the primary button fill (`onInk` text) |
| `textSecondary` | `#6A6A64` | `#9B9A93` | Supporting text, labels |
| `border` | `#E4E2DC` | `#2A2B29` | Hairlines |
| `accentStrong` (sage) | `#4E6852` | `#A3BBA5` | Meaningful text and icons: Now label, checks, quiet actions, tint |
| `accent` (sage) | `#718A76` | `#71887A` | Marks: Now dot and rail, progress line, highlighted bar |
| `accentSoft` | `#EDF0EA` | `#1E231F` | Faint selection wash, sparingly |
| `attention` (ochre) | `#8C6420` | `#D2AA62` | Needs a look: due, overdue, reminders off |
| `danger` (brick) | `#9E4636` | `#DB8B7C` | Destructive actions only |

Rules:
- Most of any screen is ink, secondary and hairline. Accent colour appears in only a few places on a screen.
- The primary button is ink, not green.
- Status never depends on colour alone: pair it with text, an icon, shape or placement.
- No purple, no per-category colours, no large tinted surfaces.
- Feature code uses `AnchorColor` tokens only.

History: vermillion (until 2026-12-06), then a brighter light green (proposed 2026-12-06, replaced at review before shipping).

## Gradients
Page backgrounds are flat near-neutrals. Gradients are allowed only for:
- a very quiet hero wash if a single surface needs lift;
- small decorative transitions.

Rules:
- Prefer two closely related near-neutral tones.
- Keep contrast low.
- Never make a gradient the main source of meaning.
- Avoid purple-blue-pink “AI” gradients and large green washes.
- Avoid gradients on every card/button.

## Typography
Font: **Lato**.

Hierarchy should come primarily from:
- size;
- weight;
- spacing;
- placement;
- contrast.

Avoid using many font weights. Keep body text comfortable and readable.

Suggested hierarchy:
- Display: reserved for the main Today/date context or high-level summary.
- Heading: clear and compact.
- Body: highly readable.
- Secondary: restrained but accessible.
- Microcopy: short, purposeful, never tiny to the point of strain.

Small uppercase tracked labels (`AnchorFont.label`) are reserved for section headers and metric captions. Large sizes use Lato Regular; hierarchy comes from size and space, not heavy weights.

## Spacing
Use a consistent spacing scale based around small increments (approximately 4px/8px rhythm).

Prefer whitespace over decorative separators.

Spacing should establish relationships:
- close spacing = related;
- medium spacing = separate groups;
- large spacing = new section/context.

## Shapes
- Rounded corners should be present but restrained.
- Avoid turning every element into a pill.
- Pills are best for compact statuses, filters, tags, and transient choices.
- Larger surfaces may use moderate corner radii.

## Borders and shadows
Use borders primarily to clarify structure or interaction.

Shadows should be:
- subtle;
- low-contrast;
- used sparingly for elevation rather than decoration.

Avoid stacked shadows and heavy floating-card aesthetics.

## Iconography
Icons should communicate actions or status, not fill visual space.

Prefer a coherent icon set with consistent stroke/fill treatment.

Icon-only controls need accessible labels/tooltips where appropriate.

## Motion
Motion should communicate state change, hierarchy, or continuity.

Prefer:
- short fades;
- subtle movement;
- gentle expansion/collapse;
- schedule transitions that help the user understand what moved.

Avoid:
- excessive bouncing;
- long animations;
- decorative constant motion.

Respect reduced-motion preferences.

## UI composition
Prefer:
- strong page-level hierarchy;
- one dominant primary action;
- compact secondary actions;
- mixed list/timeline layouts where they improve scanning;
- contextual actions next to the thing they affect.

Do not force all information into equal visual containers.

## Cards and grouping
Group with spacing and hairlines. Lists are rows separated by `AnchorHairline`. Today's
Now item is set in type on the page, not in a box. Notices sit between hairlines, at most one
per group: reminders off; feedback on the last action (undo or a capture result); one
planning suggestion. Feedback must never hide a state that needs the user. As of PLAN-004 step 6 every screen is restyled. No screen uses a
card container, and `CompactGymLogger` callers pass `showsChrome: false`.

## Components
Defined in `Anchor/Theme/AnchorComponents.swift` and `AnchorChrome.swift`, and previewed in the
debug-only `ComponentGallery` (Settings → Debug, or launch with `-anchor-gallery <0-4>`; add
`-anchor-gallery-detail` to open the sample detail sheet).

| Component | Use |
|---|---|
| `AnchorButtonStyle` `.anchorPrimary` / `.anchorSecondary` / `.anchorQuiet` | Ink fill for the one main action; hairline outline for supporting actions; sage text for inline actions. 8 pt corners, at least 44 pt tall. |
| `AnchorSectionHeader` | Small tracked uppercase label, with an optional quiet action. |
| `AnchorRow`, `AnchorCheckRow`, `AnchorDisclosure` | Rows on the page, separated by hairlines. |
| `AnchorTimeBlockRow` | Time, a 1 pt rail (2 pt sage when current), title. Spoken as Earlier, Now or Later. At accessibility text sizes the time moves above the title. |
| `AnchorNowCard` | Today's lead in type: a sage dot and NOW label, title, time, progress line and actions. No container. |
| `AnchorProgressLine` | 2 pt sage line over a hairline. |
| `AnchorNotice` | One line between hairlines: undo, a result, reminders off, a suggestion. |
| `AnchorMetric`, `AnchorMetricStrip` | A glanceable figure: label, large numeral, context. Strips are divided by vertical hairlines and stack at large text sizes. |
| `anchorDetailSheet` | The progressive-disclosure sheet: medium detent, expandable to large. |
| `AnchorEmptyState` | Left-aligned: light icon, title, one sentence, at most one quiet action. |
| `StatusPill` | A dot and a label; neutral has no dot. |
| `AnchorPageHeader` | A pushed screen's opening: tracked eyebrow, `AnchorFont.lead` title, one line of detail, and an optional accessory. Pair it with `.anchorHeaderOwnsTitle()` so the nav bar doesn't repeat the title. |
| `AnchorForm`, `AnchorFormSection` | Settings-style forms on the page background, with hairline separators and `AnchorSectionHeader` headers. Used by Settings, Notifications, Insights and the editor sheets. |
| `.anchorSegmentedPicker()` | A segmented control at standard sizes and a menu at accessibility sizes, so segment labels never truncate. Use it instead of `.pickerStyle(.segmented)`. |

## Theme tokens
The implementation should define semantic tokens rather than hard-coded colors throughout components.

Example token families:
- `background` / `page`
- `surface`
- `surface-muted`
- `text-primary`
- `text-secondary`
- `border-subtle`
- `accent-strong`, `accent`, `accent-soft` (green)
- `on-accent`, `on-accent-strong`
- `attention`, `attention-soft`
- `danger`

The exact values should live in the app's styling/token system rather than in feature components.
