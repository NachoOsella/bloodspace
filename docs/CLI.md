# CLI and configuration

This document is a proposed v1 contract, not an implemented command reference.

## Commands

| Command | Behavior |
|---|---|
| scan --root PATH | Scan selected roots, update index, report completeness |
| status | Volumes, scan state, index age and coverage |
| top --limit N | Largest directories/files under selected scope |
| find | Filter by scope, size, type, age or detector |
| duplicates | Find exact duplicate candidates; never delete |
| growth --since DURATION | Compare retained snapshots |
| rules list / explain ID | List rules, match logic and provenance |
| config show / validate / edit | Inspect and explicitly edit configuration |
| plan --profile NAME --target SIZE | Generate a candidate plan without modifying targets |
| plan inspect ID | Inspect exact proposed items and consequences |
| apply ID | Apply authorized, unexpired plan or refuse |
| history / undo ID | Inspect operations or restore supported items |
| docs / docs agents / doctor | Embedded usage and diagnostics |
| gui / tui | Launch corresponding interface, when available |

Common arguments: --root, --json, --quiet, --limit, --cursor, --config, --help, --version. Inputs accept explicit byte units; document decimal GB vs binary GiB. JSON uses integer bytes, UTC timestamps, versioned schema, explicit nulls for unknown measurements and stable machine-readable codes. Human output can use localized units and colors. Never rely on colors alone. JSON stdout contains only the designated payload; diagnostics go to stderr. Large results use pagination or opt-in versioned NDJSON; normal JSON output is one complete object. Support shell completions.

Exit codes proposal: 0 success, 1 operational failure, 2 invalid input/config, 3 partial result, 4 stale or blocked plan, 5 authorization required, 130 interrupted. Document per command exceptions and never return success for a failed cleanup.

Illustrative read-only result:

```json
{
  "schema_version": 1,
  "command": "plan",
  "status": "ready",
  "plan_id": "p_example",
  "snapshot_id": "s_example",
  "estimated_immediate_reclaim_bytes": 0,
  "estimated_trashed_bytes": 104857600,
  "requires_authorization": true,
  "items": [
    {
      "id": "i_example",
      "detector": "old_build_artifacts",
      "risk": "review",
      "action": "trash",
      "reason_code": "regenerable_artifact_candidate",
      "reason": "Build output in an inactive project; review required."
    }
  ]
}
```

Inspect returns precise target identities and effects. Apply verifies that plan ID, digest, expiry, configuration fingerprint and targets still match. Headless operation without an independently authorized plan returns authorization_required rather than assuming that noninteractive mode is consent. Define and test the authorization transport before enabling headless execution; no universal --force flag. Any reusable approval is scoped, revocable, constrained by engine policy and not granted by an agent to itself.

## Configuration

A versioned TOML schema is proposed; verify the pinned Blood parser or use a documented alternative. The GUI edits the same configuration via the service layer. Changes are atomic and validated before activation. Built-in defaults < user profiles < explicit scope and filters; hard protections are evaluated independently and cannot be overridden by ordinary command flags or rules. Unknown fields are rejected or explicitly handled by versioned migration, never silently interpreted as permission.

```toml
schema_version = 1

[scan]
roots = ["~/Projects", "~/Downloads"]
cross_mounts = false
follow_symlinks = false
max_workers = 4

[history]
retention_days = 90

[protected]
paths = ["~/.ssh", "~/Documents", "~/Projects/active"]

[profiles.conservative]
allowed_actions = ["trash"]
max_risk = "review"

[[rules]]
id = "old_node_modules"
detector = "node_dependencies"
roots = ["~/Projects"]
project_inactive_days = 30
enabled = true
action = "suggest"
```

This is an example, not a safe universal cleaning policy. Activity is heuristic evidence, not proof that a project is abandoned. The default rule only suggests; it does not delete. Path expansion is explicit and limited, glob matching has documented semantics, environment and shell interpolation are not arbitrary execution. Config validation must explain invalid values with location and reason.

## Agent workflow

1. Read docs agents and doctor; inspect capabilities.
2. Scan only user-authorized roots and query structured results.
3. Generate a plan for the user’s requested objective.
4. Show scope, exclusions, risk, recoverable vs irreversible actions and expected actual space savings.
5. Obtain explicit approval through a trusted channel.
6. Apply the exact authorized plan, or return stale/blocked status and ask for renewed approval after review.
7. Read operation outcome, report actual observed savings separately, and explain restore availability.

No integration with T3 Code, Codex, Claude Code or Antigravity is required. A well-documented CLI is the integration. MCP may be considered later with exactly the same permissions and safety boundaries.
