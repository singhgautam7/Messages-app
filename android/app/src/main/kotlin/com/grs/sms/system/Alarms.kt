package com.grs.sms.system

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import com.grs.sms.Graph
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withTimeoutOrNull

/** [exact] only for a scheduled send. */
class Moment(val atMs: Long, val exact: Boolean = false)

/** Something that happens at a time. */
interface Due {
    /** The next moment anything is due, also when it has passed, or null. */
    suspend fun next(): Moment?

    /** Does everything due by [nowMs]. Safe to repeat: it runs at the alarm, at every start and after a boot. */
    suspend fun run(nowMs: Long)
}

/** Picks the alarm. Pure, so it can be tested. */
fun earliest(moments: List<Moment?>): Moment? = moments.filterNotNull().minWithOrNull(compareBy<Moment> { it.atMs }.thenBy { !it.exact })

/** The app's only alarm, set for the earliest thing due. */
class Alarms(private val context: Context, private val held: () -> Boolean, private val jobs: () -> List<Due>, private val now: () -> Long = System::currentTimeMillis) {
    private val manager = context.getSystemService(AlarmManager::class.java)
    private val lock = Mutex()
    /** Apart from [lock], so a send that a job started can set the alarm before that job ends. */
    private val running = Mutex()

    /** Does what is due, then sets the next alarm. */
    suspend fun run() {
        running.withLock {
            if (held()) jobs().forEach { quietly { it.run(now()) } }
        }
        plan()
    }

    /** Call after anything with a time was added, changed or removed. */
    suspend fun plan() = lock.withLock {
        val moments = if (held()) jobs().map { quietly { it.next() } } else emptyList()
        val next = earliest(moments)
        val intent = PendingIntent.getBroadcast(
            context, 0, Intent(context, AlarmReceiver::class.java), PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        if (next == null) return@withLock manager.cancel(intent)
        // A minute at least, so a job that stays due can't spin.
        val at = maxOf(next.atMs, now() + if (next.exact) 1_000 else 60_000)
        if (next.exact && exactAllowed()) manager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, intent)
        else manager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, intent)
    }

    fun exactAllowed() = Build.VERSION.SDK_INT < Build.VERSION_CODES.S || manager.canScheduleExactAlarms()

    private suspend fun <T> quietly(block: suspend () -> T): T? = try {
        block()
    } catch (e: CancellationException) {
        throw e
    } catch (_: Exception) {
        null
    }
}

/** The alarm, a restart, an update, a changed clock, or a changed exact alarm permission. */
class AlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val pending = goAsync()
        Graph.scope.launch {
            try {
                // Android ends a receiver at 10 s.
                withTimeoutOrNull(8_000) {
                    Graph.alarms.run()
                    if (intent.action != null) {
                        // No screen is coming that the check should wait for.
                        Graph.engine.listShown()
                        Graph.engine.wake()?.join()
                    }
                }
            } finally {
                pending.finish()
            }
        }
    }
}
