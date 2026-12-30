#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR" || exit 1

export PATH="$HOME/.local/bin:$HOME/.blood/bin:$PATH"

cmd="${1:-help}"
shift || true

usage() {
    cat <<'EOF'
Usage: scripts/dev.sh <command> [args...]

Commands:
  doctor      Verify pinned Blood toolchain, Clang, LLD, and Linux headers
  fetch       Fetch locked dependencies (offline first, then online)
  check       Run blood check --all-errors and blood lint
  test        Run blood test (dev + release) with strict receipt checks
  sanitize    Run blood test under ASan and UBSan
  build       Build release binary to build/bloodspace
  fixtures    Run tests/fixtures/make_fixture.py with the given arguments
  e2e         Run tests/integration/run_e2e.sh against build/bloodspace
  bench       Run bench/run_bench.py against build/bloodspace
  all         Run doctor, check, test, and build
EOF
}

cmd_doctor() {
    echo "Checking Bloodspace toolchain..."
    command -v blood >/dev/null || { echo "ERROR: blood not found on PATH"; exit 3; }
    command -v clang >/dev/null || { echo "ERROR: clang not found on PATH"; exit 3; }
    command -v ld.lld >/dev/null || { echo "ERROR: ld.lld not found on PATH"; exit 3; }

    blood --version
    clang --version | head -n 1
    ld.lld --version | head -n 1

    local blood_bin
    blood_bin="$(readlink -f "$(command -v blood)")"
    local got_sha
    got_sha="$(sha256sum "$blood_bin" | awk '{print $1}')"
    echo "blood_bin: $blood_bin"
    echo "blood_sha256: $got_sha"

    for hdr in /usr/include/linux/openat2.h /usr/include/sys/statvfs.h /usr/include/sys/statfs.h; do
        if [[ ! -f "$hdr" ]]; then
            echo "ERROR: missing required Linux header: $hdr"
            exit 3
        fi
    done

    if [[ -f /usr/include/webgpu/webgpu.h || -f /usr/local/include/webgpu/webgpu.h ]]; then
        echo "wgpu_native: detected"
    else
        echo "wgpu_native: not installed (headless GUI tests work; live window requires wgpu-native v29)"
    fi
}

cmd_fetch() {
    blood pkg fetch --offline >/dev/null 2>&1 || blood pkg fetch
}

cmd_check() {
    blood check --all-errors "$@"
    blood lint "$@"
}

cmd_test() {
    BLOOD_NO_VERDICT_CACHE=1 blood test --timeout 300 "$@"
    BLOOD_NO_VERDICT_CACHE=1 blood test --release --timeout 300 "$@"
}

cmd_sanitize() {
    BLOOD_NO_VERDICT_CACHE=1 blood test --asan --timeout 300 "$@"
    BLOOD_NO_VERDICT_CACHE=1 blood test --ubsan --timeout 300 "$@"
}

cmd_build() {
    mkdir -p build
    BLOOD_CPU="${BLOOD_CPU:-generic}" blood build bloodspace.main --opt 3 --lto "${BLOOD_LTO:-thin}" -o build/bloodspace "$@"
    ./build/bloodspace --version
}

cmd_fixtures() {
    python3 "$ROOT_DIR/tests/fixtures/make_fixture.py" "$@"
}

cmd_e2e() {
    if [[ ! -x "$ROOT_DIR/build/bloodspace" ]]; then
        echo "ERROR: build/bloodspace missing; run scripts/dev.sh build first" >&2
        exit 3
    fi
    "$ROOT_DIR/tests/integration/run_e2e.sh" "$@"
}

cmd_bench() {
    python3 "$ROOT_DIR/bench/run_bench.py" "$@"
}

case "$cmd" in
    doctor) cmd_doctor "$@" ;;
    fetch) cmd_fetch "$@" ;;
    check) cmd_check "$@" ;;
    test) cmd_test "$@" ;;
    sanitize) cmd_sanitize "$@" ;;
    build) cmd_build "$@" ;;
    fixtures) cmd_fixtures "$@" ;;
    e2e) cmd_e2e "$@" ;;
    bench) cmd_bench "$@" ;;
    all)
        cmd_doctor
        cmd_check
        cmd_test
        cmd_build
        ;;
    -h|--help|help) usage ;;
    *)
        echo "Unknown command: $cmd" >&2
        usage >&2
        exit 2
        ;;
esac
