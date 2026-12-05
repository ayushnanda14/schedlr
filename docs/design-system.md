# Design System

## Design north star
Minimal, warm, intelligent, and quietly expressive.

The visual language should feel closer to a beautifully designed personal tool than a corporate dashboard or an AI marketing site.

## Brand qualities
- Calm
- Clean
- Light
- Precise
- Human
- Slightly playful in small details
- Never loud

## Color philosophy
Decided 2026-12-06 (PLAN-001 D-05, PLAN-004): **light green** on quiet, faintly green
neutrals. This replaces the earlier vermillion identity. Exact values live in
`Anchor/Theme/AnchorColor.swift` and were reviewed in the debug design gallery.

Green comes in three roles, because light green alone is too faint for text on white:

| Token | Light | Dark | Use |
|---|---|---|---|
| `accentStrong` | `#2E7A3C` | `#8FD67E` | Text, icons, tint, the primary button. ≥4.5:1 on background and surface. |
| `accent` | `#A6DD8F` | `#6FBF5E` | Fills only: the Now rail, progress, selected chips (with `onAccent` text). Never text; never the only signal. |
| `accentSoft` | `#E4F3DD` | `#1B2A1C` | Washes: the Now card, selected rows, secondary buttons. |

Rules:
- Green marks what is current, selected or the main action. Inactive siblings use `textSecondary`, not a paler green.
- Do not fill navigation bars, page backgrounds or more than one card per screen with green.
- `attention` (amber) is the only other hue in regular use; `danger` (red) is for destructive actions only.
- Status never depends on colour alone: pair it with text, an icon, shape or placement.
- Do not use purple, or a different colour per category.

## Light theme
| Token | Value |
|---|---|
| `background` | `#F5F7F3` |
| `surface` | `#FFFFFF` |
| `surfaceMuted` | `#ECF0E9` |
| `textPrimary` | `#1D2620` (14.4:1) |
| `textSecondary` | `#5F6A61` (5.2:1; the old `#96938C` was 2.8:1 and failed AA) |
| `border` | `#DFE5DC` |
| `onAccentStrong` | `#FFFFFF` |
| `attention` / `attentionSoft` | `#9A5A0E` / `#F6EAD6` |
| `danger` | `#A83A30` |

## Dark theme
| Token | Value |
|---|---|
| `background` | `#0D110E` |
| `surface` | `#161B17` |
| `surfaceMuted` | `#1D231E` |
| `textPrimary` | `#E4EAE4` |
| `textSecondary` | `#9AA59C` (7.5:1) |
| `border` | `#283029` |
| `onAccentStrong` | `#0F1E10` (dark text on the light-green button) |
| `attention` / `attentionSoft` | `#E2A660` / `#33281A` |
| `danger` | `#EE8F86` |

## Color usage rules
- Backgrounds and large surfaces stay quiet.
- A component should not need more than one saturated colour to explain itself.
- Feature code uses `AnchorColor` tokens only; no hex values or system colours in views.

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

Do not use uppercase labels excessively.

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
Group with spacing and hairlines. A card (`anchorSurface`, or `AnchorNowCard`) is for the
one primary thing on a screen; lists of items are rows, not stacks of cards. At most one
inline notice shows at a time.

## Components
Defined in `Anchor/Theme/AnchorComponents.swift` and `AnchorChrome.swift`; previewed in the
debug-only `ComponentGallery` (Settings → Debug, or launch with `-anchor-gallery <0-3>`).

| Component | Use |
|---|---|
| `AnchorButtonStyle` `.anchorPrimary` / `.anchorSecondary` / `.anchorQuiet` | One primary per screen or card; secondary for supporting actions; quiet for inline text actions. All ≥44 pt. |
| `AnchorSectionHeader` | Section title with an optional quiet action. |
| `AnchorRow`, `AnchorCheckRow` | List rows on the page, separated by `AnchorHairline`. |
| `AnchorTimeBlockRow` | Timeline entry: time, rail (light green when current), title. Speaks Earlier / Now / Later. |
| `AnchorNowCard` | Today's single card: the current item, progress and its actions. |
| `AnchorNotice` | One-line undo, result, reminders-off or suggestion notice. |
| `AnchorEmptyState` | Title, one sentence, at most one action. |
| `StatusPill`, `anchorChoiceChip` | Compact status and selection. |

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
