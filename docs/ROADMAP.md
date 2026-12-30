# Roadmap

Milestones are ordered by dependency, not dates. Keep GUI and CLI as first-class deliverables; build a real read-only GUI early so visual quality is not postponed.

| Milestone | Deliverables | Exit criteria |
|---|---|---|
| 0. Feasibility | Pinned Blood toolchain, minimal native window and CLI, file metadata/scan spike, DB and config spike | Document actual package/API availability and Linux constraints; reproducible commands |
| 1. Inventory | Bounded scanner, cancellation, storage accounting, fixture suite, read-only CLI and overview/explorer GUI | Correct sizes and coverage vs reference fixtures; responsive GUI and actual progress |
| 2. Index | Snapshot generations, persistent queries, history, incremental invalidation, virtualized list and treemap | Reconciliation tests after missed events; bounded index and memory; usable on large fixture |
| 3. Suggestions | Versioned rules, initial detectors, evidence, protections, read-only plan and CLI JSON | Stable documented schema; preview is nondestructive; false-positive review |
| 4. Cleanup | Explicit authorizations, exact plan revalidation, Trash, operation journal, recovery, confirmation GUI | Adversarial tests pass and independent safety review; actual freed vs trashed displayed |
| 5. Product polish | Settings editor, duplicate comparison, history, themes, animations, localization, packaging | Screenshot and motion review; full keyboard and reduced-motion checks |
| 6. Extensions | Selected tool-managed actions, optional TUI, platform adapters | Each integration has its own tested policy; no false platform claims |

Do not implement destructive actions in milestone 1. Use temporary fixtures, then test with copies that are known disposable.

## Benchmarks

Compare to ncdu, gdu and GNU du for equivalent directory scope, size semantics, mount options, exclusions and cache state. Never compare a metadata-only scan with a duplicate-content scan. Use repeated runs and publish machine, filesystem, tool versions, arguments, fixture shape, warm/cold definitions, median and spread, not just the fastest run. Do not drop OS caches or run privileged commands on a real user's system for benchmarks.

Initial workload matrix:
- 10k, 100k and 1M synthetic entries with varying depth and fan-out.
- Sparse files, hard links, symlinks, denied reads, concurrent changes.
- NVMe and HDD where available; disclose environments not tested.
- No-op rescan and controlled 1% changed entries.
- Duplicate hashing on a bounded data set.
- GUI scroll, resize, treemap zoom, theme change and cancellation while scanning.
- Apply/restore only inside disposable fixtures, including injected failure.

Record scan wall time, entries/s, CPU time, peak RSS, index bytes, IO bytes where available, time to first meaningful result, cancellation latency, incremental update time, idle CPU/GPU, p95 frame time, startup and peak VRAM where measurable. Establish baseline before setting claims; aim for steady 60 Hz interaction (16.7 ms frame budget), and validate at 120 Hz where feasible. No “faster than X” claims without comparable measurements.

Ready for an initial public release only after reproducible build/install, safety tests, honest limitations, documented backup/recovery behavior, representative real screenshots and a license decision.
