# Working on Bloodspace

Bloodspace is a Linux-first storage analyzer and cleanup manager. The engine is in Blood. The desktop GUI and CLI are both primary interfaces; TUI comes later.

## Read before changing code

- README.md
- docs/DESIGN.md
- docs/ARCHITECTURE.md
- docs/CLI.md
- docs/SAFETY.md
- docs/ROADMAP.md
- docs/RESEARCH.md
- The official Blood documentation, skills and APIs for the pinned release. Never invent Blood syntax or package interfaces.

## Non-negotiable rules

1. Scans, searches, duplicate detection, rules preview and plan creation are read-only with respect to the scanned targets. Index writes are allowed only inside application state.
2. Cleanup requires a validated, explicitly authorized plan; scan and execution are never combined implicitly. A rule or --yes flag cannot bypass hard policy.
3. Never test destructive operations on a real home directory, system installation, live Docker instance or user files. Use temporary fixtures and isolated environments. Do not run sudo or actual cleanup commands as part of tests.
4. Treat paths, index rows, config, filenames, process output and detector metadata as untrusted data. Never evaluate shell strings or follow symlinks blindly. Protect sensitive locations and fail closed on unknown or stale identity.
5. Preserve source code, git metadata, uncommitted changes, project configuration, lockfiles, credentials, personal documents and active resources. “Old” does not mean “unused”; “cache” does not mean “safe.”
6. Never promise undo for irreversible actions. Trash and quarantine may not free space on the same volume. Show actual and estimated values separately.
7. No telemetry, remote file uploads, root daemon or network dependency by default. Keep data local. Do not log sensitive path contents by default.
8. Do not claim a feature, benchmark or platform works without verification. Blood is pre-alpha; pin the compiler and dependencies and document version-specific gaps.

## Code and package ownership

Keep business rules in the core; do not duplicate them in GUI, TUI or CLI. Use narrow OS adapters and typed, bounded interfaces. Prefer native Blood packages where validated; document FFI rationale and test ownership and error boundaries. Avoid framework proliferation. Use English identifiers, UI strings and documentation; support localization through a message catalog.

Follow the target structure in docs/ARCHITECTURE.md, changing it only through a documented decision. Keep the public command contract and schema versions in docs/CLI.md. Design changes must preserve the principles in docs/DESIGN.md.

## Multi-agent workflow

- Assign a bounded task with an owner, dependency contract, fixtures and acceptance criteria.
- Parallelize disjoint modules; use separate branches or worktrees. Never modify another agent's uncommitted work or overwrite a shared branch.
- Agree on shared types and interfaces before independent changes. One owner merges shared contract changes and updates docs/tests.
- Small PRs, no unrelated refactors, no force-push and no direct push to main after bootstrap. The maintainer reviews changes.
- For destructive engine changes, require a separate safety review and adversarial fixture tests before exposing execution in any interface.
- Report exact changed files, decisions, tests run, failures or missing prerequisites, and measured performance when applicable.

## Verification

The project currently has no build scripts or implementation. Do not fabricate commands or passing tests. The first implementation milestone must add reproducible toolchain setup and documented build, check, test, fixtures, benchmark and demo commands. Run the relevant checks before committing; update them when interfaces change.

Use deterministic fixture trees with hard links, sparse files, unusual filenames, permissions, protected roots, nested mounts where feasible and symlink races. Compare against appropriate reference tools under equivalent semantics. Include cancellation, crash recovery, stale plans and index migration tests.

UI changes need screenshots or recordings and tests for error and partial states, reduced motion, keyboard navigation and large data sets. Retain benchmarks and fixtures as reproducible scripts; do not commit bulky videos, private disk contents, absolute personal paths or generated caches.

When blocked by a missing Blood capability, document the limitation, propose a tested fallback, and ask the maintainer before changing the language or architecture.
