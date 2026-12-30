# Safety and cleanup policy

The central purpose is freeing space while preserving user trust. Misclassification is expected; the engine must make it hard for mistakes to turn into data loss.

## Risk

- **Informational:** facts only; no cleanup recommendation.
- **Review:** possible disposable or regenerable content; show evidence, side effects and exact targets. The user must opt in.
- **High risk:** irreversible, uncertain ownership, costly regeneration, user content, tool-managed resources or elevated privileges. Default to blocked unless a specifically supported and authorized flow exists.
- **Protected:** never eligible through ordinary cleanup rules. Includes credential stores, system files, source code, repository metadata, uncommitted/untracked work, selected user exclusions, active data and application state needed for recovery.

Do not infer that age, name, extension or a directory called cache is sufficient evidence. Keep current project detection conservative and explicitly label missing evidence.

## Safety mechanics

- Scan regular user scopes without privilege escalation; show inaccessible entries and coverage. Never run the application as root.
- Check paths relative to trusted roots with descriptor-based OS operations. Evaluate openat2 on Linux for resolution restrictions, with a narrowly tested fallback or fail closed. Do not claim that opening a path solves every race on later unlink/rename. Revalidate target identity and use only actions whose mutation mechanism preserves the necessary invariants.
- Never follow symlink targets during cleanup or allow traversal outside roots. Block pseudo-filesystems, device files, FIFOs, sockets and unexpectedly mounted trees.
- Recheck protected paths after canonical resolution and before every action. Detect hard links/shared storage limitations; block ambiguous targets.
- Revalidate resource IDs, generation, metadata, mount identity, config digest and plan expiry. Do not silently add new candidates or substitute changed targets. Refuse/replan if validation fails.
- Separate plan, approval and execution. A caller cannot self-authorize by setting a flag, writing its own unsigned plan or changing policy within apply.
- Handle concurrent changes, permission errors, low disk space, interruption, crash and partial completion. Persist per-item results.
- Use filesystem-native Trash when supported, following freedesktop interoperability on Linux. If unavailable, do not silently downgrade to permanent removal. Do not overwrite restored files. Trash on the same volume retains allocation; recovery and immediate free-space goals can conflict. Emptying Trash is a separate irreversible action. No dishonest restore guarantees.
- Actual free-space delta is observed by volume before/after, with caveat that unrelated activity and shared extents can alter it. Estimates are not guarantees.
- No background automatic deletion in the initial release. Scheduling may run read-only scans. No shredding or secure-erase claims.

## Initial detector candidates

| Detector | Initial handling |
|---|---|
| Large/old files and downloads | Informational, user-selected explicit Trash only; age is not proof |
| Node dependencies / build outputs | Suggest after manifest, project-state, protection and activity checks; preserve lockfiles and local changes; generated output may be customized |
| Java Gradle/Maven, Cargo, C++ and Blood artifacts | Identify recognized paths and context; opt-in and explain rebuild/redownload; no blanket home-directory globs |
| Pacman package cache | Read-only candidate inventory; prefer official paccache preview and retention policy. Keep rollback versions; any elevated operation is separately authorized and narrowly scoped |
| Docker | Report docker system df where available; do not assume its estimates equal physical savings. No direct deletion of Docker internal data. No global prune, volume removal or stopped-container removal by default |
| Browser/application caches | Recognize supported version-specific paths; require app state checks; keep sessions, cookies, profiles, credentials and offline content; unsupported apps are informational |
| Logs/coredumps | Display ownership and size; preserve diagnostic and audit data. System journal management is out of initial scope |
| Duplicates | Verify equality and protect a keeper; do not mistake hard-linked paths for extra copies |
| AI model caches / agent artifacts | Inventory only initially; models may require costly downloads and chat histories may contain valuable work |

Use native manager APIs or narrowly scoped official commands where available. Do not implement package-manager or Docker storage modification by recursively deleting their internal files. Tool actions without a precise preview, stable identity, and defensible authorization model remain read-only.

## Adversarial QA

Test protected descendants, overlapping scope, symlinks and concurrent rename/swap, mount crossing, duplicate paths, hard links, sparse files, invalid UTF-8/newline names, permission denials, active process data, corrupt/stale plans, expired authorization, disk full, journal interruption and restore collisions. Use isolated fixtures only. Exercise every blocked path through GUI and CLI. Verify no cleanup candidate is executed during scans, previews or tests.
