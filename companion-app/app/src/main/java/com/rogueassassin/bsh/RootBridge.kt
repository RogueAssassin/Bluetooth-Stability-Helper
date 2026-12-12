package com.rogueassassin.bsh

import java.io.IOException
import java.util.concurrent.TimeUnit
import kotlin.concurrent.thread

object RootBridge {
    private val allowedRoots = listOf(
        "/data/adb/modules/btstabilityhelper",
        "/data/adb/modules_update/btstabilityhelper",
        "/sdcard/Bluetooth-Stability-Helper"
    )

    fun read(path: String): Result<String> {
        if (!allowed(path)) return Result.failure(SecurityException("Path outside BSH runtime"))
        return runCatching { runRoot("cat " + quote(path)) }
    }

    fun tail(path: String, lines: Int): Result<String> {
        if (!allowed(path)) return Result.failure(SecurityException("Path outside BSH runtime"))
        return runCatching { runRoot("tail -n " + lines.coerceIn(1, 500) + " " + quote(path)) }
    }

    fun exists(path: String): Boolean {
        if (!allowed(path)) return false
        return runCatching { runRoot("[ -e " + quote(path) + " ] && echo yes || echo no").trim() == "yes" }
            .getOrDefault(false)
    }

    fun generateDiagnostics(): Result<String> = runCatching {
        val script = "/data/adb/modules/btstabilityhelper/scripts/diagnostics.sh"
        if (!exists(script)) throw IOException("BSH diagnostics script is unavailable")
        runRoot("MODDIR=/data/adb/modules/btstabilityhelper sh " + quote(script) + " >/dev/null 2>&1; cat /data/adb/bsh-state/last-diagnostic-bundle", 180)
            .trim()
    }

    // Fixed command, no caller input: is the watchdog process from the lock file alive?
    fun serviceRunning(): Boolean = runCatching {
        runRoot("pid=$(cat /data/adb/bsh-service.lock/pid 2>/dev/null); [ -n \"\$pid\" ] && kill -0 \"\$pid\" 2>/dev/null && echo yes || echo no").trim() == "yes"
    }.getOrDefault(false)

    fun rootAvailable(): Boolean = runCatching { runRoot("id").contains("uid=0") }.getOrDefault(false)

    fun rootProvider(): String = runCatching {
        runRoot("if command -v apd >/dev/null 2>&1; then echo APatch; elif command -v ksud >/dev/null 2>&1; then echo KernelSU; elif command -v magisk >/dev/null 2>&1; then echo Magisk; else echo Root; fi")
            .trim().ifBlank { "Root" }
    }.getOrDefault("Unknown")

    private fun allowed(path: String) =
        !path.split('/').contains("..") && allowedRoots.any { path == it || path.startsWith(it + "/") }

    // stderr is kept apart so su or shell warnings never corrupt JSON output, and
    // a hung su prompt or command cannot leave the app loading forever.
    private fun runRoot(command: String, timeoutSeconds: Long = 30): String {
        val process = ProcessBuilder("su", "-c", command).start()
        var output = ""
        var errors = ""
        val readers = listOf(
            thread { output = runCatching { process.inputStream.bufferedReader().use { it.readText() } }.getOrDefault("") },
            thread { errors = runCatching { process.errorStream.bufferedReader().use { it.readText() } }.getOrDefault("") }
        )
        if (!process.waitFor(timeoutSeconds, TimeUnit.SECONDS)) {
            process.destroyForcibly()
            throw IOException("Root command timed out after " + timeoutSeconds + "s")
        }
        readers.forEach { it.join(2000) }
        val code = process.exitValue()
        if (code != 0) throw IOException(errors.trim().ifBlank { output.trim() }.ifBlank { "Root command failed (" + code + ")" })
        return output
    }

    private fun quote(value: String) = "'" + value.replace("'", "'\\''") + "'"
}
