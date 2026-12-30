# Research and decisions

Initial research checked 2026-12-30. External docs are references, not copied implementation specifications. Recheck versioned behavior during development.

## Product landscape

| Reference | What to learn | Bloodspace direction |
|---|---|---|
| [Hex](https://github.com/anomalyco/hex), [product site](https://anoma.ly/hex/), [changelog](https://anoma.ly/hex/changelog) | Focused desktop app, local-first operation, consistent visual vocabulary, native CLI/agent interactions | Original storage app design, no cloned interface |
| [ncdu](https://dev.yorhel.nl/ncdu) | Terminal disk navigation, parallel scan, large-tree exports | Benchmark equivalent scans; add history, evidence and plans |
| [gdu](https://github.com/dundee/gdu) | Parallel disk inspection, SSD-oriented scanning | Measure storage-specific concurrency |
| [Filelight](https://apps.kde.org/filelight/) | Intuitive hierarchical graphical storage exploration | Original linked treemap/list and details |
| [Czkawka](https://github.com/qarmin/czkawka) | Shared scanning core, duplicate and other file detectors, CLI/GUI | Reuse architecture principle, not source; make verification and keeper policy explicit |
| [BleachBit](https://docs.bleachbit.org/), [CleanerML](https://docs.bleachbit.org/cml/cleanerml/), [preview workflow](https://docs.bleachbit.org/doc/general-usage/) | Configurable cleaners and preview before deletion | Declarative rules, immutable plans and audited execution |
| [Bloodshell](https://github.com/NachoOsella/bloodshell) | Prior experience with Blood, native rendering, configuration and reproducible benchmarks | Consider small reusable components after review; no shell dependency |

The combination of storage inventory, temporal analysis, explainable recommendations, a conventional native GUI, and agent-friendly plan/approval CLI is the product hypothesis. None of these individual capabilities is novel by itself.

## Blood

- [Official repository](https://github.com/anomalyco/blood) and [releases](https://github.com/anomalyco/blood/releases): pre-alpha, breaking changes expected. Pin an actual tested release during the feasibility milestone.
- [Official package catalogue](https://github.com/anomalyco/blood/blob/dev/pkg/README.md): candidate native UI, TUI, GPU, motion and system packages. The dev branch is not a guarantee that a released toolchain includes the same API.
- [Native UI guide](https://github.com/anomalyco/blood/blob/dev/pkg/ui/README.md): validate desktop integrations on Linux; some desktop capabilities are unsupported in the documented Linux adapter. Test the required APIs before promising them.
- [Blood project instructions](https://github.com/anomalyco/blood/blob/dev/AGENTS.md): follow official compiler and package guidance appropriate to the pinned version.

## Correctness and OS references

- [GNU du manual](https://www.gnu.org/software/coreutils/manual/html_node/du-invocation.html): distinguish apparent size from device usage and account for hard links consistently.
- [Linux openat2(2)](https://man7.org/linux/man-pages/man2/openat2.2.html): descriptor-relative resolution restrictions and mount/symlink handling. It is one component of safe path handling, not a complete deletion authorization system.
- [Linux inotify(7)](https://man7.org/linux/man-pages/man7/inotify.7.html): nonrecursive directory watching, event overflow and the need to rebuild cache assumptions after lost events.
- [Freedesktop Trash specification](https://wiki.freedesktop.org/Specifications/trash-spec/): interoperable Trash and recovery metadata; same-volume Trash does not immediately free allocation.
- [SQLite WAL](https://www.sqlite.org/wal.html): candidate local database concurrency model, limitations, and checkpointing. Validate Blood binding and deployment approach.
- [Arch paccache](https://man.archlinux.org/man/paccache.8): preview and retention; default keeps three versions. Prefer policy-aware manager actions.
- [Docker disk usage](https://docs.docker.com/reference/cli/docker/system/df/) and [prune](https://docs.docker.com/reference/cli/docker/system/prune/): cleanup has broad and potentially irreversible effects; named/anonymous volumes and stopped containers require particular care.
- Project naming: named **Bloodspace** (`bloodspace`), matching the Blood ecosystem naming convention (`bloodshell`, `blood-top`) with no conflict against standard Linux CLI tools.

## Open decisions

- Exact Blood release, native UI/text stack and Linux integration feasibility.
- Database and watch implementation based on measured tests, not assumptions.
- Rule format and independent authorization mechanism, before any destructive command is implemented.
- Original visual theme and icon design after prototype review.
- Repository name (`NachoOsella/bloodspace`), public visibility, and MIT license have been approved by the maintainer. Future platform priorities remain Linux-first.
