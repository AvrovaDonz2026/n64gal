#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT_DIR"

BUILD_DIR="${BUILD_DIR:-$ROOT_DIR/build_ci_macos}"
LOG_DIR="$BUILD_DIR/ci_logs"
SUMMARY_MD="$BUILD_DIR/ci_suite_summary.md"
CMAKE_BIN="${CMAKE:-cmake}"
HOST_OS="$(uname -s)"
HOST_ARCH="$(uname -m)"
AVX2_ADVERTISED=0
ARCH_KIND=""
EXPECT_SIMD=""

mkdir -p "$BUILD_DIR" "$LOG_DIR"

fail() {
  echo "[macos-smoke] $*" >&2
  exit 1
}

case "$HOST_ARCH" in
  arm64|aarch64)
    ARCH_KIND="arm64"
    EXPECT_SIMD="neon"
    ;;
  x86_64|amd64)
    ARCH_KIND="x64"
    if [ "$HOST_OS" = "Darwin" ]; then
      AVX2_ADVERTISED="$(sysctl -n hw.optional.avx2_0 2>/dev/null | tr -d '[:space:]' || true)"
    elif [ -r /proc/cpuinfo ] && grep -qw 'avx2' /proc/cpuinfo; then
      AVX2_ADVERTISED=1
    fi
    [ -n "$AVX2_ADVERTISED" ] || AVX2_ADVERTISED=0
    if [ "$AVX2_ADVERTISED" = "1" ]; then
      EXPECT_SIMD="avx2"
    else
      EXPECT_SIMD="scalar"
    fi
    ;;
  *)
    fail "unsupported host arch: $HOST_ARCH"
    ;;
esac

echo "[macos-smoke] host=$HOST_OS arch=$HOST_ARCH kind=$ARCH_KIND expected_simd=$EXPECT_SIMD avx2_advertised=$AVX2_ADVERTISED"

cmake_log="$LOG_DIR/configure_build.log"
{
  "$CMAKE_BIN" -S "$ROOT_DIR" -B "$BUILD_DIR" -DVN_BUILD_PLAYER=ON
  "$CMAKE_BIN" --build "$BUILD_DIR" --parallel 4
} >"$cmake_log" 2>&1 || {
  cat "$cmake_log"
  fail "cmake configure/build failed (log: $cmake_log)"
}

run_capture() {
  local name
  local log_path
  local rc

  name="$1"
  log_path="$LOG_DIR/$name.log"
  rc=0
  "$BUILD_DIR/$name" >"$log_path" 2>&1 || rc=$?
  cat "$log_path"
  if [ "$rc" -ne 0 ]; then
    fail "$name failed rc=$rc (log: $log_path)"
  fi
}

expect_contains() {
  local log_path
  local needle
  local label

  log_path="$1"
  needle="$2"
  label="$3"
  if ! grep -Fq "$needle" "$log_path"; then
    cat "$log_path"
    fail "$label missing '$needle' (log: $log_path)"
  fi
}

expect_absent() {
  local log_path
  local needle
  local label

  log_path="$1"
  needle="$2"
  label="$3"
  if grep -Fq "$needle" "$log_path"; then
    cat "$log_path"
    fail "$label unexpectedly contains '$needle' (log: $log_path)"
  fi
}

run_capture test_platform_paths
run_capture test_renderer_dirty_submit
run_capture test_backend_consistency
run_capture test_backend_priority
run_capture test_resource_texture_backend
run_capture test_runtime_api

dirty_log="$LOG_DIR/test_renderer_dirty_submit.log"
consistency_log="$LOG_DIR/test_backend_consistency.log"
priority_log="$LOG_DIR/test_backend_priority.log"
resource_log="$LOG_DIR/test_resource_texture_backend.log"
runtime_log="$LOG_DIR/test_runtime_api.log"
platform_log="$LOG_DIR/test_platform_paths.log"

expect_contains "$dirty_log" "matched backend=scalar" "dirty submit scalar"
expect_contains "$consistency_log" "test_backend_consistency" "backend consistency"
expect_contains "$resource_log" "content_crc=0x" "content CRC"
expect_contains "$resource_log" "test_resource_texture_backend ok" "resource texture parity"
if [ "$HOST_OS" = "Darwin" ]; then
  expect_contains "$platform_log" "host_os=macos" "macOS host report"
elif [ "$HOST_OS" = "Linux" ]; then
  expect_contains "$platform_log" "host_os=linux" "Linux host report"
fi
expect_contains "$platform_log" "test_platform_paths ok" "platform paths"

if [ "$ARCH_KIND" = "arm64" ]; then
  expect_contains "$dirty_log" "matched backend=neon" "dirty submit neon"
  expect_contains "$runtime_log" "test_runtime_api ok backend=neon" "runtime auto backend"
  expect_contains "$priority_log" "test_backend_priority skipped (non-x86 host)" "ARM backend priority"
else
  if [ "$AVX2_ADVERTISED" = "1" ]; then
    expect_contains "$dirty_log" "matched backend=avx2" "dirty submit avx2"
    expect_contains "$consistency_log" "matched backend=avx2" "consistency avx2"
    expect_contains "$runtime_log" "test_runtime_api ok backend=avx2" "runtime auto backend"
    expect_contains "$priority_log" "simd_auto=avx2" "x64 SIMD auto priority"
  else
    expect_absent "$dirty_log" "matched backend=avx2" "masked AVX2 dirty submit"
    expect_contains "$dirty_log" "skipped backend=avx2 fallback=scalar" "AVX2 scalar fallback"
    expect_absent "$consistency_log" "matched backend=avx2" "masked AVX2 consistency"
    expect_contains "$runtime_log" "test_runtime_api ok backend=scalar" "runtime scalar fallback"
    expect_contains "$priority_log" "simd_auto=scalar" "x64 scalar priority"
  fi
fi

{
  echo "# macOS Native Smoke"
  echo
  echo "- Host: \`$HOST_OS $HOST_ARCH\`"
  echo "- Arch kind: \`$ARCH_KIND\`"
  echo "- AVX2 advertised: \`$AVX2_ADVERTISED\`"
  echo "- Expected SIMD backend: \`$EXPECT_SIMD\`"
  echo "- Build dir: \`$BUILD_DIR\`"
  echo "- Configure/build log: \`$cmake_log\`"
  echo "- Dirty submit log: \`$dirty_log\`"
  echo "- Backend consistency log: \`$consistency_log\`"
  echo "- Resource texture log: \`$resource_log\`"
  echo "- Runtime API log: \`$runtime_log\`"
  echo "- Platform log: \`$platform_log\`"
} >"$SUMMARY_MD"

echo "[macos-smoke] ok expected_simd=$EXPECT_SIMD summary=$SUMMARY_MD"
