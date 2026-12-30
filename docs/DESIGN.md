# Product and visual design

## Direction

Bloodspace should feel like a carefully designed native desktop app, not a sysadmin dashboard. Hex by Anomaly is a reference for restraint, coherent typography, focused settings and a high-quality desktop experience. Study its public product material for design principles, not for copying layouts, assets, icons, branding or proprietary visual details.

Our own visual identity is built around space: calm surfaces, clear proportions, a precise typographic scale and motion that makes disk changes understandable.

A conventional user should understand the next useful action in seconds. Developers and agents can access more detail without making the default view dense.

## Visual system

- Native desktop layout with a narrow navigation rail, generous main workspace, an optional inspector for selected items and a compact window header.
- Light and dark modes share the same semantic tokens. Respect system theme where supported. Start with neutral warm-gray or graphite surfaces and one restrained cool accent; distinguish warning and danger independently from selection.
- Use a consistent spacing scale (4, 8, 12, 16, 24, 32, 48 logical pixels). Avoid cards inside cards, gratuitous borders, oversized headings and decorative badges.
- Use system-appropriate text rendering, a readable UI typeface, 14–16 px body text as a starting point, tabular figures for sizes and monospace for paths or commands only.
- Keep the storage visualization central. Use a treemap with stable colors and nested hierarchy, not decorative charts that duplicate the same numbers.
- No background illustrations, gratuitous gradients, excessive blur, fake metrics, or marketing copy in the application. Depth may clarify layers, but must never harm contrast or GPU performance.
- Design at 1024×700, 1440×900, and 1920×1200, plus HiDPI. At narrow widths collapse navigation and move the inspector into a sheet.
- Provide an original icon set or use a consistently licensed set. No copied Hex assets.

## Primary screens

| Screen | Main purpose | Key interaction |
|---|---|---|
| Overview | Understand current storage and likely cleanup opportunities | Select a disk, scan, choose a recommendation |
| Explorer | Find large folders and files | Zoom treemap, breadcrumb, sort, filter, inspect path |
| Cleanup | Understand candidate actions and risks | Group by reason, expand evidence, select exclusions, review plan |
| Duplicates | Decide which exact duplicate copies to keep | Compare location, allocated size, metadata, verified equality; never choose the last copy |
| History | See where space changed between scans and cleanups | Compare snapshots, inspect operations, restore supported items |
| Settings | Configure the engine without editing files | Profiles, typed rule editor, protected paths, scan roots, index limits, accessibility |

The navigation must make the current scope obvious. The selected volume and snapshot age should remain visible when relevant.

### Overview

Show used, available and total space, plus estimated reclaimable space. Keep estimates visually distinct from measurements. Show a scan affordance and the last successful scan time, with partial or stale status when applicable. Put the most useful cleanup suggestions below: reason, estimated bytes, risk, and an explanation.

Empty state: explain that no scan has been run and offer a clear button to select a folder or scan the home directory. No dummy recommendations.

### Explorer

Use a treemap and sortable virtualized file list synchronized to the selected directory. Allow switching logical/allocated size and show files whose physical allocation is uncertain. Small regions aggregate into an inspectable “Other” node. Breadcrumbs retain context. Keyboard navigation works across rows and across treemap nodes; a list remains an accessible alternative.

A detail inspector shows path, filesystem, sizes, modification data, known classification, permissions, and related recommendations. A selected file is not automatically a cleanup candidate.

### Cleanup and duplicates

Show what will happen in ordinary language, including the distinction between Trash, permanent deletion and tool-managed cleanup. Display estimated immediately freed bytes separately from bytes moved to recoverable storage. Explain potential costs: rebuild time, redownload, lost offline cache or other effects. A blocked or uncertain item must show why.

Before execution, show the exact plan, affected paths or resource IDs, excluded items, action type, reversibility, expected recovery, and required authorization. Do not silently substitute a new plan if anything changes.

After execution, show per-item results and actual observed change in available capacity when measurable. Partial success is a distinct outcome. Never claim undo if it cannot restore original bytes. Never use cheerfulness to obscure an error or data-loss warning.

### Configuration

Offer expert controls with progressive disclosure. Rules have a human-readable description, explicit scope, risk, matching logic, exclusions, limits, validation result and a read-only match preview. The GUI imports or edits the same schema as CLI. Show the source of a rule (built-in, user or profile), and make invalid config errors actionable. Do not execute arbitrary shell commands as a rule feature.

## Motion

Motion is part of the product quality, not an effect applied to everything.

- Use short, interruptible transitions: hover/focus 100–150 ms; opening an inspector 180–240 ms; hierarchy transitions 220–320 ms, starting values to tune on hardware.
- A treemap zoom preserves the selected rectangle’s spatial relationship as it expands. On rescan, stable file identities preserve positions where possible; avoid shuffling everything during progressive updates.
- Animate measured counters toward real values, never invent progress. Use indeterminate progress when total work is unknown. Keep cancel available.
- Use a spring for small spatial transitions only if it remains readable, responsive and inexpensive. No overshoot on destructive confirmation or navigation that would imply undo.
- Batch scan updates; avoid relayout per filesystem event. Render only visible rows and minimize frame work. When idle, there should be no continuous animation or rendering loop.
- Respect reduced-motion settings. All state changes remain understandable with motion disabled. No animation may block scanning, cancellation, input or safety confirmation.
- Test transitions at 60 Hz and 120 Hz where hardware permits, with large data sets and while scanning.

## Accessibility and localization

Full keyboard navigation, visible focus, adequate contrast, accessible names, semantic status announcements, and text alternatives to charts. Do not encode risk or storage categories only by color. Use sentence-case labels; text must tolerate localization and long paths. English is the initial UI language; externalize strings from day one, with Spanish next. Never truncate the only representation of a critical path: provide full path in the inspector and copy action.

## Design acceptance

Before a GUI milestone is accepted, capture real screens in light/dark mode, narrow/wide windows, on empty, scanning, partial, error, stale-plan and success states. Record a short demo of scan, treemap zoom and cleanup review. Verify keyboard flow and reduced motion. Measure animation frame times rather than asserting that it feels fast. No destructive path should require the user to guess what will happen.
