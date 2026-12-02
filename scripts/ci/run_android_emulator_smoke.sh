#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT_DIR"

ANDROID_SERIAL="${ANDROID_SERIAL:-}"
REMOTE_ROOT="${ANDROID_REMOTE_ROOT:-/data/local/tmp/n64gal}"
STAGE_DIR="${ANDROID_STAGE_DIR:-$ROOT_DIR/build_ci_android_x86_64/device_root}"
LOG_DIR="${ANDROID_LOG_DIR:-$ROOT_DIR/build_ci_android_x86_64/ci_logs}"
SUMMARY_MD="$LOG_DIR/ci_emulator_summary.md"

ANDROID_TESTS="test_platform_paths test_renderer_dirty_submit test_backend_consistency test_resource_texture_backend test_runtime_api"

ADB="${ADB:-adb}"
if [ -n "$ANDROID_SERIAL" ]; then
  ADB_CMD=("$ADB" -s "$ANDROID_SERIAL")
else
  ADB_CMD=("$ADB")
fi

mkdir -p "$LOG_DIR"

fail() {
  echo "[android-emulator] $*" >&2
  exit 1
}

adb_cmd() {
  "${ADB_CMD[@]}" "$@"
}

[ -d "$STAGE_DIR" ] || fail "missing staged Android root: $STAGE_DIR (run run_android_ndk_build.sh first)"
adb_cmd wait-for-device >/dev/null 2>&1 || fail "adb device is not available"

adb_cmd shell rm -rf "$REMOTE_ROOT" >/dev/null 2>&1 || true
adb_cmd shell mkdir -p "$REMOTE_ROOT" >/dev/null
adb_cmd push "$STAGE_DIR/." "$REMOTE_ROOT/" >"$LOG_DIR/adb_push.log" 2>&1 || {
  cat "$LOG_DIR/adb_push.log"
  fail "adb push failed"
}
adb_cmd shell "chmod 755 $REMOTE_ROOT/test_*" >/dev/null

for test_name in $ANDROID_TESTS; do
  log_path="$LOG_DIR/$test_name.log"
  rc=0
  adb_cmd shell "cd $REMOTE_ROOT && ./$test_name" >"$log_path" 2>&1 || rc=$?
  cat "$log_path"
  if [ "$rc" -ne 0 ]; then
    fail "$test_name failed on device rc=$rc (log: $log_path)"
  fi
done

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

platform_log="$LOG_DIR/test_platform_paths.log"
dirty_log="$LOG_DIR/test_renderer_dirty_submit.log"
runtime_log="$LOG_DIR/test_runtime_api.log"
resource_log="$LOG_DIR/test_resource_texture_backend.log"

expect_contains "$platform_log" "host_os=android" "Android host report"
expect_contains "$platform_log" "test_platform_paths ok" "platform paths"
expect_contains "$dirty_log" "matched backend=scalar" "dirty submit scalar"
expect_contains "$resource_log" "content_crc=0x" "content CRC"
expect_contains "$resource_log" "test_resource_texture_backend ok" "content texture parity"
expect_contains "$runtime_log" "test_runtime_api ok backend=" "runtime C API"

actual_backend="$(sed -n -E 's/.*test_runtime_api ok backend=([^ ]+).*/\1/p' "$runtime_log" | tail -n 1)"
case "$actual_backend" in
  scalar|avx2|neon)
    ;;
  *)
    fail "unexpected Android runtime backend '$actual_backend' (log: $runtime_log)"
    ;;
esac

if [ "$actual_backend" = "avx2" ]; then
  expect_contains "$dirty_log" "matched backend=avx2" "emulator AVX2 dirty submit"
fi

{
  echo "# Android Emulator Runtime Smoke"
  echo
  echo "- Remote root: \`$REMOTE_ROOT\`"
  echo "- Runtime backend: \`$actual_backend\`"
  echo "- Staged device root: \`$STAGE_DIR\`"
  echo "- Platform log: \`$platform_log\`"
  echo "- Dirty submit log: \`$dirty_log\`"
  echo "- Content texture log: \`$resource_log\`"
  echo "- Runtime API log: \`$runtime_log\`"
} >"$SUMMARY_MD"

echo "[android-emulator] ok backend=$actual_backend summary=$SUMMARY_MD"
