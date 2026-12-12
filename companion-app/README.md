# Bluetooth Stability Helper Companion

The companion is the optional native Android presentation/support layer for Bluetooth Stability Helper. Recovery remains entirely inside the root module.

The UI uses Material 3 with Material You dynamic color (the device accent) on Android 12+, a dark-first Rogue fallback palette, and follows the system light/dark setting.

## Screens

- **Overview** — a health hero card with an animated status ring, a "Why this score" per-signal component breakdown, an ACL link-stability card (abnormal disconnects vs threshold, guard/observe state), plus root/module/API state, Bluetooth state and heartbeat.
- **Activity** — newest bounded normalized engine events.
- **Device** — profile, device, Android/build/security-patch (including preview/beta firmware) and supported-app context.
- **Support** — root provider, module enabled state, manager API schema/source and refresh state.

## Data access

The app detects the module independently from `/data/adb/modules/btstabilityhelper/module.prop`, then reads the canonical private schema-3 API. It falls back to the shared-storage API mirror when needed. Schema 1 remains accepted for migration compatibility. The additive `acl_instability` status block and the `health_components` breakdown (from `metrics/bluetooth-health.json` on older engines) are read when present and ignored when absent, so the app stays compatible with older engine builds.

Root access is restricted to fixed BSH paths. The app has no arbitrary shell UI and does not make Bluetooth recovery decisions.

## Signing and updates

Published companion APKs use one persistent BSH release certificate on both `testing` and `main`. CI fails if the signing identity is missing or changes. See [../docs/SIGNING.md](../docs/SIGNING.md).

v1.5/v1.6 used disposable debug signing, so an already-installed old companion may need to be removed once before installing the permanently signed v1.7+ app.

## Build

Toolchain: Android Gradle Plugin 9.4 (built-in Kotlin), Kotlin 2.4.20, Gradle 9.8+, JDK 17 or newer, compile/target SDK 37 (Android 17), minimum SDK 31 (Android 12).

Release/package builds require the canonical signing environment:

```bash
gradle :app:verifyBshSigningConfigured :app:assembleRelease
```

Do not distribute a locally debug-signed APK as an update.
