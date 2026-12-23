package com.grs.sms.data

import android.content.ContentResolver
import android.database.ContentObserver
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.provider.Telephony.Sms
import com.grs.sms.store.LightRow
import com.grs.sms.store.SmsStore
import com.grs.sms.store.Stored
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext

/**
 * Keeps the index in step with Android's store (study 08 §6). It only ever removes index rows:
 * what the user decided is keyed by fingerprint and stays.
 */
class Sync(
    private val db: Db,
    private val store: SmsStore,
    private val index: Index,
    private val dispatcher: CoroutineDispatcher = Dispatchers.IO,
    private val now: () -> Long = System::currentTimeMillis,
) {
    /** [ok] false: the store couldn't be read and nothing was removed. [reset]: most of the store is not what it was. */
    class Outcome(val ok: Boolean, val added: Int = 0, val removed: Int = 0, val full: Boolean = false, val reset: Boolean = false)

    private val messages = db.messages()
    private val lock = Mutex()
    private var waiting: Job? = null

    suspend fun quickCheck(): Outcome = withContext(dispatcher) {
        lock.withLock {
            if (db.state().value(Importer.FIRST) != 1L) return@withLock Outcome(true)
            val imported = db.state().value(Importer.DONE) == 1L
            if (imported && now() - (db.state().value(FULL_AT) ?: 0) > DAY) return@withLock full()
            var added = 0
            for (kind in KINDS) {
                val there = (store.stats(kind) as? Stored.Ok)?.value ?: return@withLock Outcome(false)
                var here = messages.stats(kind)
                if (there.maxId > here.maxId) {
                    val new = (store.lights(kind, here.maxId) as? Stored.Ok)?.value ?: return@withLock Outcome(false)
                    added += add(kind, new.map { it.id }) ?: return@withLock Outcome(false)
                    here = messages.stats(kind)
                }
                // While older messages are still coming in, the two are bound to differ.
                val same = here.count == there.count && here.maxId == there.maxId &&
                    here.newestMs == there.newestMs && here.unread == there.unread
                if (imported && !same) return@withLock full()
            }
            Outcome(true, added)
        }
    }

    /** For the role coming back, or a mismatch. */
    suspend fun reconcile(): Outcome = withContext(dispatcher) {
        lock.withLock { if (db.state().value(Importer.DONE) == 1L) full() else Outcome(true) }
    }

    private suspend fun full(): Outcome {
        var added = 0
        var removed = 0
        var reset = false
        val emptied = HashSet<Long>()
        for (kind in KINDS) {
            // The index first: a message that arrives in between is then in the store and not yet "gone".
            val here = messages.lights(kind).associateBy { it.providerId }
            val there: List<LightRow> = (store.lights(kind) as? Stored.Ok)?.value ?: return Outcome(false, added, removed)

            val ids = there.mapTo(HashSet()) { it.id }
            val gone = here.values.filter { it.providerId !in ids }.map { it.id }
            val kept = there.count { here[it.id]?.dateMs == it.dateMs }
            if (here.size >= 10 && kept < here.size / 2) reset = true
            gone.forEach { id -> messages.byId(id)?.let { emptied += it.chatId } }
            index.remove(gone)
            removed += gone.size

            val read = there.filter { here[it.id]?.dateMs != it.dateMs }.map { it.id }
            added += add(kind, read) ?: return Outcome(false, added, removed)

            index.fromStore(
                there.mapNotNull { row ->
                    val old = here[row.id]?.takeIf { it.dateMs == row.dateMs } ?: return@mapNotNull null
                    val readChanged = old.incoming && old.read != row.read
                    val moved = (row.box == Sms.MESSAGE_TYPE_SENT || row.box == Sms.MESSAGE_TYPE_FAILED) && !old.incoming
                    if (readChanged || moved) StoreUpdate(old.id, row.read, row.box) else null
                },
            )

            // The newest are checked by content too, for an id used again within the same millisecond.
            val newest = (store.page(kind, Long.MAX_VALUE, Long.MAX_VALUE, 200) as? Stored.Ok)?.value
                ?: return Outcome(false, added, removed)
            index.add(newest)
        }
        // Only now, as a row read again is removed and added. A chat deleted by another app: its texts for later don't go by
        // themselves, but stay on the Scheduled page, as nobody here chose to delete them.
        emptied.chunked(500).forEach { db.scheduled().park(it, com.grs.sms.compose.ScheduledState.MISSED) }
        db.state().put(SyncStateEntity(FULL_AT, now()))
        return Outcome(true, added, removed, full = true, reset = reset)
    }

    private suspend fun add(kind: Int, ids: List<Long>): Int? {
        for (chunk in ids.asReversed().chunked(500)) {
            val rows = (store.rows(kind, chunk) as? Stored.Ok)?.value ?: return null
            index.add(rows, live = chunk.size == 1)
        }
        return ids.size
    }

    /** For the observer and Android's "provider changed" broadcast: one check, 500 ms after the last call. */
    @Synchronized
    fun changed(scope: CoroutineScope) {
        waiting?.cancel()
        waiting = scope.launch {
            delay(DEBOUNCE)
            // Its own job, so the next change doesn't cancel a check that is running.
            scope.launch { quickCheck() }
        }
    }

    fun watch(resolver: ContentResolver, scope: CoroutineScope): ContentObserver {
        val observer = object : ContentObserver(Handler(Looper.getMainLooper())) {
            override fun onChange(selfChange: Boolean) = changed(scope)
        }
        runCatching { resolver.registerContentObserver(Uri.parse("content://mms-sms/"), true, observer) }
        return observer
    }

    private companion object {
        const val FULL_AT = "sync.full_at"
        const val DAY = 24 * 60 * 60 * 1000L
        const val DEBOUNCE = 500L
        val KINDS = listOf(Kind.SMS, Kind.MMS)
    }
}
