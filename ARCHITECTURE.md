# Bluetooth Stability Helper Architecture

This document describes how the Magisk module starts, selects policy, monitors Android Bluetooth health, records telemetry and performs evidence-based recovery.

> GitHub renders the diagrams below with Mermaid. They can be opened in GitHub's diagram viewer and are easier to inspect than static screenshots.

## System overview

```mermaid
flowchart TD
    A[Magisk loads module] --> B[post-fs-data.sh]
    A --> C[service.sh]
    C --> D{Module disabled or removing?}
    D -- Yes --> X[Exit safely]
    D -- No --> E[Acquire single-instance lock]
    E --> F[Wait for Android boot complete]
    F --> G[Load defaults and safe user overrides]
    G --> H[Detect Android SDK, device and OEM profile]
    H --> I[Apply conservative static policy]
    I --> J[Start watchdog loop]
    J --> K[Bluetooth / GATT / HAL / binder / location observers]
    K --> L[Health score + normalized fault evidence]
    L --> M{Fresh confirmed fault?}
    M -- No --> N[Write status + telemetry]
    N --> J
    M -- Yes --> O[Recovery state machine]
    O --> P{Cooldown / hourly cap allows recovery?}
    P -- No --> Q[Record skipped recovery]
    Q --> N
    P -- Yes --> R[Perform bounded recovery action]
    R --> S[Post-recovery verification]
    S --> T[Record outcome + history]
    T --> N
```

## Recovery state machine

```mermaid
stateDiagram-v2
    [*] --> HEALTHY
    HEALTHY --> SUSPECT: fresh fault
    SUSPECT --> HEALTHY: evidence expires
    SUSPECT --> DEGRADED: confirmation threshold reached
    DEGRADED --> RECOVERY_PENDING: recovery allowed
    DEGRADED --> HEALTHY: condition clears
    RECOVERY_PENDING --> RECOVERING: action begins
    RECOVERY_PENDING --> COOLDOWN: rate limit / cooldown
    RECOVERING --> COOLDOWN: verification recorded
    COOLDOWN --> HEALTHY: cooldown expires
    COOLDOWN --> SUSPECT: new fresh evidence
```

## Runtime components

| Component | Responsibility |
| --- | --- |
| `customize.sh` | Install/upgrade entry point, payload validation and environment reporting |
| `post-fs-data.sh` | Early Magisk lifecycle hook |
| `service.sh` | Long-running watchdog orchestration and recovery controller |
| `common/config.sh` | Safe defaults and validated tuning values |
| `common/profiles/*.sh` | OEM-specific conservative policy |
| `scripts/lib.sh` | Shared Bluetooth, package, logging and config helpers |
| `scripts/telemetry.sh` | Structured bounded events and recovery-state tracking |
| `scripts/diagnostics.sh` | Human-readable diagnostic/support export |
| `scripts/manager_api.sh` | Atomic read-only JSON contract for the optional companion app |
| `companion-app/` | Native Android presentation/support layer; never performs recovery decisions |
| `verify.sh` | Non-destructive runtime and installation verification |
| `action.sh` | Magisk Action entry point |

## Data flow

```mermaid
flowchart LR
    Android[Android Bluetooth stack] --> Obs[Observers]
    Apps[Supported app/session state] --> Obs
    Config[user-config.sh] --> Parser[Restricted parser]
    Defaults[Profile defaults] --> Engine[Watchdog engine]
    Parser --> Engine
    Obs --> Engine
    Engine --> State[root-only /data/adb/bsh-state/]
    Engine --> Metrics[metrics/]
    Engine --> Logs[logs/]
    Engine --> Status[status.txt]
    Engine --> API[private runtime/api/status.json]
    State --> API
    Metrics --> API
    API --> App[Optional companion app]
    API --> Mirror[best-effort /sdcard API mirror]
    Metrics --> Diag[Diagnostics]
    State --> Diag
    Logs --> Diag
    Diag --> Export[export/]
```

## Boot sequence

1. Magisk mounts the module.
2. `service.sh` exits immediately if the module is disabled or scheduled for removal.
3. A lock prevents duplicate watchdog processes.
4. The service waits for `sys.boot_completed=1` plus a short stabilization delay.
5. Defaults are loaded, then the OEM/Android profile is selected.
6. Restricted user overrides are parsed and range-validated.
7. Optional reversible static tuning is applied.
8. The watchdog writes its PID/start/heartbeat state and enters the monitoring loop.

## Fault evidence

Observers look for current concrete signals rather than app names or session age alone. Examples include:

- GATT status failures and timeouts
- HCI/L2CAP failures
- Bluetooth binder or service death
- adapter/manager state inconsistencies
- confirmed location/fused-provider stalls
- Android 16/17 Companion Device and bond-change observations
- abnormal ACL disconnect clustering (link-supervision / LL response timeouts) while the adapter stays ON

Duplicate or stale log events are rejected so one old log line cannot repeatedly advance recovery.

### ACL link-instability observer

Pixel Bluetooth HALs rarely crash, so the HAL/binder-death signals above often stay silent even when a session is clearly flapping. The real symptom is a cluster of *abnormal* ACL disconnects — `aclStateChangeCallback: State:Disconnected ... reason:N` lines reported by `dumpsys bluetooth_manager` while the adapter remains ON. Only abnormal reason codes are counted (`8` connection/supervision timeout, `34` LL response timeout, and the configurable `11`, `40`, `61`); benign reasons such as `19` (remote user terminated) and `22` (local host terminated) are ignored.

New disconnects are counted by anchoring on the previously seen newest line, so the bounded ring buffer in the dump cannot be double-counted, the first scan only establishes a baseline, and a per-tick cap bounds buffer rollovers. A rolling count within a window feeds the health-score penalty; a fault event is raised only when new disconnects arrive while the count is at or above the threshold. The observer is **observe-only by default**: it records evidence and scores it but does not toggle the adapter unless `ACL_INSTABILITY_RECOVERY_ENABLED=1`, consistent with the module's policy of not fighting the platform's own recovery.

### Health score components

`metrics/bluetooth-health.json` records the overall `score` plus a `components` breakdown (`bluetooth_off`, `no_bt_process`, `adapter_bad_state`, `recent_stall`, `acl_instability`) and the current `acl_abnormal_window_count`. The status API carries the same breakdown as `health_components`, computed in the same pass as the score, so the companion app and diagnostics can show *why* a device is considered degraded rather than only the final number.

## Recovery safeguards

Recovery is bounded by:

- profile-specific confirmation thresholds
- a fresh-fault time window
- recovery cooldown
- maximum recoveries per hour
- Android-version/OEM policy
- post-recovery verification

App force-stop is disabled by default. Unsupported Android versions and selected conservative profiles can disable automatic adapter recovery completely.

## Persistent storage

```text
/sdcard/Bluetooth-Stability-Helper/
├── logs/       # bounded event logs
├── metrics/    # health, event and recovery history
├── export/     # bounded diagnostics/support exports
├── api/        # read-only manager JSON contract
├── import/
├── status.txt
├── install-report.txt
└── user-config.sh
```

Recovery/event history survives reboot but remains capped. Temporary log signatures and disposable exports may be cleaned during boot.

## Security boundary

Shared storage is never sourced as arbitrary root shell. Only documented scalar configuration values are accepted and range-validated, and the validated copy the service sources lives with the rest of the runtime state (heartbeat, fault counters, recovery history inputs) in the root-only `/data/adb/bsh-state/` directory. Nothing under `/sdcard` is trusted as a decision input.

The module does not add Zygisk, Xposed, ART hooks, remote command execution, Play Integrity spoofing or application injection.


## Runtime resilience

The service performs a lightweight self-check every two minutes. It verifies writable state/metrics storage and watches for the specific case where Android reports Bluetooth enabled but no known Bluetooth process exists. Repeated degradation is recorded as bounded telemetry; the self-check does not independently restart Bluetooth or bypass the normal evidence/cooldown recovery ladder.

## Companion-app boundary

```mermaid
flowchart LR
    Engine[Root Magisk engine] --> Status[api/status.json]
    Engine --> Caps[api/capabilities.json]
    Engine --> Schema[api/config-schema.json]
    Engine --> Events[metrics/events.jsonl]
    Engine --> Recovery[metrics/recovery-history.jsonl]

    Status --> App[Companion Manager]
    Caps --> App
    Schema --> App
    Events --> App
    Recovery --> App

    App -. no generic command pipe .-> Engine
```

The manager contract is deliberately read-only. The included native Android app presents health, timeline, profile and support metadata without becoming a second recovery engine or exposing arbitrary root commands.

The app reads only fixed BSH paths through `su`, so it does not need broad shared-storage permissions. Root denial, a missing module and schema mismatch are surfaced as app status.

Future write support should use explicit allow-listed actions and transactional configuration changes rather than unrestricted shell execution. See [docs/MANAGER_API.md](docs/MANAGER_API.md).


## Companion signing boundary

The companion package is signed with one persistent BSH release identity across testing and stable builds. CI refuses to package an APK when the signing secrets are missing or the certificate SHA-256 does not match the configured canonical fingerprint. Private signing material is never stored in the repository. See [docs/SIGNING.md](docs/SIGNING.md).
