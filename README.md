# Bloodspace

A local-first storage analyzer and intelligent cleanup manager written in Blood.

Understand where your disk space went, decide what can be reclaimed, and clean it without losing the things that matter.

**Status: design stage.** No working scanner, installer, or cleanup commands exist yet. Command examples in this repository describe the intended interface.

## What we want to build

- A native desktop GUI for everyday users. Clean, responsive, beautiful, and easy to understand.
- A scriptable CLI for developers, automation and coding agents, with stable machine-readable output.
- One shared engine for scanning, storage accounting, recommendations, cleanup plans and history.
- Configurable rules that recognize application caches, package caches, regenerable build artifacts, duplicates and old downloads.
- A clear distinction between estimated reclaimable space, recoverable files in Trash, and space actually freed.
- Local operation without accounts, telemetry, cloud processing or a required background daemon.

The GUI is a first-class product, not a wrapper over terminal output. The CLI must be independently useful. A TUI is planned after the common engine and core interfaces are stable.

## Early use cases

A regular user can open the application, scan their home directory or another selected volume, explore what takes up space, review suggestions in plain language and choose what to clean.

A developer can identify large inactive projects, dependencies, builds and caches while retaining source files, worktrees, lockfiles, local changes and configuration.

A coding agent can inspect a disk, explain a proposed cleanup, generate a plan and request authorization to apply that exact plan. It must never silently turn a scan into a destructive operation.

## Proposed CLI

The CLI binary is `bloodspace`.

```sh
bloodspace scan --root "$HOME"
bloodspace status --json
bloodspace top --limit 20 --json
bloodspace find --min-size 1GB
bloodspace duplicates --root "$HOME/Pictures"
bloodspace growth --since 7d
bloodspace rules list
bloodspace config validate
bloodspace plan --profile conservative --target 20GB --json
bloodspace plan inspect PLAN_ID --json
bloodspace apply PLAN_ID
bloodspace undo OPERATION_ID
bloodspace gui
```

Read-only commands may update the local index, but never mutate scanned files. Applying a cleanup requires a separate, explicitly authorized, revalidated plan. Undo is available only for actions that actually support restoration.

## Documentation

- [Design](docs/DESIGN.md): product experience, visual language, interaction and motion.
- [Architecture](docs/ARCHITECTURE.md): engine boundaries, filesystem handling and persistence.
- [CLI and configuration](docs/CLI.md): proposed commands and agent-facing contract.
- [Safety and detectors](docs/SAFETY.md): cleanup policies, risk and supported integrations.
- [Roadmap](docs/ROADMAP.md): milestones, acceptance tests and benchmarks.
- [Research](docs/RESEARCH.md): references and engineering decisions.
- [Working on the project](AGENTS.md): rules for humans and coding agents.

## Platform and technology

Linux first, especially Arch Linux. Blood is the primary implementation language. Evaluate its official UI, motion, filesystem, watch, data-format and database packages against a pinned compiler release before depending on them. Keep OS-specific operations behind narrow, tested adapters. Windows and macOS are future ports, not initial release promises.

Blood is pre-alpha; pin the toolchain, validate capabilities and expect breaking changes. Do not claim performance advantages until reproducible measurements exist.

Licensed under the [MIT License](LICENSE).
