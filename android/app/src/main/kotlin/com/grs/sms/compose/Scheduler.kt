package com.grs.sms.compose

import com.grs.sms.channel.Result
import com.grs.sms.data.Db
import com.grs.sms.system.Due
import com.grs.sms.system.Moment
import com.grs.sms.system.earliest
import java.util.TimeZone
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext

/**
 * Texts for later. A row is claimed before it goes to the sender, with one client id for good, so it can't go twice.
 * A row whose process died while sending is failed for the user to decide, never sent again.
 */
class Scheduler(
    private val db: Db,
    /** `Sender.send`. */
    private val send: suspend (clientId: String, chatId: Long, text: String, subId: Long) -> Result,
    /** `send.late`. */
    private val late: () -> String,
    /** Something here changed: tell the screens and set the alarm again. */
    private val changed: suspend () -> Unit,
    /** It did not go. [missed]: its time passed and it waits for the user. */
    private val failed: (ScheduledEntity, missed: Boolean) -> Unit,
    private val now: () -> Long = System::currentTimeMillis,
    private val io: CoroutineDispatcher = Dispatchers.IO,
    /** The user or the clock dealt with this row: its notification goes. */
    private val withdraw: (Long) -> Unit = {},
    /** A new row holds this text now: `Index.dropDraft`. */
    private val accepted: suspend (chatId: Long, text: String) -> Unit = { _, _ -> },
) : Due {
    private val dao = db.scheduled()
    private val lock = Mutex()

    private suspend fun <T> locked(block: suspend () -> T): T = withContext(io) { lock.withLock { block() } }

    override suspend fun next(): Moment? = withContext(io) {
        // A row still SENDING at the alarm was left by a process that died.
        val stuck = if (dao.inState(ScheduledState.SENDING).isEmpty()) null else Moment(now() + SLACK_MS)
        earliest(listOf(dao.nextAt()?.let { Moment(it, exact = true) }, stuck))
    }

    override suspend fun run(nowMs: Long) {
        val touched = locked {
            var touched = false
            // Claimed, and the process ended. With a message row it is the sender's business now.
            for (row in dao.inState(ScheduledState.SENDING)) {
                touched = true
                if (db.messages().byClientId(row.clientId) != null || db.messages().byClientId("${row.clientId}#0") != null) {
                    dao.delete(row.id)
                } else {
                    dao.mark(row.id, ScheduledState.FAILED, NOT_SENT)
                    failed(row.copy(error = NOT_SENT), false)
                }
            }
            for (row in dao.inState(ScheduledState.PENDING)) {
                if (row.atMs > nowMs) break
                touched = true
                val behind = nowMs - row.atMs
                val ask = when (late()) {
                    "send" -> false
                    "ask" -> behind > SLACK_MS
                    else -> behind > HOUR_MS
                }
                if (ask) {
                    dao.mark(row.id, ScheduledState.MISSED)
                    failed(row, true)
                } else {
                    fire(row.id)
                }
            }
            touched
        }
        // Not plan(): the alarm calls it after this.
        if (touched) changed()
    }

    /** Under the lock. */
    private suspend fun fire(id: Long): Result {
        if (dao.claim(id) != 1) return Result(false)
        val row = dao.byId(id)!!
        withdraw(id)
        changed() // Sets the alarm, should this process die while sending.
        val result = send(row.clientId, row.chatId, row.text, row.subId.toLong())
        if (result.ok) {
            dao.delete(id)
        } else {
            val error = result.errorId?.removePrefix("E-")?.toIntOrNull() ?: NOT_SENT
            dao.mark(id, ScheduledState.FAILED, error)
            failed(row.copy(error = error), false)
        }
        return result
    }

    suspend fun list(chatId: Long): List<ScheduledEntity> = withContext(io) { dao.list(chatId) }

    /** [id] 0 makes a new one. A time that has passed is refused. */
    suspend fun schedule(id: Long, chatId: Long, text: String, atMs: Long, subId: Int): Result {
        if (text.isBlank() || atMs <= now()) return Result(false, "E-28")
        val saved = locked {
            val zone = TimeZone.getDefault().id
            if (id == 0L) {
                val row = dao.insert(ScheduledEntity(chatId = chatId, text = text, atMs = atMs, zone = zone, subId = subId, createdAt = now()))
                accepted(chatId, text)
                row
            } else {
                id.takeIf { dao.edit(id, text, atMs, zone, subId) == 1 }?.also(withdraw)
            }
        } ?: return Result(false)
        changed()
        return Result(true, id = saved)
    }

    suspend fun delete(id: Long): Result = mark(id, ScheduledState.DELETED)

    /** Undo. One that is overdue by now waits for the user. */
    suspend fun restore(id: Long): Result {
        val row = withContext(io) { dao.byId(id) } ?: return Result(false)
        return mark(id, if (row.atMs <= now()) ScheduledState.MISSED else ScheduledState.PENDING)
    }

    private suspend fun mark(id: Long, state: Int): Result {
        val ok = locked {
            val row = dao.byId(id)
            (row != null && row.state != ScheduledState.SENDING).also { if (it) { dao.mark(id, state); withdraw(id) } }
        }
        if (ok) changed()
        return Result(ok)
    }

    suspend fun sendNow(id: Long): Result {
        val result = locked { fire(id) }
        changed()
        return result
    }

    suspend fun purge() = withContext(io) { dao.purge() }

    private companion object {
        const val NOT_SENT = 33
        const val SLACK_MS = 60_000L
        const val HOUR_MS = 3_600_000L
    }
}
