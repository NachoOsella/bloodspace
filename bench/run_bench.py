#!/usr/bin/env python3
"""Reproducible Bloodspace benchmark runner against GNU du.

All fixtures, isolated XDG state directories and HOME directories live under a
fresh temporary directory in /tmp and are removed on exit. OS caches are not
dropped and no privileged commands are run. The report publishes measured
numbers with environment details; it makes no comparative claims.
"""

from __future__ import annotations

import argparse
import json
import os
import platform
import shutil
import statistics
import subprocess
import sys
import tempfile
import time
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
FIXTURE_SCRIPT = REPO_ROOT / "tests" / "fixtures" / "make_fixture.py"
DEFAULT_BINARY = REPO_ROOT / "build" / "bloodspace"
DEFAULT_ENTRIES = 10000
DEFAULT_RUNS = 5


def _read_text(path: str) -> str | None:
    try:
        with open(path, "r", encoding="utf-8", errors="replace") as handle:
            return handle.read()
    except OSError:
        return None


def _cpu_model() -> str:
    cpuinfo = _read_text("/proc/cpuinfo") or ""
    for line in cpuinfo.splitlines():
        if line.startswith("model name"):
            parts = line.split(":", 1)
            if len(parts) == 2:
                return parts[1].strip()
    return platform.processor() or platform.machine() or "unknown"


def _kernel_release() -> str:
    return platform.release() or "unknown"


def _fs_for(path: Path) -> tuple[str, str]:
    mounts = _read_text("/proc/mounts") or ""
    target = os.path.realpath(path)
    best_mount = ""
    best_type = "unknown"
    for line in mounts.splitlines():
        parts = line.split()
        if len(parts) < 3:
            continue
        mount_point = parts[1].replace("\\040", " ")
        if target == mount_point or target.startswith(mount_point.rstrip("/") + "/") or mount_point == "/":
            if len(mount_point) >= len(best_mount):
                best_mount = mount_point
                best_type = parts[2]
    return best_type, best_mount or "/"


def _tool_version(cmd: list[str]) -> str:
    try:
        proc = subprocess.run(
            cmd,
            env={**os.environ, "LC_ALL": "C"},
            capture_output=True,
            text=True,
            timeout=10,
            check=False,
        )
    except OSError:
        return "unavailable"
    text = (proc.stdout or proc.stderr).strip()
    if not text:
        return f"unavailable (exit {proc.returncode})"
    return text.splitlines()[0]


def _run_measured(cmd: list[str], env: dict[str, str], error_path: Path) -> tuple[float, int, str]:
    """Run a child and return (wall_seconds, peak_rss_bytes, stderr_tail)."""
    started = time.perf_counter()
    with open(error_path, "wb") as stderr_handle:
        proc = subprocess.Popen(
            cmd,
            env=env,
            stdin=subprocess.DEVNULL,
            stdout=subprocess.DEVNULL,
            stderr=stderr_handle,
        )
        _, status, usage = os.wait4(proc.pid, 0)
        returncode = os.waitstatus_to_exitcode(status)
        proc.returncode = returncode
    elapsed = time.perf_counter() - started
    if sys.platform.startswith("linux"):
        rss_bytes = int(usage.ru_maxrss) * 1024
    else:
        rss_bytes = int(usage.ru_maxrss)
    stderr_text = ""
    if returncode != 0:
        try:
            stderr_text = error_path.read_text(encoding="utf-8", errors="replace")[-2000:]
        except OSError:
            stderr_text = ""
        if not stderr_text:
            stderr_text = f"command exited with status {returncode}"
    return elapsed, rss_bytes, stderr_text


def _sqlite_bytes(paths: list[Path]) -> int:
    total = 0
    for base in paths:
        if not base.exists():
            continue
        for current, dirs, files in os.walk(base, followlinks=False):
            dirs.sort()
            for name in sorted(files):
                full = os.path.join(current, name)
                if os.path.islink(full):
                    continue
                lower = name.lower()
                recognized = lower.endswith((
                    ".db", ".sqlite", ".sqlite3", ".db-wal", ".db-shm",
                    ".sqlite-wal", ".sqlite-shm",
                ))
                if not recognized:
                    try:
                        with open(full, "rb") as handle:
                            recognized = handle.read(16) == b"SQLite format 3\x00"
                    except OSError:
                        recognized = False
                if recognized:
                    try:
                        total += os.path.getsize(full)
                    except OSError:
                        pass
    return total


def _make_env(root: Path, run_id: str) -> tuple[dict[str, str], Path, Path]:
    state_root = root / "state" / run_id
    home = state_root / "home"
    xdg_config = state_root / "config"
    xdg_cache = state_root / "cache"
    xdg_state = state_root / "state"
    xdg_data = state_root / "data"
    tmp_dir = state_root / "tmp"
    for directory in (home, xdg_config, xdg_cache, xdg_state, xdg_data, tmp_dir):
        directory.mkdir(parents=True, exist_ok=True)
        try:
            os.chmod(directory, 0o700)
        except OSError:
            pass
    env = os.environ.copy()
    env.update({
        "HOME": str(home),
        "XDG_CONFIG_HOME": str(xdg_config),
        "XDG_CACHE_HOME": str(xdg_cache),
        "XDG_STATE_HOME": str(xdg_state),
        "XDG_DATA_HOME": str(xdg_data),
        "TMPDIR": str(tmp_dir),
        "LC_ALL": "C",
    })
    return env, state_root, tmp_dir


def _summarize(samples: list[float], entries: int, rss_samples: list[int], db_samples: list[int]) -> dict[str, object]:
    median_s = statistics.median(samples)
    return {
        "samples_seconds": [round(value, 6) for value in samples],
        "median_seconds": round(median_s, 6),
        "min_seconds": round(min(samples), 6),
        "max_seconds": round(max(samples), 6),
        "spread_seconds": round(max(samples) - min(samples), 6),
        "median_entries_per_second": round(entries / median_s, 2) if median_s > 0 else None,
        "peak_rss_bytes_median": int(statistics.median(rss_samples)),
        "peak_rss_bytes_max": int(max(rss_samples)),
        "index_db_bytes_median": int(statistics.median(db_samples)),
    }


def _format_ms(seconds: float) -> str:
    return f"{seconds * 1000.0:.2f}"


def _markdown(report: dict[str, object]) -> str:
    env = report["environment"]
    fixture = report["fixture"]
    lines = []
    lines.append("# Bloodspace benchmark")
    lines.append("")
    lines.append(f"- Generated: {report['generated_at']}")
    lines.append(f"- Entries: {fixture['entries']} (directories: {fixture['directories']}, files: {fixture['files']}, max depth: {fixture['max_depth']})")
    lines.append(f"- Warmup runs: {report['warmup_runs']} (filesystem caches warmed; OS caches not dropped)")
    lines.append(f"- Measured runs: {report['runs']} (fresh isolated XDG state per trial)")
    lines.append(f"- CPU: {env['cpu_model']} ({env['cpu_count']} logical CPUs)")
    lines.append(f"- Kernel: {env['kernel']} ({env['arch']})")
    lines.append(f"- Filesystem: {env['fs_type']} mounted at {env['fs_mount']}")
    lines.append(f"- Blood: {env['blood_version']}")
    lines.append(f"- Bloodspace: {env['bloodspace_version']}")
    lines.append(f"- GNU du: {env['gnu_du_version']}")
    lines.append("")
    lines.append("## Full scan measurements")
    lines.append("")
    lines.append("| Tool | Arguments | Median (ms) | Min (ms) | Max (ms) | Spread (ms) | Entries/s | Peak RSS (KiB) | Index DB (bytes) |")
    lines.append("|---|---|---:|---:|---:|---:|---:|---:|---:|")
    for key in ("bloodspace_scan", "du_logical", "du_allocated"):
        result = report["results"][key]
        args = " ".join(result["arguments"])
        index_db = result.get("index_db_bytes_median")
        index_text = str(index_db) if index_db is not None else "n/a"
        lines.append(
            "| {tool} | {args} | {median} | {minv} | {maxv} | {spread} | {ips} | {rss} | {db} |".format(
                tool=result["tool"],
                args=args,
                median=_format_ms(result["median_seconds"]),
                minv=_format_ms(result["min_seconds"]),
                maxv=_format_ms(result["max_seconds"]),
                spread=_format_ms(result["spread_seconds"]),
                ips=f"{result['median_entries_per_second']:.0f}",
                rss=int(result["peak_rss_bytes_median"] // 1024),
                db=index_text,
            )
        )
    rescan = report["rescan"]
    lines.append("")
    lines.append("## Incremental rescan trials")
    lines.append("")
    lines.append("| Trial | Modified entries | Wall (ms) | Entries/s | Peak RSS (KiB) | Index DB (bytes) |")
    lines.append("|---|---:|---:|---:|---:|---:|")
    for key, label in (("noop", "no-op rescan"), ("modified_1pct", "1% modified rescan")):
        item = rescan[key]
        lines.append(
            "| {label} | {modified} | {ms} | {ips} | {rss} | {db} |".format(
                label=label,
                modified=item["modified_entries"],
                ms=_format_ms(item["seconds"]),
                ips=f"{item['entries_per_second']:.0f}",
                rss=int(item["peak_rss_bytes"] // 1024),
                db=item["index_db_bytes"],
            )
        )
    lines.append("")
    lines.append("Notes: timings are single-machine measurements on warm filesystem caches; no OS caches were dropped.")
    return "\n".join(lines) + "\n"


def _generate_fixture(base: Path, entries: int) -> dict[str, object]:
    proc = subprocess.run(
        [sys.executable, str(FIXTURE_SCRIPT), "--mode", "scale", "--entries", str(entries), "--out", str(base)],
        capture_output=True,
        text=True,
        check=False,
    )
    if proc.returncode != 0:
        raise RuntimeError(f"fixture generation failed: {proc.stderr.strip()}")
    manifest_path = base / "fixture_manifest.json"
    with open(manifest_path, "r", encoding="utf-8") as handle:
        return json.load(handle)


def _scan_command(binary: Path, fixture_root: Path) -> list[str]:
    return [str(binary), "scan", "--root", str(fixture_root), "--json"]


def _remove_tree(path: Path) -> None:
    if not path.exists():
        return
    for current, dirs, files in os.walk(path, topdown=True, followlinks=False):
        try:
            os.chmod(current, 0o700)
        except OSError:
            pass
        for name in dirs:
            full = os.path.join(current, name)
            if not os.path.islink(full):
                try:
                    os.chmod(full, 0o700)
                except OSError:
                    pass
        for name in files:
            full = os.path.join(current, name)
            if not os.path.islink(full):
                try:
                    os.chmod(full, 0o600)
                except OSError:
                    pass
    shutil.rmtree(path, ignore_errors=True)


def _run_scan_trial(
    binary: Path,
    fixture_root: Path,
    base: Path,
    run_id: str,
    error_path: Path,
) -> tuple[float, int, int]:
    env, state_root, _ = _make_env(base, run_id)
    cmd = _scan_command(binary, fixture_root)
    elapsed, rss, stderr_tail = _run_measured(cmd, env, error_path)
    if stderr_tail:
        raise RuntimeError(f"bloodspace scan failed: {stderr_tail}")
    db_bytes = _sqlite_bytes([
        state_root / "cache",
        state_root / "state",
        state_root / "data",
    ])
    _remove_tree(state_root)
    return elapsed, rss, db_bytes


def _run_du_trial(cmd: list[str], env: dict[str, str], error_path: Path) -> tuple[float, int]:
    elapsed, rss, stderr_tail = _run_measured(cmd, env, error_path)
    if stderr_tail:
        raise RuntimeError(f"du failed: {stderr_tail}")
    return elapsed, rss


def _modify_one_percent(fixture_root: Path) -> int:
    files: list[str] = []
    for current, dirs, names in os.walk(fixture_root, followlinks=False):
        dirs.sort()
        for name in sorted(names):
            full = os.path.join(current, name)
            if os.path.isfile(full) and not os.path.islink(full):
                files.append(full)
    files.sort()
    count = max(1, (len(files) + 99) // 100)
    selected = files[:count]
    for path in selected:
        try:
            with open(path, "r+b") as handle:
                first = handle.read(1)
                handle.seek(0)
                handle.write(bytes([first[0] ^ 0xFF]) if first else b"x")
        except OSError:
            pass
    return len(selected)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Reproducible Bloodspace benchmark runner")
    parser.add_argument("--entries", type=int, default=DEFAULT_ENTRIES,
                        help="synthetic entries to generate (default 10000; use 100000 for large runs)")
    parser.add_argument("--runs", type=int, default=DEFAULT_RUNS, help="measured trials per tool (default 5)")
    parser.add_argument("--warmup", type=int, default=1, help="discarded warmup trials (default 1)")
    parser.add_argument("--binary", default=os.environ.get("BLOODSPACE_BIN", str(DEFAULT_BINARY)),
                        help="path to built bloodspace binary")
    parser.add_argument("--json", action="store_true", help="emit JSON instead of Markdown")
    args = parser.parse_args(argv)

    if args.entries < 2:
        parser.error("--entries must be at least 2")
    if args.runs < 1:
        parser.error("--runs must be at least 1")
    if args.warmup < 0:
        parser.error("--warmup must be non-negative")
    if os.geteuid() == 0:
        print("error: refusing to run benchmarks as root", file=sys.stderr)
        return 2

    binary = Path(args.binary).resolve()
    if not binary.is_file() or not os.access(binary, os.X_OK):
        print(f"error: bloodspace binary not found or not executable: {binary}", file=sys.stderr)
        print("Build it first: BLOOD_CPU=generic blood build bloodspace.main --opt 3 --lto thin -o build/bloodspace", file=sys.stderr)
        return 2
    if not FIXTURE_SCRIPT.is_file():
        print(f"error: fixture generator missing: {FIXTURE_SCRIPT}", file=sys.stderr)
        return 2

    base = Path(tempfile.mkdtemp(prefix="bloodspace-bench-", dir="/tmp"))
    try:
        print(f"[bench] generating {args.entries}-entry fixture under {base}", file=sys.stderr)
        manifest = _generate_fixture(base, args.entries)
        fixture_root = base / "root"
        entries = int(manifest["entries_total"])

        du_path = shutil.which("du") or "/usr/bin/du"
        du_env = os.environ.copy()
        du_env["LC_ALL"] = "C"
        du_logical_cmd = [du_path, "-sb", str(fixture_root)]
        du_allocated_cmd = [du_path, "-s", "--block-size=1", str(fixture_root)]
        scan_cmd = _scan_command(binary, fixture_root)

        error_path = base / "child.stderr"
        bloodspace_samples: list[float] = []
        bloodspace_rss: list[int] = []
        bloodspace_db: list[int] = []
        du_logical_samples: list[float] = []
        du_logical_rss: list[int] = []
        du_allocated_samples: list[float] = []
        du_allocated_rss: list[int] = []

        for warm_index in range(args.warmup):
            print(f"[bench] warmup {warm_index + 1}/{args.warmup}", file=sys.stderr)
            _run_scan_trial(binary, fixture_root, base, f"warmup-{warm_index}", error_path)
            _run_du_trial(du_logical_cmd, du_env, error_path)
            _run_du_trial(du_allocated_cmd, du_env, error_path)

        for run_index in range(args.runs):
            print(f"[bench] measured run {run_index + 1}/{args.runs}", file=sys.stderr)
            elapsed, rss, db_bytes = _run_scan_trial(
                binary, fixture_root, base, f"run-{run_index}", error_path,
            )
            bloodspace_samples.append(elapsed)
            bloodspace_rss.append(rss)
            bloodspace_db.append(db_bytes)

            elapsed, rss = _run_du_trial(du_logical_cmd, du_env, error_path)
            du_logical_samples.append(elapsed)
            du_logical_rss.append(rss)

            elapsed, rss = _run_du_trial(du_allocated_cmd, du_env, error_path)
            du_allocated_samples.append(elapsed)
            du_allocated_rss.append(rss)

        print("[bench] incremental rescan trials", file=sys.stderr)
        rescan_env, rescan_root, _ = _make_env(base, "rescan")
        rescan_scan = _scan_command(binary, fixture_root)
        elapsed, rss, stderr_tail = _run_measured(rescan_scan, rescan_env, error_path)
        if stderr_tail:
            raise RuntimeError(f"baseline rescan scan failed: {stderr_tail}")
        elapsed_noop, rss_noop, stderr_tail = _run_measured(rescan_scan, rescan_env, error_path)
        if stderr_tail:
            raise RuntimeError(f"no-op rescan failed: {stderr_tail}")
        db_noop = _sqlite_bytes([rescan_root / "cache", rescan_root / "state", rescan_root / "data"])

        modified_count = _modify_one_percent(fixture_root)
        elapsed_modified, rss_modified, stderr_tail = _run_measured(rescan_scan, rescan_env, error_path)
        if stderr_tail:
            raise RuntimeError(f"1% modified rescan failed: {stderr_tail}")
        db_modified = _sqlite_bytes([rescan_root / "cache", rescan_root / "state", rescan_root / "data"])
        _remove_tree(rescan_root)

        fs_type, fs_mount = _fs_for(fixture_root)
        report: dict[str, object] = {
            "schema_version": 1,
            "generated_at": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
            "entries": entries,
            "runs": args.runs,
            "warmup_runs": args.warmup,
            "fixture": {
                "entries": entries,
                "directories": manifest["directories"],
                "files": manifest["files"],
                "max_depth": manifest["max_depth"],
                "total_logical_bytes": manifest["total_logical_bytes"],
            },
            "environment": {
                "cpu_model": _cpu_model(),
                "cpu_count": os.cpu_count() or 0,
                "kernel": _kernel_release(),
                "arch": platform.machine(),
                "fs_type": fs_type,
                "fs_mount": fs_mount,
                "blood_version": _tool_version(["blood", "--version"]),
                "bloodspace_version": _tool_version([str(binary), "--version"]),
                "gnu_du_version": _tool_version([du_path, "--version"]),
                "python_version": platform.python_version(),
            },
            "results": {
                "bloodspace_scan": {
                    "tool": "bloodspace",
                    "arguments": ["scan", "--root", "<fixture>", "--json"],
                    **_summarize(bloodspace_samples, entries, bloodspace_rss, bloodspace_db),
                },
                "du_logical": {
                    "tool": "GNU du",
                    "arguments": ["-sb", "<fixture>"],
                    **_summarize(du_logical_samples, entries, du_logical_rss, [0] * len(du_logical_samples)),
                },
                "du_allocated": {
                    "tool": "GNU du",
                    "arguments": ["-s", "--block-size=1", "<fixture>"],
                    **_summarize(du_allocated_samples, entries, du_allocated_rss, [0] * len(du_allocated_samples)),
                },
            },
            "rescan": {
                "noop": {
                    "modified_entries": 0,
                    "seconds": round(elapsed_noop, 6),
                    "entries_per_second": round(entries / elapsed_noop, 2) if elapsed_noop > 0 else None,
                    "peak_rss_bytes": rss_noop,
                    "index_db_bytes": db_noop,
                },
                "modified_1pct": {
                    "modified_entries": modified_count,
                    "seconds": round(elapsed_modified, 6),
                    "entries_per_second": round(entries / elapsed_modified, 2) if elapsed_modified > 0 else None,
                    "peak_rss_bytes": rss_modified,
                    "index_db_bytes": db_modified,
                },
            },
        }
        for key in ("du_logical", "du_allocated"):
            report["results"][key].pop("index_db_bytes_median", None)

        if args.json:
            sys.stdout.write(json.dumps(report, indent=2, sort_keys=True) + "\n")
        else:
            sys.stdout.write(_markdown(report))
        return 0
    except (RuntimeError, OSError, ValueError, subprocess.SubprocessError) as exc:
        print(f"error: {exc}", file=sys.stderr)
        return 1
    finally:
        cleanup = subprocess.run(
            [sys.executable, str(FIXTURE_SCRIPT), "--cleanup", str(base)],
            capture_output=True,
            text=True,
            check=False,
        )
        if cleanup.returncode != 0:
            _remove_tree(base)


if __name__ == "__main__":
    raise SystemExit(main())
