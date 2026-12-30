# Bloodspace

A local-first Linux storage analyzer and safe cleanup manager written in Blood (`0.0.25`).

Understand where your disk space went, decide what can be reclaimed, and clean it without losing the things that matter.

**Status: complete Linux engine, CLI, and native Linear-inspired desktop GUI (`0.1.0`), verified with 149 unit/safety/headless-UI tests, ASan/UBSan, and 10-stage E2E integration suite.**

## Implemented capabilities

- **Linux-first descriptor-safe scanner (`src/platform/linux/`, `src/scan/`):**
  - Lossless non-UTF-8 traversal via `DirFd` + `getdents64` (`DirCursor`) and `openat2` (`RESOLVE_BENEATH | RESOLVE_NO_SYMLINKS | RESOLVE_NO_MAGICLINKS`, plus `RESOLVE_NO_XDEV` unless `--cross-mounts`).
  - Hard-link inode deduplication (attributed allocated space counted once per `(dev, ino)`), sparse file attribution (`logical_bytes` vs `st_blocks * 512`), mount/pseudo-FS filtering, cancellation, and explicit coverage/partial reporting.
  - Verified byte-for-byte parity against GNU `du` on synthetic hard-link + sparse fixtures.
- **Exact duplicate detection (`src/scan/duplicates.blood`):**
  - Staged size → partial BLAKE3 → full streaming BLAKE3 → byte-for-byte verification, separating hard-link aliases from true copies and always protecting an explicit keeper.
- **Persistent SQLite index & separate durable recovery store (`src/index/`):**
  - Rebuildable scan index in `$XDG_CACHE_HOME/bloodspace/index.db` (WAL, forward-only migrations, interrupted scan recovery, cycle-safe aggregation, paginated `top`/`find`, snapshot `growth` deltas, `inotify` invalidation hints via `pkg/watch`).
  - Separate durable state in `$XDG_STATE_HOME/bloodspace/state.db` (`synchronous=FULL`, 0700 dirs) for immutable plans, revocable authorizations, and operation journals.
- **Versioned TOML configuration (`src/config/`):**
  - Strict schema v1 validation (`pkg/toml`) rejecting unknown fields with line/col diagnostics, comment-preserving atomic edits, deterministic SHA-256 config fingerprinting, and bounded `~` expansion (no shell interpolation).
- **Evidence-based detectors, hard protections, planner & safe executor (`src/detect/`, `src/plan/`, `src/cleanup/`):**
  - Independent, non-overridable hard protections (system paths, `.ssh`, `.gnupg`, credentials, `.git`, lockfiles, source files, user protected roots & descendants, and pure-Blood `pkg/git` dirty-repository protection).
  - Nine read-only detectors (`large_old_files`, `node_dependencies`, `build_artifacts`, `pacman_cache`, `docker_storage`, `browser_app_caches`, `logs_coredumps`, `duplicates`, `ai_model_caches`).
  - Immutable SHA-256 digest-sealed cleanup plans reporting `estimated_immediate_reclaim_bytes` separately from `estimated_trashed_bytes`.
  - Scoped HMAC-SHA256 authorization bound to `(plan_id, plan_digest, config_digest, expires_at)` — no `--yes` or `--force` self-authorization bypass.
  - Descriptor-relative revalidation before execution, Freedesktop Trash moves via `renameat2(RENAME_NOREPLACE)` (never silently downgrading to permanent delete), collision-safe `undo`, crash recovery reconciliation, and root-user refusal (`euid == 0`).
- **Native Linear-inspired desktop GUI (`src/gui/`, `docs/UI_DESIGN_SYSTEM.md`):**
  - Built in Blood `pkg/ui` + `ui.app` + `ui.tokens` + `motion` with custom geometric vector icons (`icons.blood`), `Ctrl+K` command bar & `?` shortcut sheet (`palette.blood`), squarified treemap + Miller columns + collapsible detail inspector, dense Cleanup review with typed 4-character plan-ID authorization for irreversible plans, protected-keeper Duplicates, History & Restore, progressive Settings, Dark & Light themes, EN & ES localization, and live window action wiring.
- **Scriptable CLI (`src/cli/`, `src/app/`):**
  - Full v1 JSON (`schema_version: 1`) and NDJSON output with stdout/stderr separation, exit codes (`0, 1, 2, 3, 4, 5, 130`), EN/ES localization catalog (`src/i18n/`), embedded `docs` / `docs agents`, `doctor`, and `bash`/`zsh`/`fish` completions.

## Quick start (Linux)

### Prerequisites

- Blood `0.0.25` (pinned in [toolchain.json](toolchain.json) and [package.blood](package.blood))
- `clang` >= 19 and `ld.lld`
- Linux kernel headers (`openat2.h`, `statvfs.h`, `statfs.h`)

### Build, test, and install

```sh
./scripts/dev.sh doctor     # verify pinned Blood 0.0.25, Clang, LLD, and headers
./scripts/dev.sh check      # blood check --all-errors
./scripts/dev.sh test       # blood test (dev + --release)
./scripts/dev.sh sanitize   # blood test (--asan + --ubsan)
./scripts/dev.sh build      # release binary -> build/bloodspace
./scripts/dev.sh e2e        # 10-stage isolated E2E suite (incl. GNU du parity)
./scripts/dev.sh bench      # reproducible 10k-entry benchmark vs GNU du
./install.sh                # atomic user-local install to ~/.local/bin/bloodspace (no sudo)
```

### CLI commands

```sh
bloodspace scan --root "$HOME/Projects" --json
bloodspace status --json
bloodspace top --limit 20 --json
bloodspace find --min-size 100MB --json
bloodspace duplicates --root "$HOME/Pictures" --json
bloodspace growth --since 7d --json
bloodspace rules list --json
bloodspace rules explain old_node_modules --json
bloodspace config validate --json
bloodspace config show
bloodspace plan --profile conservative --target 20GB --json
bloodspace plan inspect PLAN_ID --json
bloodspace authorize PLAN_ID          # interactive TTY approval bound to plan digest
bloodspace apply PLAN_ID --json       # refuses headless/unauthorized plans (exit 5)
bloodspace history --json
bloodspace undo OPERATION_ID --json
bloodspace docs agents
bloodspace doctor --json
bloodspace completions bash
bloodspace gui
```

## Measured baseline (2026-12-30)

Single-machine measurement on Arch Linux (`7.3.11-arch1-2`, Intel Core Ultra 9 288V, `blood 0.0.25`, `du` 9.12, warm `tmpfs` cache, 10,000 synthetic entries: 1,000 dirs + 9,000 files, 3 measured runs, isolated XDG state):

| Workload | Median | Entries/s | Peak RSS | Index DB |
|---|---:|---:|---:|---:|
| `bloodspace scan --root <fixture> --json` (descriptor-safe walk + SQLite WAL index) | 170.15 ms | 58,772 | 29.3 MiB | 6.0 MB |
| `du -sb <fixture>` (in-memory stat sum only, no persistence) | 12.16 ms | 822,229 | 21.0 MiB | n/a |

Microbenchmarks (`blood bench --samples 3`, `-O3`): `format_bytes` 18.90 ns/iter, `escape_path_bytes` 21.40 ns/iter, `parse_byte_size` 28.08 ns/iter, `sha256_hex` 69.60 ns/iter (2.2 MiB peak RSS).

## Honest Linux & Blood `0.0.25` limitations

- **Native GUI window rendering:** `pkg/ui` headless layout/interaction tests run everywhere, while opening a live Linux window requires `wgpu-native` v29 headers and library (see [scripts/blood-cc-wgpu.sh](scripts/blood-cc-wgpu.sh)). On Linux, `pkg/ui` also lacks screen-reader support, Wayland IME, and horizontal scrolling.
- **Trash on cross-volume targets:** Same-volume Freedesktop Trash does not immediately free disk space until Trash is emptied separately. Cross-device Trash moves fail closed rather than silently falling back to permanent deletion.
- **Concurrent writers:** Descriptor pinning and pre-move revalidation narrow race windows, but Linux rename/unlink cannot atomically guard against an adversarial same-user concurrent writer.
- **Platform scope:** Linux x86_64 only for now; TUI and macOS/Windows ports are future milestones.

## Documentation

- [Design](docs/DESIGN.md): product experience, visual language, interaction and motion.
- [UI Design System](docs/UI_DESIGN_SYSTEM.md): Linear-inspired spatial grid, luminance ladder, icons, and component anatomy.
- [Architecture](docs/ARCHITECTURE.md): engine boundaries, filesystem handling and persistence.
- [CLI and configuration](docs/CLI.md): command contract, exit codes, and TOML schema.
- [Safety and detectors](docs/SAFETY.md): cleanup policies, risk model, and adversarial QA.
- [Roadmap](docs/ROADMAP.md): milestones and benchmark methodology.
- [Research](docs/RESEARCH.md): references and engineering decisions.
- [Working on the project](AGENTS.md): non-negotiable engineering and safety rules.

Licensed under the [MIT License](LICENSE).
