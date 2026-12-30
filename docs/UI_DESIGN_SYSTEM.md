# Bloodspace UI design system

The desktop GUI in `src/gui/` follows this document. Product principles live in [DESIGN.md](DESIGN.md) and cleanup rules in [SAFETY.md](SAFETY.md); this file covers how the interface is built. Values are defined once, in `src/gui/theme.blood`. If the two disagree, fix one of them.

## Principles

1. One thing per screen asks for attention. Navigation, headers and metadata stay quieter than the content.
2. Structure is felt before it is seen. Group with space first, then a change of surface, then a hairline. Never put a card inside a card.
3. Measured and estimated bytes never look alike. Estimates carry a leading `~`, the word "Estimated" where a label exists, and a hatched fill in the capacity bar. They are never added to free space.
4. Color is the second signal. Every risk has an icon and a word as well.
5. A refusal explains itself where it happens: on the locked row, beside the disabled button, or in the stale plan.

## Spatial grid

`4, 8, 12, 16, 20, 24, 32, 48`. A half step of `2` separates two lines that form one label.

| Region | Size |
| --- | --- |
| Navigation rail | 216 wide |
| Compact top bar, window at most 1120 wide | 48 high |
| Workspace header | 44 high |
| Banner | 36 high |
| Inspector | 300 wide; docked when wide, a sheet when compact |
| Gap between pane and window edge | 8 |
| Navigation, file and column rows; buttons and fields | 28 high |
| Column headings and group bars | 32 high |
| Rows that carry a decision | 40 high |

Outer gutters are larger than the gaps inside them. A selectable row bleeds past the text column by its own inset, so its label still lines up with the heading above.

## Surface ladder

In the dark theme, a lighter surface is closer to the reader. In the light theme, elevation comes from white plus a hairline.

| Token | Dark | Light | Use |
| --- | --- | --- | --- |
| `bg_base` | `#0B0C0E` | `#F4F5F7` | Window |
| `bg_rail` | `#0D0E11` | `#F8F9FA` | Navigation |
| `bg_pane` | `#101114` | `#FFFFFF` | Workspace |
| `bg_well` | `#14161A` | `#F8F9FA` | Group bars |
| `bg_float` | `#16181D` | `#FFFFFF` | Command bar, sheets, selection bar |
| `bg_hover` | `#1A1D24` | `#F1F3F5` | Hover |
| `bg_selected` | `#1F232C` | `#E8ECF2` | Selection |
| `line_subtle` | `#1E1F22` | `#ECEDEE` | Dividers |
| `line` | `#2A2B2E` | `#DDDFE1` | Borders |
| `line_strong` | `#3B3C3F` | `#C6C9CE` | Keycaps, control edges |

Hairlines are opaque. The renderer blends in linear light, so a 6% white line would come out much brighter than the same value in CSS. The scrim is the only translucent token.

## Ink and color

| Token | Dark | Light | Use |
| --- | --- | --- | --- |
| `text_primary` | `#ECEEF2` | `#111318` | Names, values, headings |
| `text_secondary` | `#9BA1AE` | `#4F5665` | Supporting text |
| `text_muted` | `#868C9A` | `#5F6675` | Column headings, hints |
| `faint` | `#666C7A` | `#8A91A0` | Chevrons and marks, never text |
| `accent` | `#6E7BF2` | `#5E6AD2` | Focus and selection marks |
| `accent_fill` | `#5E6AD2` | `#5E6AD2` | The one primary button |
| `warning` | `#D9A441` | `#8A5A00` | Estimates that need care, partial results |
| `danger` | `#E5484D` | `#D13238` | Permanent actions and errors, as marks |
| `danger_ink` | `#F2757A` | `#BE262B` | The same, as text |

Text targets 4.5:1 and meaningful marks target 3:1, following WCAG 1.4.3 and 1.4.11. `#666C7A` measures 3.59:1 on the pane, so it is kept for marks and text uses `#868C9A` (5.6:1 on the pane, 4.67:1 on a selected row).

Treemap tints have low chroma and similar lightness, so area does the comparing. A tile's color comes from a hash of its path. It is stable between scans and matches the 6-unit dot in the list, but with eight colors two neighbors can share one.

## Typography

| Style | Size | Weight | Use |
| --- | --- | --- | --- |
| Title | 24 | Semibold | One per screen |
| Heading | 14 | Semibold | Sections |
| Prose | 14, line height 20 | Regular | Sentences |
| Strong | 13 | Medium | Row names, buttons |
| Body | 13 | Regular | Rows |
| Caption | 12 | Regular | Column headings, metadata |
| Mono | 12 | Regular | Paths, IDs, digests, commands |

DESIGN.md suggests 14 to 16 for body text as a starting point. Dense rows use 13 so a full folder and its columns fit at 1024 wide; anything written as a sentence uses 14.

Numbers are right-aligned under a right-aligned heading and request tabular digits.

## Corner radii

An outer radius equals the inner radius plus the padding between them.

| Radius | Use | Relation |
| --- | --- | --- |
| 4 | Keycaps, checkboxes, bars, tiles | |
| 6 | Rows, buttons, fields | |
| 10 | Workspace pane, selection bar | 6 + 4 |
| 12 | Command bar and sheets | 6 + 6 |

## Icons

`src/gui/icons.blood` holds 39 original icons.

- A 16-unit square with a 2-unit safe margin.
- One 1.5-unit round-capped stroke and one ink. Below 14 units the stroke stops shrinking at 1.25.
- The icon box is fixed and centered on the row, next to a label trimmed to cap height.
- Most icons need two to six strokes. Rounded frames cost eight before any detail, so the tests allow 16. The canvas limit is 256, and tests fail if any screen drops a stroke.

## Components

**List row.** `[8] dot [10] icon [8] name … metadata, value [8]`. The name takes the free width and truncates; numbers keep fixed columns. Hover and selection change the fill, never the geometry.

**Capacity bar.** Measured segments are solid. Estimated reclaimable space is hatched inside the used part, with its own legend entry.

**Explorer.** The map answers "what is big", the columns answer "where am I", and both share one selection. The columns are parent, current folder and preview. Zooming out reselects the folder just left. Items too small to draw are gathered into "Other", which can be opened. Long folders are virtualized.

**Inspector.** Full path with Copy, both size measures, why they differ, metadata, protection and related cleanup candidates.

**Cleanup.** Rows are grouped by reason. Evidence opens inline. Locked rows show their reason. The selection bar sits below the list, so it never covers the row under the keyboard cursor, and keeps "Estimated moved to Trash" apart from "Estimated immediate free space".

**Plan review.** Permanent items come first under a red hairline. Trash items follow, with the note that Trash on the same disk frees nothing yet. Excluded items come last. A plan with anything permanent is authorized only by typing the last four characters of its ID. A fully restorable plan also offers a checkbox. Either way, authorization belongs to one plan digest and is spent once.

**Outcome.** The observed capacity change has its own label and is never merged with the estimates. Each item reports what happened to it.

**Duplicates.** The keeper is a radio choice, so a group always keeps one copy. Groups that were not compared byte by byte offer no removal.

**Command bar.** One shortcut opens and closes it. Matching covers synonyms, and each result shows its own shortcut.

## Keyboard

| Key | Action |
| --- | --- |
| `1` to `6` | Screens |
| `Ctrl K` | Command bar |
| `?` | Shortcut sheet |
| `S`, `M` | Scan, switch size measure |
| `Up`, `Down`, `Page Up`, `Page Down` | Move through a list |
| `Right` or `Enter`, `Left` or `Backspace` | Open folder, go up |
| `/`, `I` | Filter folder, toggle inspector |
| `X` | Select cleanup candidate |
| `Ctrl Enter` | Apply an authorized plan |
| `Esc` | Close the top layer |

## Motion

Springs have no bounce: 0.12 s for hover and selection, 0.20 s for panels, 0.28 s for moving through folders. Motion only explains a change of state or place. With reduced motion every change is immediate, and an idle window requests no frames.

## Limits of the pinned release (Blood 0.0.25, Linux)

- Tabular digits are honored on Android only, so columns depend on right alignment.
- Estimates use `~` and arrows are drawn as icons, because the default Linux fonts lacked `≈` and arrow glyphs.
- With Noto Sans, a missing semibold face falls back to bold.
- There is no system appearance query on Linux. "System" follows a value the host supplies.
- Layout, contrast and canvas checks run on the headless shell. The live GPU window is not covered.

## Sources

- Linear: [2024 redesign](https://linear.app/now/how-we-redesigned-the-linear-ui) and [latest refresh](https://linear.app/now/behind-the-latest-design-refresh), for quiet navigation, alignment and restrained structure.
- Icon grids: [Lucide](https://lucide.dev/contribute/icons/design-principles) and [Tabler](https://docs.tabler.io/icons/design-guide).
- Contrast: [WCAG 2.2, non-text contrast](https://www.w3.org/WAI/WCAG22/Understanding/non-text-contrast.html).
- Tables: [A List Apart](https://alistapart.com/article/web-typography-tables/) and [Matt Ström](https://matthewstrom.com/writing/tables).
- Command bar: [Superhuman](https://blog.superhuman.com/how-to-build-a-remarkable-command-palette/).
