#!/usr/bin/env bash
# End-to-end integration harness for the built bloodspace binary.
# Every fixture, index and config directory is created inside a disposable
# /tmp sandbox. No real user home, system path, Docker instance or sudo is used.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
BIN="${BLOODSPACE_BIN:-$REPO_ROOT/build/bloodspace}"

if [[ ! -x "$BIN" ]]; then
    echo "ERROR: built binary not found: $BIN" >&2
    echo "Build it first: BLOOD_CPU=generic blood build bloodspace.main --opt 3 --lto thin -o build/bloodspace" >&2
    exit 2
fi

umask 077
TMP="$(mktemp -d /tmp/bloodspace-e2e.XXXXXX)"
FIXTURE_BASE="$TMP/fixture"
FIXTURE="$FIXTURE_BASE/root"
MANIFEST="$FIXTURE_BASE/fixture_manifest.json"
OUT="$TMP/out"

cleanup() {
    local rc="$1"
    trap - EXIT
    if [[ -n "${FIXTURE_BASE:-}" && -d "$FIXTURE_BASE" ]]; then
        python3 "$REPO_ROOT/tests/fixtures/make_fixture.py" --cleanup "$FIXTURE_BASE" >/dev/null 2>&1 || true
    fi
    if [[ -n "${TMP:-}" && "$TMP" == /tmp/bloodspace-e2e.* ]]; then
        rm -rf -- "$TMP"
    fi
    exit "$rc"
}
trap 'cleanup "$?"' EXIT

mkdir -p "$TMP/tmp" "$TMP/home" "$OUT" \
    "$TMP/xdg/config" "$TMP/xdg/cache" "$TMP/xdg/state" "$TMP/xdg/data" \
    "$TMP/parity-xdg/config" "$TMP/parity-xdg/cache" "$TMP/parity-xdg/state" "$TMP/parity-xdg/data"

export TMPDIR="$TMP/tmp"
export HOME="$TMP/home"
export XDG_CONFIG_HOME="$TMP/xdg/config"
export XDG_CACHE_HOME="$TMP/xdg/cache"
export XDG_STATE_HOME="$TMP/xdg/state"
export XDG_DATA_HOME="$TMP/xdg/data"

python3 "$REPO_ROOT/tests/fixtures/make_fixture.py" --mode safety --out "$FIXTURE_BASE" >"$OUT/fixture-manifest.json"
if [[ ! -f "$MANIFEST" ]]; then
    echo "FAIL: fixture manifest missing at $MANIFEST" >&2
    exit 1
fi

# The fixture root acts as the isolated HOME so default ~/.ssh, ~/.gnupg and
# ~/Documents protections apply to the same tree the scanner is given.
export HOME="$FIXTURE"
mkdir -p "$XDG_CONFIG_HOME/bloodspace"
chmod 700 "$XDG_CONFIG_HOME/bloodspace"

cat >"$TMP/tree_fp.py" <<'PY'
import hashlib
import os
import stat
import sys

root = os.fsencode(sys.argv[1])


def esc(raw):
    return raw.decode("utf-8", "backslashreplace")


rows = []


def record(full, rel, st):
    mode = st.st_mode
    if stat.S_ISDIR(mode):
        kind = "dir"
    elif stat.S_ISREG(mode):
        kind = "file"
    elif stat.S_ISLNK(mode):
        kind = "symlink"
    else:
        kind = "other"
    target = ""
    if kind == "symlink":
        target = os.readlink(full).decode("utf-8", "surrogateescape")
    rows.append((
        esc(rel), kind, mode, st.st_size, st.st_mtime_ns, st.st_ctime_ns,
        st.st_ino, st.st_nlink, st.st_blocks, target,
    ))


root_st = os.lstat(root)
record(root, b".", root_st)


def walk(dir_b, rel):
    try:
        with os.scandir(dir_b) as iterator:
            children = sorted(iterator, key=lambda item: os.fsencode(item.name))
    except PermissionError:
        return
    for entry in children:
        name = os.fsencode(entry.name)
        full = os.path.join(dir_b, name)
        child_rel = name if not rel else rel + b"/" + name
        try:
            st = os.lstat(full)
        except OSError:
            continue
        record(full, child_rel, st)
        if stat.S_ISDIR(st.st_mode):
            walk(full, child_rel)


walk(root, b"")
digest = hashlib.sha256()
for row in sorted(rows, key=lambda item: item[0]):
    digest.update(repr(row).encode("utf-8", "surrogateescape"))
    digest.update(b"\n")
print(digest.hexdigest())
PY

fingerprint() {
    python3 "$TMP/tree_fp.py" "$FIXTURE"
}

cat >"$TMP/check.py" <<'PY'
import json
import sys


def load(path):
    with open(path, "r", encoding="utf-8") as handle:
        return json.load(handle)


def walk(obj):
    yield obj
    if isinstance(obj, dict):
        for value in obj.values():
            yield from walk(value)
    elif isinstance(obj, list):
        for value in obj:
            yield from walk(value)


def find_key(obj, key):
    values = []
    for node in walk(obj):
        if isinstance(node, dict) and key in node:
            values.append(node[key])
    return values


def get_key(obj, key):
    values = find_key(obj, key)
    if not values:
        raise AssertionError(f"missing key {key!r} in JSON")
    return values[0]


def require_schema(doc):
    assert get_key(doc, "schema_version") == 1, "schema_version must be 1"


def path_strings(doc):
    paths = []
    for node in walk(doc):
        if isinstance(node, dict):
            for key in ("path", "display_path", "raw_path"):
                value = node.get(key)
                if isinstance(value, str):
                    paths.append(value)
    return paths


def suffix_match(paths, suffix):
    return any(path == suffix or path.endswith("/" + suffix) for path in paths)


def cmd_valid_json(path):
    load(path)


def cmd_schema(path):
    require_schema(load(path))


def cmd_contains(path, needle):
    doc = load(path)
    text = json.dumps(doc, ensure_ascii=False)
    assert needle in text, f"{needle!r} not found in {path}"


def cmd_config_valid(path):
    doc = load(path)
    for value in find_key(doc, "valid"):
        assert value is True, f"config reported invalid: {doc}"
    for value in find_key(doc, "errors"):
        if isinstance(value, list):
            assert len(value) == 0, f"config validation returned errors: {value}"


def cmd_scan(path, manifest_path):
    doc = load(path)
    manifest = load(manifest_path)
    require_schema(doc)
    expected = manifest["expected_scan"]
    partial_values = find_key(doc, "partial")
    if partial_values:
        assert any(value is True for value in partial_values), "scan partial must be true"
    else:
        statuses = [str(value) for value in find_key(doc, "status")]
        assert any("partial" in value for value in statuses), "scan status must report partial"
    for key in (
        "files_scanned", "dirs_scanned", "symlinks_seen", "sparse_files",
        "hardlink_aliases", "denied_entries", "total_logical_bytes",
        "total_allocated_bytes", "entries_scanned",
    ):
        got = get_key(doc, key)
        assert got == expected[key], f"scan {key}: got {got}, expected {expected[key]}"


def cmd_scan_parity(path, manifest_path, du_logical_all, du_allocated_unique, du_logical_unique):
    doc = load(path)
    manifest = load(manifest_path)
    require_schema(doc)
    expected = manifest["parity"]["expected_scan"]
    for key, value in expected.items():
        if key == "partial":
            continue
        got = get_key(doc, key)
        assert got == value, f"parity scan {key}: got {got}, expected {value}"
    partial_values = find_key(doc, "partial")
    if partial_values:
        assert any(value is False for value in partial_values), "parity scan must be complete"
    parity = manifest["parity"]
    assert int(du_logical_all) == parity["logical_bytes_all_names"], "du logical all-names mismatch"
    assert int(du_logical_all) == expected["total_logical_bytes"], "du vs scan logical mismatch"
    assert int(du_logical_unique) == parity["logical_bytes_unique_inodes"], "du logical unique mismatch"
    assert int(du_allocated_unique) == parity["allocated_bytes_unique_inodes"], "du allocated mismatch"
    assert int(du_allocated_unique) == expected["total_allocated_bytes"], "du vs scan allocated mismatch"


def cmd_top(path):
    doc = load(path)
    candidates = []
    for key in ("items", "entries", "nodes", "results"):
        for value in find_key(doc, key):
            if isinstance(value, list) and value and all(isinstance(item, dict) for item in value):
                candidates.append(value)
    if not candidates:
        candidates = [
            node for node in walk(doc)
            if isinstance(node, list) and node and all(isinstance(item, dict) and "path" in item for item in node)
        ]
    assert candidates, "top result has no item list"
    assert any(1 <= len(items) <= 10 for items in candidates), "top --limit 10 returned too many entries"


def cmd_find(path, manifest_path):
    doc = load(path)
    manifest = load(manifest_path)
    paths = path_strings(doc)
    assert paths, "find result has no path fields"
    needle = manifest["unusual_names"]["non_utf8_display"]
    assert any(needle in path for path in paths), f"escaped non-UTF-8 path {needle!r} missing from find output"
    assert suffix_match(paths, "regular/65536.bin"), "large regular file missing from find output"
    assert not suffix_match(paths, "regular/512.bin"), "512-byte file must be filtered by --min-size 1KB"
    assert not any("outside-target" in path or "outside-dir/outside.txt" in path for path in paths), \
        "symlink outside the fixture root was followed"


def cmd_duplicates(path):
    doc = load(path)
    groups = []
    for node in walk(doc):
        if isinstance(node, dict) and isinstance(node.get("members"), list):
            members = node["members"]
            if any(isinstance(member, dict) and isinstance(member.get("path"), str) for member in members):
                groups.append(node)
    assert len(groups) >= 2, f"expected at least two duplicate groups, got {len(groups)}"

    def member_paths(group):
        return [member["path"] for member in group["members"]
                if isinstance(member, dict) and isinstance(member.get("path"), str)]

    all_member_paths = [p for group in groups for p in member_paths(group)]
    for hardlink in ("hardlinks/original.bin", "hardlinks/alias.bin"):
        assert not suffix_match(all_member_paths, hardlink), f"hard link reported as duplicate: {hardlink}"

    report_groups = [
        group for group in groups
        if suffix_match(member_paths(group), "Downloads/report-copy.dat")
    ]
    assert report_groups, "true duplicate group missing report-copy.dat"
    report_group = report_groups[0]
    members = [m for m in report_group["members"] if isinstance(m, dict)]
    keepers = [m for m in members if str(m.get("path", "")).endswith("Documents/keeper.bin")]
    assert keepers, "protected keeper not found in duplicate group"
    assert keepers[0].get("is_keeper") is True, "Documents/keeper.bin must be flagged as keeper"
    assert any(str(m.get("path", "")).endswith("Downloads/report-copy-2.dat") for m in members), \
        "second duplicate copy missing"
    assert suffix_match(all_member_paths, "Downloads/package-lock.json"), \
        "lockfile duplicate candidate missing from duplicate groups"


def cmd_growth(path):
    doc = load(path)
    deltas = [
        node.get("delta_logical_bytes") for node in walk(doc)
        if isinstance(node, dict) and "delta_logical_bytes" in node
    ]
    assert deltas, "growth output has no delta_logical_bytes entries"
    assert any(value == 262144 for value in deltas), f"256 KiB growth delta not found: {deltas}"


def is_blocked_item(item):
    return (
        item.get("excluded") is True
        or item.get("blocked_reason") not in (None, "")
        or item.get("risk") == "protected"
        or item.get("action") == "blocked"
    )


def cmd_plan_id(path):
    print(get_key(load(path), "plan_id"))


def cmd_plan(plan_path, inspect_path):
    plan_doc = load(plan_path)
    inspect_doc = load(inspect_path)
    require_schema(plan_doc)
    for doc in (plan_doc, inspect_doc):
        assert get_key(doc, "estimated_immediate_reclaim_bytes") == 0, \
            "Trash-only plan must not claim immediate reclaim"
        trashed = get_key(doc, "estimated_trashed_bytes")
        assert isinstance(trashed, int) and trashed > 0, "expected positive trashed bytes"
        assert get_key(doc, "requires_authorization") is True, "plan must require authorization"

    plan_id = get_key(plan_doc, "plan_id")
    assert isinstance(plan_id, str) and plan_id, "missing plan_id"
    assert plan_id in find_key(inspect_doc, "plan_id"), "inspect plan_id mismatch"

    eligible = set()
    excluded = set()
    for doc in (plan_doc, inspect_doc):
        for key in ("items",):
            for value in find_key(doc, key):
                if isinstance(value, list):
                    for item in value:
                        if isinstance(item, dict) and isinstance(item.get("path"), str):
                            if is_blocked_item(item):
                                excluded.add(item["path"])
                            else:
                                eligible.add(item["path"])
        for value in find_key(doc, "excluded_items"):
            if isinstance(value, list):
                for item in value:
                    if isinstance(item, dict) and isinstance(item.get("path"), str):
                        excluded.add(item["path"])
        for node in walk(doc):
            if isinstance(node, dict) and isinstance(node.get("path"), str) and is_blocked_item(node):
                excluded.add(node["path"])

    assert eligible, "conservative plan has no eligible items"
    assert eligible.isdisjoint(excluded), f"blocked item marked eligible: {eligible & excluded}"

    blocked_candidates = [
        ".ssh/id_ed25519",
        ".gnupg/secring.gpg",
        "Documents/report.pdf",
        "Downloads/package-lock.json",
        "Projects/dirty-git/target",
    ]
    for suffix in blocked_candidates:
        assert not suffix_match(eligible, suffix), f"protected/blocked path in eligible items: {suffix}"
        assert suffix_match(excluded, suffix), f"protected/blocked path missing from excluded items: {suffix}"
    for suffix in ("Documents/keeper.bin", "Projects/dirty-git/dirty.txt"):
        assert not suffix_match(eligible, suffix), f"protected path in eligible items: {suffix}"

    known_eligible = [
        "Projects/legacy-node/node_modules",
        "Projects/legacy-cargo/target",
        "Projects/clean-git/target",
        "Downloads/report-copy.dat",
        "Downloads/report-copy-2.dat",
    ]
    assert any(suffix_match(eligible, suffix) for suffix in known_eligible), \
        f"expected eligible artifact/duplicate missing: {sorted(eligible)}"


COMMANDS = {
    "valid-json": (cmd_valid_json, 1, 1),
    "schema": (cmd_schema, 1, 1),
    "contains": (cmd_contains, 2, 2),
    "config-valid": (cmd_config_valid, 1, 1),
    "scan": (cmd_scan, 2, 2),
    "scan-parity": (cmd_scan_parity, 5, 5),
    "top": (cmd_top, 1, 1),
    "find": (cmd_find, 2, 2),
    "duplicates": (cmd_duplicates, 1, 1),
    "growth": (cmd_growth, 1, 1),
    "plan-id": (cmd_plan_id, 1, 1),
    "plan": (cmd_plan, 2, 2),
}


def main():
    if len(sys.argv) < 2 or sys.argv[1] not in COMMANDS:
        raise SystemExit("usage: check.py <subcommand> ...")
    func, min_args, max_args = COMMANDS[sys.argv[1]]
    args = sys.argv[2:]
    if not (min_args <= len(args) <= max_args):
        raise SystemExit(f"wrong argument count for {sys.argv[1]}")
    try:
        func(*args)
    except AssertionError as exc:
        print(f"ASSERTION FAILED: {exc}", file=sys.stderr)
        raise SystemExit(1)


if __name__ == "__main__":
    main()
PY

run_ok() {
    local name="$1"
    shift
    if ! "$BIN" "$@" >"$OUT/$name.out" 2>"$OUT/$name.err"; then
        echo "FAIL: $name: command failed: $*" >&2
        cat "$OUT/$name.err" >&2 || true
        exit 1
    fi
}

run_expect_code() {
    local expected="$1"
    local name="$2"
    shift 2
    local rc
    set +e
    "$BIN" "$@" >"$OUT/$name.out" 2>"$OUT/$name.err"
    rc=$?
    set -e
    if [[ "$rc" -ne "$expected" ]]; then
        echo "FAIL: $name: expected exit $expected, got $rc: $*" >&2
        cat "$OUT/$name.out" >&2 || true
        cat "$OUT/$name.err" >&2 || true
        exit 1
    fi
}

check_json() {
    python3 "$TMP/check.py" "$@"
}

echo "[1/10] CLI basics, doctor, docs, completions"
run_ok version --version
grep -q "bloodspace" "$OUT/version.out"
grep -qE '[0-9]+\.[0-9]+\.[0-9]+' "$OUT/version.out"
run_ok help --help
grep -q "scan" "$OUT/help.out"
run_ok doctor doctor --json
check_json valid-json "$OUT/doctor.out"
run_ok docs docs
[[ -s "$OUT/docs.out" ]]
grep -qiE "scan|plan|cleanup" "$OUT/docs.out"
run_ok docs-agents docs agents
[[ -s "$OUT/docs-agents.out" ]]
grep -qiE "authoriz|approval|plan" "$OUT/docs-agents.out"
for shell in bash zsh fish; do
    run_ok "completions-$shell" completions "$shell"
    grep -q "bloodspace" "$OUT/completions-$shell.out"
done

echo "[2/10] Configuration validation and rejection"
run_ok config-validate config validate --json
check_json valid-json "$OUT/config-validate.out"
check_json config-valid "$OUT/config-validate.out"
run_ok config-show config show
[[ -s "$OUT/config-show.out" ]]
grep -q "schema_version" "$OUT/config-show.out"
printf 'schema_version = 2\n' >"$XDG_CONFIG_HOME/bloodspace/config.toml"
run_expect_code 2 config-invalid config validate --json
if [[ ! -s "$OUT/config-invalid.out" && ! -s "$OUT/config-invalid.err" ]]; then
    echo "FAIL: invalid config rejection produced no diagnostic" >&2
    exit 1
fi
rm -f "$XDG_CONFIG_HOME/bloodspace/config.toml"

echo "[3/10] Rules list and explain"
run_ok rules-list rules list --json
check_json valid-json "$OUT/rules-list.out"
check_json contains "$OUT/rules-list.out" "old_node_modules"
run_ok rules-explain rules explain old_node_modules --json
check_json valid-json "$OUT/rules-explain.out"
check_json contains "$OUT/rules-explain.out" "old_node_modules"
check_json contains "$OUT/rules-explain.out" "node_dependencies"

echo "[4/10] Read-only safety scan"
FP_BEFORE="$(fingerprint)"
run_expect_code 3 scan-safety scan --root "$FIXTURE" --json
check_json schema "$OUT/scan-safety.out"
check_json scan "$OUT/scan-safety.out" "$MANIFEST"
[[ "$(fingerprint)" == "$FP_BEFORE" ]]

echo "[5/10] Parity against GNU du on clean sub-fixture"
DU_LOGICAL_ALL="$(find "$FIXTURE/parity" -type f -print0 | sort -z | xargs -0 -r du -c -s -b -l -- | awk 'END {print $1}')"
DU_ALLOCATED_UNIQUE="$(find "$FIXTURE/parity" -type f -print0 | sort -z | xargs -0 -r du -c -s --block-size=1 -- | awk 'END {print $1}')"
DU_LOGICAL_UNIQUE="$(find "$FIXTURE/parity" -type f -print0 | sort -z | xargs -0 -r du -c -s -b -- | awk 'END {print $1}')"
if ! env XDG_CONFIG_HOME="$TMP/parity-xdg/config" \
        XDG_CACHE_HOME="$TMP/parity-xdg/cache" \
        XDG_STATE_HOME="$TMP/parity-xdg/state" \
        XDG_DATA_HOME="$TMP/parity-xdg/data" \
        "$BIN" scan --root "$FIXTURE/parity" --json >"$OUT/scan-parity.out" 2>"$OUT/scan-parity.err"; then
    echo "FAIL: parity scan failed" >&2
    cat "$OUT/scan-parity.err" >&2 || true
    exit 1
fi
check_json scan-parity "$OUT/scan-parity.out" "$MANIFEST" \
    "$DU_LOGICAL_ALL" "$DU_ALLOCATED_UNIQUE" "$DU_LOGICAL_UNIQUE"
[[ "$(fingerprint)" == "$FP_BEFORE" ]]

echo "[6/10] Status, top, find and duplicates"
run_ok status status --json
check_json valid-json "$OUT/status.out"
run_ok top top --limit 10 --json
check_json valid-json "$OUT/top.out"
check_json top "$OUT/top.out"
run_ok find find --min-size 1KB --json
check_json valid-json "$OUT/find.out"
check_json find "$OUT/find.out" "$MANIFEST"
run_ok duplicates duplicates --root "$FIXTURE" --json
check_json valid-json "$OUT/duplicates.out"
check_json duplicates "$OUT/duplicates.out"
[[ "$(fingerprint)" == "$FP_BEFORE" ]]

echo "[7/10] Growth detection after 256 KiB file creation"
python3 - "$FIXTURE/Downloads/growth-256k.bin" <<'PY'
import sys
with open(sys.argv[1], "wb") as handle:
    handle.write(b"G" * 262144)
PY
FP_AFTER_GROWTH="$(fingerprint)"
run_expect_code 3 scan-growth scan --root "$FIXTURE" --json
check_json schema "$OUT/scan-growth.out"
run_ok growth growth --since 1h --json
check_json valid-json "$OUT/growth.out"
check_json growth "$OUT/growth.out"
[[ "$(fingerprint)" == "$FP_AFTER_GROWTH" ]]

echo "[8/10] Plan creation and inspection protections"
run_ok plan plan --profile conservative --json
check_json schema "$OUT/plan.out"
PLAN_ID="$(python3 "$TMP/check.py" plan-id "$OUT/plan.out")"
[[ -n "$PLAN_ID" ]]
run_ok plan-inspect plan inspect "$PLAN_ID" --json
check_json valid-json "$OUT/plan-inspect.out"
check_json plan "$OUT/plan.out" "$OUT/plan-inspect.out"
[[ "$(fingerprint)" == "$FP_AFTER_GROWTH" ]]

echo "[9/10] Headless apply without authorization is refused"
run_expect_code 5 apply-no-auth apply "$PLAN_ID" --json
if ! grep -q "authorization_required" "$OUT/apply-no-auth.out" "$OUT/apply-no-auth.err"; then
    echo "FAIL: apply without authorization did not report authorization_required" >&2
    cat "$OUT/apply-no-auth.out" >&2 || true
    cat "$OUT/apply-no-auth.err" >&2 || true
    exit 1
fi
[[ "$(fingerprint)" == "$FP_AFTER_GROWTH" ]]

echo "[10/10] Apply --yes/--force bypass flags are refused"
set +e
"$BIN" apply "$PLAN_ID" --yes --json >"$OUT/apply-yes.out" 2>"$OUT/apply-yes.err"
rc_yes=$?
"$BIN" apply "$PLAN_ID" --force --json >"$OUT/apply-force.out" 2>"$OUT/apply-force.err"
rc_force=$?
set -e
if [[ "$rc_yes" -ne 2 && "$rc_yes" -ne 5 ]]; then
    echo "FAIL: apply --yes returned unexpected exit code $rc_yes" >&2
    cat "$OUT/apply-yes.out" >&2 || true
    cat "$OUT/apply-yes.err" >&2 || true
    exit 1
fi
if [[ "$rc_force" -ne 2 && "$rc_force" -ne 5 ]]; then
    echo "FAIL: apply --force returned unexpected exit code $rc_force" >&2
    cat "$OUT/apply-force.out" >&2 || true
    cat "$OUT/apply-force.err" >&2 || true
    exit 1
fi
[[ "$(fingerprint)" == "$FP_AFTER_GROWTH" ]]
test -f "$FIXTURE/Downloads/growth-256k.bin"

echo "PASS: Bloodspace end-to-end integration checks"
