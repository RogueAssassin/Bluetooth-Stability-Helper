#!/usr/bin/env sh
set -eu

ROOT=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
MODDIR="$ROOT/module"

for file in "$MODDIR"/*.sh "$MODDIR"/scripts/*.sh "$MODDIR"/common/*.sh "$MODDIR"/common/profiles/*.sh; do
  sh -n "$file"
done

version=$(sed -n 's/^version=//p' "$MODDIR/module.prop" | head -n1)
version_code=$(sed -n 's/^versionCode=//p' "$MODDIR/module.prop" | head -n1)
python3 - "$ROOT/update.json" "$version" "$version_code" <<'PY'
import json
import sys

manifest = json.load(open(sys.argv[1], encoding="utf-8"))
assert manifest["version"] == sys.argv[2]
assert int(manifest["versionCode"]) == int(sys.argv[3])
assert f"/v{sys.argv[2]}/bt-stability-helper-v{sys.argv[2]}.zip" in manifest["zipUrl"]
PY

grep -q '^PIXEL_ANDROID17_FAILURE_THRESHOLD=2$' "$MODDIR/common/config.sh"
grep -q '^FAILURE_WINDOW_SECONDS=180$' "$MODDIR/common/config.sh"
grep -q '^STALE_SESSION_ACTION="diagnose"' "$MODDIR/common/config.sh"
grep -q '^STALE_SESSION_BT_REFRESH=0$' "$MODDIR/common/config.sh"
grep -q '^ENABLE_A2DP_OFFLOAD_DISABLE=0$' "$MODDIR/common/config.sh"
grep -q '^METRICS_HISTORY_MAX_LINES=500$' "$MODDIR/common/config.sh"
grep -q '^EVENT_HISTORY_MAX_LINES=500$' "$MODDIR/common/config.sh"
grep -Fq 'echo "$$" > "$STATE_DIR/service.pid"' "$MODDIR/service.sh"
grep -Fq 'verify_recovery_outcome()' "$MODDIR/service.sh"
[ -f "$MODDIR/scripts/telemetry.sh" ]
[ -f "$MODDIR/scripts/manager_api.sh" ]
grep -q '^MANAGER_API_ENABLED=1$' "$MODDIR/common/config.sh"
grep -q '^MANAGER_API_REFRESH_SECONDS=30$' "$MODDIR/common/config.sh"
grep -q '^SERVICE_SELF_HEAL_ENABLED=1$' "$MODDIR/common/config.sh"
grep -q '^SERVICE_SELF_HEAL_INTERVAL_SECONDS=120$' "$MODDIR/common/config.sh"
grep -Fq 'service_self_check()' "$MODDIR/service.sh"
grep -Fq 'INSTALL_FAILED_UPDATE_INCOMPATIBLE' "$MODDIR/scripts/install_utils.sh"
grep -Fq 'bsh_check_manager_features' "$MODDIR/scripts/install_utils.sh"
grep -q 'CP3A' "$MODDIR/common/config.sh"
grep -q 'CD1A' "$MODDIR/common/config.sh"
grep -q '^APPLY_APP_OPS_FIXES=0$' "$MODDIR/common/config.sh"
# Runtime state is root-only; nothing the service sources or trusts lives on /sdcard.
grep -q '^STATE_DIR="/data/adb/bsh-state"$' "$MODDIR/common/config.sh"
grep -q '^STATE_DIR="/data/adb/bsh-state"$' "$MODDIR/service.sh"
! grep -rq '/sdcard/Bluetooth-Stability-Helper/state' "$MODDIR" || exit 1
! grep -q 'STATE_DIR="$CONFIG_DIR/state"' "$MODDIR/service.sh" "$MODDIR/verify.sh" "$MODDIR/common/config.sh" || exit 1
grep -q 'bsh-state' "$MODDIR/uninstall.sh"
! grep -q '\[ -f "$USERCFG" \] && \. "$USERCFG"' "$MODDIR/service.sh" || exit 1
! grep -q '\[ -f "$LOCAL_USER_CONFIG" \] && \. "$LOCAL_USER_CONFIG"' "$MODDIR/scripts/diagnostics.sh" || exit 1
grep -q '^SKIPUNZIP=0$' "$MODDIR/customize.sh"
grep -q '^bsh_print_environment$' "$MODDIR/customize.sh"
grep -q '^bsh_verify_payload$' "$MODDIR/customize.sh"
! grep -q '^on_install()' "$MODDIR/customize.sh" || exit 1
! grep -q '^print_modname()' "$MODDIR/customize.sh" || exit 1
for profile in generic pixel samsung xiaomi oplus nothing motorola asus sony vivo huawei; do
  [ -f "$MODDIR/common/profiles/$profile.sh" ]
done

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT INT TERM
STATE_DIR="$tmp/state"; CONFIG_DIR="$tmp/config"; LOG="$tmp/test.log"
mkdir -p "$STATE_DIR" "$CONFIG_DIR"
. "$MODDIR/common/config.sh"
STATE_DIR="$tmp/state"; CONFIG_DIR="$tmp/config"; LOG="$tmp/test.log"
. "$MODDIR/scripts/lib.sh"
. "$MODDIR/scripts/telemetry.sh"
telemetry_init
. "$MODDIR/scripts/manager_api.sh"
reset_test_paths() { STATE_DIR="$tmp/state"; CONFIG_DIR="$tmp/config"; LOG="$tmp/test.log"; }

MOCK_BRAND=google; MOCK_MAKER=Google; MOCK_MODEL='Pixel 8'; MOCK_SDK=37; MOCK_BUILD=CP2A.260705.006; MOCK_CODENAME=REL
getprop() {
  case "$1" in
    ro.product.brand) echo "$MOCK_BRAND" ;;
    ro.product.manufacturer) echo "$MOCK_MAKER" ;;
    ro.product.model) echo "$MOCK_MODEL" ;;
    ro.product.device) echo pixel8 ;;
    ro.build.version.sdk) echo "$MOCK_SDK" ;;
    ro.build.id) echo "$MOCK_BUILD" ;;
    ro.build.fingerprint) echo "$MOCK_BRAND/$MOCK_MODEL/$MOCK_BUILD" ;;
    ro.build.version.release) echo 17 ;;
    ro.build.version.codename) echo "$MOCK_CODENAME" ;;
    ro.build.version.security_patch) echo 2026-07-05 ;;
    sys.boot_completed) echo 1 ;;
    *) echo "" ;;
  esac
}

[ "$(device_profile_id)" = pixel ]
apply_device_profile
[ "$PROFILE_ID" = pixel ]
[ "$FAILURE_THRESHOLD" = 2 ]
[ "$ENABLE_STRICT_BT_PROCESS_CHECK" = 1 ]

. "$MODDIR/common/config.sh"
reset_test_paths
MOCK_BRAND=samsung; MOCK_MAKER=samsung; MOCK_MODEL='SM-S928B'; MOCK_SDK=37
apply_device_profile
[ "$PROFILE_ID" = samsung ]
[ "$FAILURE_THRESHOLD" = 3 ]
[ "$ENABLE_STRICT_BT_PROCESS_CHECK" = 0 ]

. "$MODDIR/common/config.sh"
reset_test_paths
MOCK_BRAND=HUAWEI; MOCK_MAKER=HUAWEI; MOCK_MODEL='HUAWEI'; MOCK_SDK=37
apply_device_profile
[ "$PROFILE_ID" = huawei ]
[ "$ENABLE_ADAPTER_TOGGLE_RECOVERY" = 0 ]

# Current Pixel Android 17 firmware families are recognised.
. "$MODDIR/common/config.sh"
reset_test_paths
MOCK_BRAND=google; MOCK_MAKER=Google; MOCK_MODEL='Pixel 9'; MOCK_SDK=37; MOCK_BUILD=CP3A.261005.005; MOCK_CODENAME=REL
apply_device_profile
[ "$PROFILE_ID" = pixel ]
is_known_pixel_android17_build_family
is_pixel_android17_october2026
if is_android_preview_build; then echo "stable Pixel build reported as preview" >&2; exit 1; fi

MOCK_MODEL='Pixel 11 Pro'; MOCK_BUILD=CD1A.261005.003
[ "$(device_profile_id)" = pixel ]
is_known_pixel_android17_build_family
is_pixel_android17_october2026

# Beta firmware is reported but keeps the Pixel recovery policy.
. "$MODDIR/common/config.sh"
reset_test_paths
MOCK_MODEL='Pixel 10'; MOCK_BUILD=DP11.260918.006
apply_device_profile
[ "$PROFILE_ID" = pixel ]
[ "$FAILURE_THRESHOLD" = 2 ]
is_android_preview_build
MOCK_BUILD=CP3A.261005.005; MOCK_CODENAME=CinnamonBun
is_android_preview_build
MOCK_MODEL='Pixel 8'; MOCK_BUILD=CP2A.260705.006; MOCK_CODENAME=REL

# Pixel generation / SoC era parsed from the model name.
MOCK_BRAND=google; MOCK_MAKER=Google
MOCK_MODEL='Pixel 10'; [ "$(pixel_generation)" = 10 ]; [ "$(pixel_soc_era)" = current-tensor ]
MOCK_MODEL='Pixel 9 Pro XL'; [ "$(pixel_generation)" = 9 ]; [ "$(pixel_soc_era)" = mid-tensor ]
MOCK_MODEL='Pixel 8 Pro'; [ "$(pixel_generation)" = 8 ]
MOCK_MODEL='Pixel 6a'; [ "$(pixel_generation)" = 6 ]; [ "$(pixel_soc_era)" = early-tensor ]
MOCK_MODEL='Pixel 11'; [ "$(pixel_generation)" = 11 ]; [ "$(pixel_soc_era)" = current-tensor ]
MOCK_BRAND=samsung; MOCK_MAKER=samsung; MOCK_MODEL='SM-S928B'; [ "$(pixel_generation)" = 0 ]; [ "$(pixel_soc_era)" = unknown ]
MOCK_BRAND=google; MOCK_MAKER=Google; MOCK_MODEL='Pixel 8'

. "$MODDIR/common/config.sh"
reset_test_paths
MOCK_BRAND=unknown; MOCK_MAKER=unknown; MOCK_MODEL=unknown; MOCK_SDK=38
apply_device_profile
[ "$PROFILE_ID" = unsupported ]
[ "$ENABLE_ADAPTER_TOGGLE_RECOVERY" = 0 ]

. "$MODDIR/common/config.sh"
reset_test_paths
MOCK_BRAND=google; MOCK_MAKER=Google; MOCK_MODEL='Pixel 8'; MOCK_SDK=37
apply_device_profile

active_bluetooth_game() { echo com.nianticlabs.pokemongo; return 0; }
TEST_LOG_LINE=""
logcat() { printf '%s\n' "$TEST_LOG_LINE"; }
now=$(date +%s)
TEST_LOG_LINE="$now.000 100 100 E BluetoothGatt: status=133 timeout"
fresh_log_fault test-observer 'gatt.*(133|timeout)'
if fresh_log_fault test-observer 'gatt.*(133|timeout)'; then
  echo "duplicate log event was incorrectly accepted" >&2
  exit 1
fi
TEST_LOG_LINE="$now.100 100 100 E BluetoothGatt: status=257 timeout"
fresh_log_fault test-observer 'gatt.*(257|timeout)'

# The matched line is kept in the event history, redacted and bounded. The
# subshell keeps the stand-in from replacing the real record_event.
(
  record_event() { printf '%s\n' "$4" > "$tmp/event-message"; }
  TEST_LOG_LINE="         $now.200  100  101 E BluetoothGatt: status=133 timeout AA:BB:CC:DD:EE:FF sam@example.com at -33.86880,151.20930 mName=Sam Buds"
  fresh_log_fault test-observer 'gatt.*timeout'
  grep -q '^Matched: E BluetoothGatt: status=133 timeout \[REDACTED-MAC\] ' "$tmp/event-message"
  ! grep -Eq 'AA:BB|example\.com|33\.8688|151\.2093|Sam' "$tmp/event-message" || exit 1
  TEST_LOG_LINE="$now.300 100 101 E BluetoothGatt: timeout $(printf '%0400d' 0)"
  fresh_log_fault test-observer 'gatt.*timeout'
  [ "$(wc -c < "$tmp/event-message")" -le 210 ]
)

# Logs are read by time, from the previous check and never further back than
# the window. A bare line count would miss most of a busy phone's cycle.
logcat() { printf '%s\n' "$*" > "$tmp/logcat-args"; }
since_arg() { sed -E 's/.*-t ([0-9]+)\.000$/\1/' "$tmp/logcat-args"; }
rm -f "$STATE_DIR/log-check-window-observer"
start=$(date +%s); ! fresh_log_fault window-observer 'never'
first=$(since_arg); [ "$first" -ge $((start-180)) ]; [ "$first" -le $(($(date +%s)-180)) ]
echo $((start-40)) > "$STATE_DIR/log-check-window-observer"
! fresh_log_fault window-observer 'never' 300; [ "$(since_arg)" = $((start-40)) ]
for stale in $((start-5000)) $((start+5000)) junk; do
  echo "$stale" > "$STATE_DIR/log-check-window-observer"
  ! fresh_log_fault window-observer 'never' 300; [ "$(since_arg)" -ge $((start-180)) ]; [ "$(since_arg)" -le $(($(date +%s)-180)) ]
done
! grep -rnE 'logcat -d[^|]*-t +"?\$\{?(lines|LOGCAT)' "$MODDIR" || exit 1
unset -f since_arg
logcat() { printf '%s\n' "$TEST_LOG_LINE"; }

# Stall patterns must only count Bluetooth scanners.
for observer in interaction-freeze scan-stall; do
  pattern=$(grep -m1 "fresh_log_fault $observer " "$MODDIR/service.sh" | sed -E "s/^[^']*'//; s/'[^']*$//")
  for line in 'BluetoothLeScanner: onScanFailed status=2' 'BtGatt.ScanManager: scan failed' 'BtScan.ScanController: scan stopped unexpectedly' 'bt_app: BLE scan failed' 'BluetoothAdapter: startLeScan failed' 'BluetoothGatt: status=133 timeout'; do
    printf '%s\n' "$line" | grep -qiE "$pattern" || { echo "$observer missed: $line" >&2; exit 1; }
  done
  for line in 'ModernMediaScanner: Failed to visit /system/media: java.nio.file.NoSuchFileException' 'WifiScanner: scan failed' 'Unable to complete file scan: failed' 'PackageManager: available scan failed' \
    'BtScan.ScanManager: regularScanTimeout(Client(com.google.android.gms, ScannerId(3), mode[AMBIENT_DISCOVERY])): Moving filtered scan to downgraded scan' \
    'artd: Running dex2oat: -Xbootclasspath:/apex/com.android.bt/javalib/framework-bluetooth.jar:/apex/com.android.crashrecovery/javalib/framework-crashrecovery.jar'; do
    if printf '%s\n' "$line" | grep -qiE "$pattern"; then echo "$observer wrongly matched: $line" >&2; exit 1; fi
  done
done

# BusyBox has its own "svc", so Android's must be called by path.
if grep -rnE '(^|[;&|!(]|then|do) *svc ' "$MODDIR" --include='*.sh'; then echo "bare svc call in module" >&2; exit 1; fi
[ "$(grep -c '/system/bin/svc bluetooth' "$MODDIR/service.sh")" = 2 ]

cfg="$tmp/user-config.sh"
printf '%s\n' 'WATCHDOG_INTERVAL=40' 'STALE_SESSION_ACTION=diagnose' 'WATCHDOG_INTERVAL=$(touch /data/local/tmp/bsh-injection)' 'UNKNOWN_SETTING=1' > "$cfg"
load_user_config "$cfg"
[ "$WATCHDOG_INTERVAL" = 40 ]
[ "$STALE_SESSION_ACTION" = diagnose ]
! grep -q '\$(' "$STATE_DIR/user-config.safe" || exit 1

# Out-of-range values are ignored.
printf '%s\n' 'WATCHDOG_INTERVAL=0' 'MAX_RESTARTS_PER_HOUR=99' > "$cfg"
WATCHDOG_INTERVAL=25
MAX_RESTARTS_PER_HOUR=2
load_user_config "$cfg"
[ "$WATCHDOG_INTERVAL" = 25 ]
[ "$MAX_RESTARTS_PER_HOUR" = 2 ]

# Structured telemetry is writable and state transitions are explicit.
record_event "test" "info" "tests" "hello" "" ""
grep -q '"type":"test"' "$EVENT_HISTORY_FILE"
set_recovery_state "SUSPECT"
[ "$(recovery_state)" = SUSPECT ]

# Manager contract is read-only, versioned and emits atomic JSON snapshots.
API_DIR="$tmp/api"
API_STATUS_FILE="$API_DIR/status.json"
API_CAPABILITIES_FILE="$API_DIR/capabilities.json"
API_CONFIG_SCHEMA_FILE="$API_DIR/config-schema.json"
API_LAST_REFRESH_FILE="$STATE_DIR/manager-api-last-refresh"
manager_api_init
if ! manager_api_write_status; then
  echo "manager_api_write_status failed" >&2
  exit 1
fi
python3 - "$API_STATUS_FILE" "$API_CAPABILITIES_FILE" <<'PY'
import json, sys
for path in sys.argv[1:]:
    with open(path, encoding="utf-8") as fh:
        json.load(fh)
PY
grep -q '"schema": 3' "$API_STATUS_FILE"
grep -q '"schema": 3' "$API_CAPABILITIES_FILE"
# ACL instability fields are additive; the schema number stays 3 so existing
# managers (which accept schema 1..3) keep working.
grep -q '"acl_instability": true' "$API_CAPABILITIES_FILE"
grep -q '"acl_instability": {' "$API_STATUS_FILE"
grep -q '"abnormal_window_count":' "$API_STATUS_FILE"
grep -q '"service_state":' "$API_STATUS_FILE"
grep -q '"settings": {' "$API_STATUS_FILE"
grep -q '"service_state": "READY"' "$API_STATUS_FILE"
grep -q '"manufacturer": "Google"' "$API_STATUS_FILE"
grep -q '"root_provider":' "$API_STATUS_FILE"
grep -q '"service_uptime_seconds":' "$API_STATUS_FILE"
grep -q '"failure_threshold":' "$API_STATUS_FILE"
grep -q '"android_codename": "REL"' "$API_STATUS_FILE"
grep -q '"android_preview_build": "no"' "$API_STATUS_FILE"
grep -Fq 'BSH-Diagnostics-' "$MODDIR/scripts/diagnostics.sh"
grep -Fq 'sanitize_report_file "$item"' "$MODDIR/scripts/diagnostics.sh"
grep -q '"read_only": true' "$API_CAPABILITIES_FILE"
grep -q '"remote_commands": false' "$API_CAPABILITIES_FILE"
grep -q '"WATCHDOG_INTERVAL"' "$API_CONFIG_SCHEMA_FILE"
grep -q '"ACL_INSTABILITY_THRESHOLD"' "$API_CONFIG_SCHEMA_FILE"

# --- ACL link-instability evidence ------------------------------------------
reset_test_paths
acl_dump="$tmp/acl-dump.txt"
cat > "$acl_dump" <<'ACL'
  11-02 08:32:23.708 [XX:XX:XX:XX:D0:C0] aclStateChangeCallback: State:Disconnected, transport:BR/EDR, Address type:Public, reason:8, Adapter state:ON
  11-02 08:32:41.203 [XX:XX:XX:XX:D0:C0] aclStateChangeCallback: State:Disconnected, transport:BR/EDR, Address type:Public, reason:11, Adapter state:ON
  11-02 08:33:35.895 [XX:XX:XX:XX:D0:C0] aclStateChangeCallback: State:Disconnected, transport:BR/EDR, Address type:Public, reason:34, Adapter state:ON
  11-02 12:22:42.634 [XX:XX:XX:XX:7A:1C] aclStateChangeCallback: State:Disconnected, transport:BR/EDR, Address type:Public, reason:19, Adapter state:ON
ACL
# Three abnormal disconnects (8, 11, 34); the normal reason:19 is excluded.
[ "$(acl_abnormal_lines < "$acl_dump" | wc -l | tr -d ' ')" = 3 ]
# First scan is a baseline only, so startup never injects a storm.
rm -f "$STATE_DIR/acl-last-line" "$STATE_DIR/acl-events" "$STATE_DIR/acl-window-count"
[ "$(acl_new_abnormal_count "$acl_dump")" = 0 ]
# A newly appended abnormal disconnect counts as exactly one new event.
printf '%s\n' '  11-02 15:13:25.687 [XX:XX:XX:XX:D0:C0] aclStateChangeCallback: State:Disconnected, transport:BR/EDR, Address type:Public, reason:8, Adapter state:ON' >> "$acl_dump"
[ "$(acl_new_abnormal_count "$acl_dump")" = 1 ]
# Windowed count feeds a capped health penalty.
acl_record_new_events 4
[ "$(acl_abnormal_window_count)" -ge 4 ]
acl_abnormal_window_count > "$STATE_DIR/acl-window-count"
[ "$(acl_instability_penalty)" -gt 0 ]
# A dump of only normal disconnects registers nothing.
printf '%s\n' '  11-02 17:01:43.577 [XX:XX:XX:XX:7A:1C] aclStateChangeCallback: State:Disconnected, transport:BR/EDR, Address type:Public, reason:19, Adapter state:ON' > "$acl_dump"
[ "$(acl_abnormal_lines < "$acl_dump" | wc -l | tr -d ' ')" = 0 ]
# Health export carries the component breakdown.
export_bluetooth_health_score > /dev/null
python3 - "$CONFIG_DIR/metrics/bluetooth-health.json" <<'PY'
import json, sys
d = json.load(open(sys.argv[1], encoding="utf-8"))
assert "components" in d and "acl_instability" in d["components"], d
assert "acl_abnormal_window_count" in d, d
PY

# --- Evidence processing ----------------------------------------------------
reset_test_paths
# Connection history ("State:Disconnected" contains "on") never decides the
# adapter state; only the header lines do.
state_of() { printf '%b' "$1" | bt_adapter_state_from_dump; }
[ "$(state_of '  enabled: false\n  state: OFF\n  aclStateChangeCallback: State:Disconnected, reason:8\n')" = off ]
[ "$(state_of '  enabled: true\r\n  state: ON\r\n  profile state: off\r\n')" = on ]
[ "$(state_of '  state: BLE_ON\n')" = on ]
[ "$(state_of '  aclStateChangeCallback: State:Connected\n')" = unknown ]

# Diagnostics and verification source only the libraries, so every probe the
# status snapshot needs must be defined there.
(
  . "$MODDIR/scripts/lib.sh"
  for fn in bt_enabled_setting bt_process_count health_bad_state; do command -v "$fn" >/dev/null; done
)
for script in "$MODDIR/scripts/diagnostics.sh" "$MODDIR/verify.sh"; do
  [ "$(grep -n '^load_user_config' "$script" | cut -d: -f1)" -lt "$(grep -n '^manager_api_write_status' "$script" | cut -d: -f1)" ]
done

# The score always equals 100 minus its published components.
settings() { [ "$3" = bluetooth_on ] && echo 1; return 0; }
dumpsys() { printf '  state: ON\n'; }
pidof() { return 0; }
date +%s > "$STATE_DIR/last-fresh-fault-epoch"
echo 2 > "$STATE_DIR/acl-window-count"
bluetooth_health_compute
[ "$HEALTH_STALL" = 30 ]
[ "$HEALTH_ACL" = 14 ]
[ "$HEALTH_SCORE" = 56 ]
[ "$(bluetooth_health_score)" = 56 ]
# Inside a condition, so optional state files that do not exist yet are not fatal.
if ! manager_api_write_status; then echo "status snapshot failed" >&2; exit 1; fi
python3 - "$API_STATUS_FILE" <<'PY'
import json, sys
d = json.load(open(sys.argv[1], encoding="utf-8"))
assert d["health_score"] == max(0, 100 - sum(d["health_components"].values())), d
assert d["bluetooth_enabled"] == "1", d
PY

# A clean first scan is a baseline; the first cluster after it is counted.
rm -f "$STATE_DIR/acl-last-line"
printf 'nothing abnormal\n' > "$acl_dump"
[ "$(acl_new_abnormal_count "$acl_dump")" = 0 ]
printf '%s\n' '  11-02 18:00:00.000 aclStateChangeCallback: State:Disconnected, reason:8' >> "$acl_dump"
[ "$(acl_new_abnormal_count "$acl_dump")" = 1 ]
[ "$(acl_new_abnormal_count "$acl_dump")" = 0 ]

# Diagnostic-only observers do not relabel the fault being acted on.
echo bt_manager_bad_state > "$STATE_DIR/last-fault-type"
TEST_LOG_LINE="$(date +%s).000 100 100 W CompanionDeviceManager: bond lost"
fresh_log_fault android17-observer 'bond.*lost'
[ "$(cat "$STATE_DIR/last-fault-type")" = bt_manager_bad_state ]

# Overrides edited on a PC (CRLF, leading zeros) are applied as plain decimals.
printf 'WATCHDOG_INTERVAL=045\r\nWATCHDOG_JITTER_SECONDS=08  \r\nLOG_DEDUP_SECONDS=0\r\n' > "$cfg"
load_user_config "$cfg"
[ "$WATCHDOG_INTERVAL" = 45 ]
[ "$WATCHDOG_JITTER_SECONDS" = 8 ]
[ "$LOG_DEDUP_SECONDS" = 0 ]

# Control characters cannot break the JSON contract.
[ "$(manager_api_json_escape "$(printf 'a\nb\tc')")" = 'a b c' ]

# Support bundles carry no hardware addresses, device names or identifiers.
report="$tmp/report.txt"
printf '%s\n' '  name: Alex Phone' 'address: AA:BB:CC:DD:EE:FF' 'peer XX:XX:XX:XX:D0:C0' 'ssid=HomeNet' \
  'shim::record 1 XX:XX:XX:XX:7A:1C BR_EDR cod:1-2-3 SecureConn:F name:Sam Buds' > "$report"
sanitize_report_file "$report"
! grep -Eq 'Alex|Sam Buds|AA:BB|D0:C0|HomeNet|\\1' "$report" || exit 1
grep -q '^ssid=\[REDACTED\]$' "$report"

# The service starts before /sdcard exists. A failed redirection on a special
# built-in such as ':' kills Android's shells, so none may remain in the module.
! grep -rnE '(^|[ |&;{]): >' "$MODDIR" || exit 1
MODDIR_UNDER_TEST="$MODDIR" sh -c 'CONFIG_DIR=/nonexistent-bsh; STATE_DIR="$1"; . "$MODDIR_UNDER_TEST/scripts/telemetry.sh"; telemetry_init; echo survived' sh "$tmp/state" 2>/dev/null | grep -qx survived
[ "$(grep -n '^wait_until_boot_complete$' "$MODDIR/service.sh" | cut -d: -f1)" -lt "$(grep -n '^wait_until_storage_ready$' "$MODDIR/service.sh" | cut -d: -f1)" ]
[ "$(grep -n '^wait_until_storage_ready$' "$MODDIR/service.sh" | cut -d: -f1)" -lt "$(grep -n '^ensure_files$' "$MODDIR/service.sh" | cut -d: -f1)" ]
wait_until_storage_ready "$tmp"

# Exercise the modern top-level installer with a temporary Pixel payload.
install_root="$tmp/install-module"
cp -R "$MODDIR" "$install_root"
(
  MODPATH="$install_root"; ZIPFILE="$ROOT/test-module.zip"; BOOTMODE=true
  MOCK_BRAND=google; MOCK_MAKER=Google; MOCK_MODEL='Pixel 8'; MOCK_SDK=37; MOCK_BUILD=CP2A.260705.006
  getprop() {
    case "$1" in
      ro.product.brand) echo "$MOCK_BRAND" ;;
      ro.product.manufacturer) echo "$MOCK_MAKER" ;;
      ro.product.model) echo "$MOCK_MODEL" ;;
      ro.build.version.sdk) echo "$MOCK_SDK" ;;
      ro.build.version.release) echo 17 ;;
      ro.build.id) echo "$MOCK_BUILD" ;;
      ro.build.version.security_patch) echo 2026-07-05 ;;
      ro.product.cpu.abi) echo arm64-v8a ;;
      ro.soc.manufacturer) echo Google ;;
      ro.soc.model) echo Tensor ;;
      *) echo "" ;;
    esac
  }
  ui_print() { :; }
  abort() { echo "$1" >&2; exit 1; }
  set_perm() { :; }
  set_perm_recursive() { :; }
  . "$MODPATH/customize.sh"
)
grep -q '^Profile: Google Pixel (primary)$' "$install_root/state/install-report.txt"
grep -q '^PROFILE_ID=pixel$' "$install_root/state/install-profile.txt"

echo "Bluetooth Stability Helper tests: PASS"

# v1.8 API contract test refresh
