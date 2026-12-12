package com.rogueassassin.bsh

object BshRepository {
    private const val MODULE_PROP = "/data/adb/modules/btstabilityhelper/module.prop"
    private const val MODULE_DISABLE = "/data/adb/modules/btstabilityhelper/disable"
    private const val PRIVATE_STATUS = "/data/adb/modules/btstabilityhelper/runtime/api/status.json"
    private const val EXTERNAL_STATUS = "/sdcard/Bluetooth-Stability-Helper/api/status.json"
    private const val EVENTS = "/sdcard/Bluetooth-Stability-Helper/metrics/events.jsonl"
    private const val HEALTH = "/sdcard/Bluetooth-Stability-Helper/metrics/bluetooth-health.json"

    fun load(): CompanionSnapshot {
        if (!RootBridge.rootAvailable()) {
            return CompanionSnapshot(false, "Unavailable", ModuleInfo(false, "unknown", false), null, "none", emptyList(), "Root access was not granted.")
        }

        val moduleProp = RootBridge.read(MODULE_PROP).getOrNull()
        val module = if (moduleProp != null) {
            ModuleInfo(true, property(moduleProp, "version") ?: "unknown", !RootBridge.exists(MODULE_DISABLE))
        } else {
            ModuleInfo(false, "unknown", false)
        }

        if (!module.detected) {
            return CompanionSnapshot(
                true, RootBridge.rootProvider(), module, null, "none", emptyList(),
                "Bluetooth Stability Helper module was not found under /data/adb/modules."
            )
        }

        val candidates = listOf(
            PRIVATE_STATUS to "Private module API",
            EXTERNAL_STATUS to "Shared-storage mirror"
        )

        var status: BshStatus? = null
        var source = "none"
        var parseError: String? = null
        for ((path, label) in candidates) {
            val raw = RootBridge.read(path).getOrNull() ?: continue
            val parsed = runCatching { BshStatus.parse(raw) }
            if (parsed.isSuccess) {
                status = parsed.getOrNull()
                source = label
                break
            }
            parseError = "Found " + label + " but could not parse its status snapshot."
        }

        val events = RootBridge.tail(EVENTS, 150).getOrDefault("")
            .lineSequence().filter { it.isNotBlank() }
            .mapNotNull(BshEvent::parse).sortedByDescending { it.epoch }.toList()

        val now = System.currentTimeMillis() / 1000
        // A diagnostic report writes a fresh snapshot even with no watchdog, so
        // ask for the process itself instead of inferring it from the age.
        val watchdogRunning = RootBridge.serviceRunning()
        val error = when {
            status == null && parseError != null -> parseError
            status == null -> "Module detected and enabled, but its boot API has not published a snapshot yet. Reboot once after installation; the service should then publish automatically."
            !module.enabled -> "The module is installed but currently disabled in the root manager."
            status.schema !in 1..3 -> "Unsupported manager API schema: " + status.schema
            // The watchdog's sleep pauses during deep sleep, so an old snapshot
            // alone does not mean the service died.
            !watchdogRunning -> "The watchdog is not running, so nothing is being monitored or recovered. Values below are the last snapshot; reboot to restart the service."
            status.isStale(now) -> "The last watchdog snapshot is old. This is normal just after the phone wakes; if it stays, reboot to restart the service."
            else -> null
        }

        // Prefer the breakdown from the same snapshot as the score; the metrics
        // file is exported on its own schedule and only serves older modules.
        val health = status?.takeIf { it.healthComponents.isNotEmpty() }
            ?.let { BshHealth(it.healthScore, it.healthComponents, it.acl?.abnormalWindowCount ?: 0) }
            ?: RootBridge.read(HEALTH).getOrNull()?.let { BshHealth.parse(it) }

        return CompanionSnapshot(true, RootBridge.rootProvider(), module, status, source, events, error, health, now)
    }

    private fun property(raw: String, key: String): String? =
        raw.lineSequence().firstOrNull { it.startsWith(key + "=") }?.substringAfter("=")?.trim()
}
