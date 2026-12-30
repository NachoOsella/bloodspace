# Architecture

## Boundaries

Proposed layout (not implemented):

```text
src/
  core/          # domain models, storage accounting, query service
  scan/          # traversal, worker scheduling, cancellation
  index/         # persistence, snapshots, invalidation, migration
  detect/        # evidence-based detectors, rule evaluation
  plan/          # candidate selection, risk, immutable plans
  cleanup/       # revalidation, authorization, journal, execution
  platform/
    linux/       # mount/stat/path/trash integration
  cli/           # argument parsing, human and JSON presentation
  gui/           # state, components, rendering, interactions
  tui/           # later
tests/
  fixtures/
  integration/
bench/
docs/
```

GUI and CLI call the same typed application services. No frontend parses another frontend's rendered output. One process may host all services initially; a daemon is optional later, not a dependency. Separate read-only operations from execution APIs by type.

## Filesystem scanner

Use bounded worker queues and cancellation. SSD/NVMe parallelism is useful but rotational media may need lower concurrency. Measure rather than assume a thread count. Stream batched progress and commit index batches; avoid per-file UI or database updates. Cap open descriptors, memory, hash workers and IO budget. Respect explicitly selected roots, skip special files and do not follow directory symlinks by default. Exclude pseudo-filesystems and other mounts unless explicitly requested. Deduplicate overlapping roots and handle bind mounts.

Inventory entries include a stable internal ID, parent ID, raw path representation, display path, mount/device identity, inode where available, type, logical size, allocated size where supported, link count, modification/change timestamps, scan generation, and error/coverage state. Unix filenames need not be UTF-8: preserve raw bytes through operations, with lossless escaped display/export where needed.

Use filesystem capacity for volume totals and separately sum file allocation for attributed usage. Hard links must not multiply physical attribution; deleting one name may reclaim zero. Sparse files, shared extents, compression, snapshots, quotas, reserved blocks, metadata, deleted-but-open files and inaccessible paths can make sums differ from actual free space. Do not pretend generic stat data can identify unique shared physical extents. Report unknown/estimated values and coverage.

## Index and history

A local database is the initial candidate; evaluate Blood database packages and SQLite-compatible binding against the pinned toolchain. Prefer SQLite if measured and supported. Store local state following XDG conventions, with restricted permissions; config in XDG_CONFIG_HOME, cache/index in XDG_CACHE_HOME if rebuildable, and durable history/plans/journal in XDG_STATE_HOME. Do not confuse disposable state with recovery metadata.

Use schema migrations, explicit generations, prepared statements and transactional batched writes. Evaluate WAL for concurrent readers and a coordinated writer; keep DB local, checkpoint it, and bound size. State changes must be atomic where possible; filesystem operations plus journal need explicit reconciliation, not assumed transactionality. Support resuming or safely discarding interrupted scans, and distinguish incomplete snapshots. Aggregate with cycle-safe parent relations. Paginate large query results and index common filters.

Watch only active scopes when configured. Linux inotify is non-recursive and may lose events on overflow. Treat events as invalidation hints, not authoritative history. Reconcile moved directories, watcher exhaustion, unobserved intervals, mount changes and overflow by rescanning appropriate scopes. Offer manual refresh. No permanent watcher required for basic functionality. Retain snapshots by age and storage budget.

## Duplicate detection

Group regular files by logical size, optionally by a cheap partial fingerprint, then full content digest. Before any destructive suggestion, confirm equivalence with a byte-for-byte comparison or a documented equivalent guarantee and revalidate identity. Separate aliases of one inode from actual copies; choose a keeper explicitly or under a reviewed retention rule. Do not auto-delete similar images or files that only share a name. Rate-limit reads and make hashing opt-in or scope-limited. Avoid reading file contents during ordinary inventory.

## Detectors and rules

Detectors return structured evidence, candidate scope, tool ownership, estimated bytes, freshness, risk, dependencies, limitations and a proposed action kind. They never mutate targets. Rules filter and classify these candidates using a versioned declarative schema. Unknown or unsupported detectors fail closed. No arbitrary shell execution in rule definitions.

## Plan and execution

The planner resolves conflicts, protections, overlap and dependencies, compares estimates and builds immutable versioned plans. The executor is a separate component with a narrow allowlist of action types. Read docs/SAFETY.md. Revalidation checks root/mount identity, object identity, metadata, changes since scan, effective config and environment; tool-managed actions verify their resource scope. Use descriptor-relative traversal and safe OS facilities, not unchecked string paths. When an action cannot be performed safely under concurrent mutation, block it rather than claim race-free behavior.

Persist an operation journal with planned, executing, moved/deleted, skipped, failed and reconciled states. Recovery checks actual filesystem state and never reruns destructive actions blindly. Do not claim batch atomicity across filesystem changes. Serialize competing cleanup operations. An apply may leave a partial outcome; expose each item and keep enough metadata for supported recovery.

## GUI performance

Native Blood UI and motion packages are candidates; verify Linux backend, text rendering, keyboard, accessibility, virtualized lists, rendering and compositor compatibility. Look at Bloodshell's rendering experience, but this app must not depend on its shell or Lua runtime. Only extract reusable pieces if interfaces and licenses fit. Use the smallest adequate native binding when official packages cannot provide an essential OS operation.

Scan workers publish coalesced immutable view data. UI never blocks on IO, hashing or database scans. Use virtualization, incremental layout and stable identities. Do not introduce a permanent animation loop or an embedded browser just to render basic controls. Benchmark before promising CPU/RAM gains.
