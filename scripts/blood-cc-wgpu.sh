#!/usr/bin/env bash
# Wrapper for building Bloodspace with a custom wgpu-native v29 installation prefix.
# Usage:
#   WGPU_PREFIX="$HOME/.local/wgpu-native" BLOOD_CC="$PWD/scripts/blood-cc-wgpu.sh" ./scripts/dev.sh build
set -euo pipefail
prefix="${WGPU_PREFIX:-$HOME/.local/wgpu-native}"
exec clang -DUI_LINUX_HAS_WGPU=1 -I"${prefix}/include" -L"${prefix}/lib" -Wl,-rpath,"${prefix}/lib" "$@"
