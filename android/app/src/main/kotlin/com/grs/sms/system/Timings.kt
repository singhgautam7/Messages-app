package com.grs.sms.system

import android.content.Context
import android.os.Process
import android.os.SystemClock

/** The last [KEEP] measurements of each name, numbers only, kept across processes. */
class Timings(private val context: Context) {
    data class Stat(val name: String, val lastMs: Long, val medianMs: Long, val count: Int)

    private val prefs by lazy { context.getSharedPreferences("engine_timings", Context.MODE_PRIVATE) }

    @Synchronized
    fun add(name: String, ms: Long) {
        val values = (read(prefs.getString(name, null)) + ms).takeLast(KEEP)
        prefs.edit().putString(name, values.joinToString(",")).apply()
    }

    private val marked = HashSet<String>()

    /** From the start of the process, once per process, and only when it was started for the screen. */
    @Synchronized
    fun sinceStart(name: String) {
        val ms = SystemClock.elapsedRealtime() - Process.getStartElapsedRealtime()
        if (marked.add(name) && ms < COLD_MS) add(name, ms)
    }

    /** By name. The median of an even count is the lower middle one. */
    @Synchronized
    fun all(): List<Stat> = prefs.all.entries.mapNotNull { (name, saved) ->
        val values = read(saved as? String)
        if (values.isEmpty()) null
        else Stat(name, values.last(), values.sorted()[(values.size - 1) / 2], values.size)
    }.sortedBy { it.name }

    private fun read(saved: String?): List<Long> = saved?.split(',')?.mapNotNull { it.toLongOrNull() }.orEmpty()

    private companion object {
        const val KEEP = 20
        const val COLD_MS = 10_000L
    }
}
