#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT_DIR"

ANDROID_ABI="${ANDROID_ABI:-arm64-v8a}"
ANDROID_API_LEVEL="${ANDROID_API_LEVEL:-21}"
CMAKE_BIN="${CMAKE:-cmake}"
BUILD_DIR="${BUILD_DIR:-$ROOT_DIR/build_ci_android_${ANDROID_ABI//-/_}}"
STAGE_DIR="$BUILD_DIR/device_root"
LOG_DIR="$BUILD_DIR/ci_logs"
NDK_ROOT="${ANDROID_NDK_HOME:-${ANDROID_NDK_ROOT:-}}"

ANDROID_TESTS="test_platform_paths test_renderer_dirty_submit test_backend_consistency test_resource_texture_backend test_runtime_api"

fail() {
  echo "[android-ndk] $*" >&2
  exit 1
}

if [ -z "$NDK_ROOT" ] && [ -n "${ANDROID_HOME:-}" ] && [ -d "$ANDROID_HOME/ndk" ]; then
  NDK_ROOT="$(find "$ANDROID_HOME/ndk" -mindepth 1 -maxdepth 1 -type d | sort | tail -n 1)"
fi
[ -n "$NDK_ROOT" ] || fail "ANDROID_NDK_HOME is not set and no NDK was found under ANDROID_HOME"
TOOLCHAIN="$NDK_ROOT/build/cmake/android.toolchain.cmake"
[ -f "$TOOLCHAIN" ] || fail "missing NDK CMake toolchain: $TOOLCHAIN"

mkdir -p "$BUILD_DIR" "$LOG_DIR" "$STAGE_DIR/assets"

echo "[android-ndk] ndk=$NDK_ROOT abi=$ANDROID_ABI api=$ANDROID_API_LEVEL build=$BUILD_DIR"

{
  "$CMAKE_BIN" -S "$ROOT_DIR" -B "$BUILD_DIR" \
    -DCMAKE_TOOLCHAIN_FILE="$TOOLCHAIN" \
    -DANDROID_ABI="$ANDROID_ABI" \
    -DANDROID_PLATFORM="android-$ANDROID_API_LEVEL" \
    -DCMAKE_BUILD_TYPE=Release
  "$CMAKE_BIN" --build "$BUILD_DIR" --target vn_core $ANDROID_TESTS --parallel 4
} >"$LOG_DIR/configure_build.log" 2>&1 || {
  cat "$LOG_DIR/configure_build.log"
  fail "NDK configure/build failed (log: $LOG_DIR/configure_build.log)"
}

cp -R "$ROOT_DIR/assets/demo" "$STAGE_DIR/assets/"
for test_name in $ANDROID_TESTS; do
  [ -f "$BUILD_DIR/$test_name" ] || fail "missing test binary: $BUILD_DIR/$test_name"
  cp "$BUILD_DIR/$test_name" "$STAGE_DIR/$test_name"
done
[ -f "$BUILD_DIR/libvn_core.a" ] || fail "missing static archive: $BUILD_DIR/libvn_core.a"
cp "$BUILD_DIR/libvn_core.a" "$STAGE_DIR/libvn_core.a"

if command -v file >/dev/null 2>&1; then
  file "$STAGE_DIR/test_runtime_api" | tee "$LOG_DIR/elf_identity.log"
fi
READELF=""
if [ -x "$NDK_ROOT/toolchains/llvm/prebuilt/linux-x86_64/bin/llvm-readelf" ]; then
  READELF="$NDK_ROOT/toolchains/llvm/prebuilt/linux-x86_64/bin/llvm-readelf"
elif [ -x "$NDK_ROOT/toolchains/llvm/prebuilt/darwin-x86_64/bin/llvm-readelf" ]; then
  READELF="$NDK_ROOT/toolchains/llvm/prebuilt/darwin-x86_64/bin/llvm-readelf"
fi
if [ -n "$READELF" ]; then
  "$READELF" -h "$STAGE_DIR/test_runtime_api" | grep -e 'Machine:' | tee -a "$LOG_DIR/elf_identity.log"
fi

{
  echo "# Android NDK Build"
  echo
  echo "- NDK: \`$NDK_ROOT\`"
  echo "- ABI: \`$ANDROID_ABI\`"
  echo "- API level: \`$ANDROID_API_LEVEL\`"
  echo "- Build dir: \`$BUILD_DIR\`"
  echo "- Staged device root: \`$STAGE_DIR\`"
  echo "- Static archive: \`$BUILD_DIR/libvn_core.a\`"
  echo "- Configure/build log: \`$LOG_DIR/configure_build.log\`"
} >"$BUILD_DIR/ci_build_summary.md"

echo "[android-ndk] ok abi=$ANDROID_ABI build=$BUILD_DIR"
