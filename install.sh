#!/usr/bin/env bash
# User-local installer for Bloodspace. Never uses sudo or elevated privileges.
# Installs build/bloodspace (building from source when needed) into
# "${BLOODSPACE_BIN_DIR:-$HOME/.local/bin}/bloodspace" atomically.
set -euo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
BUILD_BINARY="$ROOT_DIR/build/bloodspace"
FORCE_BUILD=0
SOURCE_BINARY=""
BIN_DIR="${BLOODSPACE_BIN_DIR:-$HOME/.local/bin}"

usage() {
    cat <<'EOF'
Usage: ./install.sh [options]

Options:
  --build            Build from source before installing
  --binary PATH      Install an existing bloodspace binary
  --bin-dir DIR      Destination directory (default: $BLOODSPACE_BIN_DIR or $HOME/.local/bin)
  -h, --help         Show this help

The installer never uses sudo. It stages the binary next to the destination,
verifies --version, and replaces the target atomically with mv -f.
EOF
}

if [[ "$(id -u)" -eq 0 ]]; then
    echo "ERROR: refusing to install as root; run as your normal user" >&2
    exit 1
fi

while [[ $# -gt 0 ]]; do
    case "$1" in
        --build)
            FORCE_BUILD=1
            shift
            ;;
        --binary)
            if [[ $# -lt 2 ]]; then
                echo "ERROR: --binary requires a path" >&2
                exit 2
            fi
            SOURCE_BINARY="$2"
            shift 2
            ;;
        --binary=*)
            SOURCE_BINARY="${1#*=}"
            shift
            ;;
        --bin-dir)
            if [[ $# -lt 2 ]]; then
                echo "ERROR: --bin-dir requires a path" >&2
                exit 2
            fi
            BIN_DIR="$2"
            shift 2
            ;;
        --bin-dir=*)
            BIN_DIR="${1#*=}"
            shift
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            echo "ERROR: unknown option: $1" >&2
            usage >&2
            exit 2
            ;;
    esac
done

if [[ -z "$BIN_DIR" || "$BIN_DIR" != /* ]]; then
    echo "ERROR: install directory must be an absolute path: $BIN_DIR" >&2
    exit 2
fi

if [[ -n "$SOURCE_BINARY" ]]; then
    if [[ ! -x "$SOURCE_BINARY" ]]; then
        echo "ERROR: binary is not executable: $SOURCE_BINARY" >&2
        exit 1
    fi
    BINARY_PATH="$SOURCE_BINARY"
else
    if [[ "$FORCE_BUILD" -eq 1 || ! -x "$BUILD_BINARY" ]]; then
        if ! command -v blood >/dev/null 2>&1; then
            echo "ERROR: blood compiler not found; install pinned Blood first" >&2
            echo "Build it manually: BLOOD_CPU=generic blood build bloodspace.main --opt 3 --lto thin -o build/bloodspace" >&2
            exit 3
        fi
        echo "Building Bloodspace from source..."
        mkdir -p "$ROOT_DIR/build"
        (
            cd "$ROOT_DIR" || exit 1
            if ! blood pkg fetch --offline >/dev/null 2>&1; then
                blood pkg fetch
            fi
            BLOOD_CPU="${BLOOD_CPU:-generic}" blood build bloodspace.main --opt 3 --lto "${BLOOD_LTO:-thin}" -o build/bloodspace
        )
    fi
    if [[ ! -x "$BUILD_BINARY" ]]; then
        echo "ERROR: expected built binary at $BUILD_BINARY" >&2
        exit 1
    fi
    BINARY_PATH="$BUILD_BINARY"
fi

DEST_DIR="$BIN_DIR"
DEST_BINARY="$DEST_DIR/bloodspace"
if [[ -L "$DEST_BINARY" || -d "$DEST_BINARY" ]]; then
    echo "ERROR: refusing to replace symlink or directory at $DEST_BINARY" >&2
    exit 1
fi
mkdir -p "$DEST_DIR"

TMP_BINARY=""
cleanup() {
    if [[ -n "${TMP_BINARY:-}" && -f "$TMP_BINARY" ]]; then
        rm -f -- "$TMP_BINARY"
    fi
}
trap cleanup EXIT

TMP_BINARY="$(mktemp "$DEST_DIR/.bloodspace.XXXXXX")"
cp -- "$BINARY_PATH" "$TMP_BINARY"
chmod 0755 "$TMP_BINARY"

if ! "$TMP_BINARY" --version >/dev/null 2>&1; then
    echo "ERROR: staged binary failed --version verification" >&2
    exit 1
fi

mv -f -- "$TMP_BINARY" "$DEST_BINARY"
TMP_BINARY=""

if ! VERSION_OUTPUT="$("$DEST_BINARY" --version)"; then
    echo "ERROR: installed binary failed --version verification" >&2
    exit 1
fi
if [[ -z "$VERSION_OUTPUT" ]]; then
    echo "ERROR: installed binary returned empty --version output" >&2
    exit 1
fi
echo "Installed $DEST_BINARY"
echo "$VERSION_OUTPUT"
