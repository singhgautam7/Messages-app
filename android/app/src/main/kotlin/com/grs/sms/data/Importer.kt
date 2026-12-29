package com.grs.sms.data

import android.os.Process
import com.grs.sms.store.SmsStore
import com.grs.sms.store.StoreRow
import com.grs.sms.store.Stored
import java.util.concurrent.Executors
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.asCoroutineDispatcher
import kotlinx.coroutines.withContext
import kotlinx.coroutines.yield

/** Indexes what is already in Android's store (study 08 §5). Resumes from its checkpoint after any kill. */
class Importer(
    private val db: Db,
    private val store: SmsStore,
    private val index: Index,
    private val changes: Changes,
    private val dispatcher: CoroutineDispatcher = low,
    private val batch: Int = 500,
    private val now: () -> Long = System::currentTimeMillis,
) {
    enum class Step { MORE, DONE, FAILED }

    private val state = db.state()
    private var reportedAt = 0L

    /** False when the store couldn't be read. Call again later. */
    suspend fun run(): Boolean = withContext(dispatcher) {
        var step = step()
        while (step == Step.MORE) {
            yield()
            step = step()
        }
        step == Step.DONE
    }

    /** Everything that was in the store at the first run is indexed. */
    suspend fun done(): Boolean = withContext(dispatcher) { value(DONE) == 1L }

    /** One transaction's worth: the first pass, or the next batch going back in time. */
    suspend fun step(): Step = withContext(dispatcher) { next() }

    private suspend fun next(): Step {
        if (value(DONE) == 1L) return Step.DONE
        if (value(FIRST) != 1L) return first()

        val older = KINDS.map { kind ->
            val date = value("import.$kind.date") ?: Long.MAX_VALUE
            val id = value("import.$kind.id") ?: Long.MAX_VALUE
            (store.page(kind, date, id, batch) as? Stored.Ok)?.value ?: return Step.FAILED
        }
        val rows = older.flatten().sortedWith(compareByDescending<StoreRow> { it.dateMs }.thenBy { it.kind }.thenByDescending { it.id })
            .take(batch)
        val total = value(TOTAL)?.toInt() ?: 0
        if (rows.isEmpty()) {
            index.add(emptyList(), checkpoint = mapOf(DONE to 1L, READ_AT to now()))
            report(total, total)
            return Step.DONE
        }
        val done = (value(COUNT)?.toInt() ?: 0) + rows.size
        val checkpoint = mutableMapOf(COUNT to done.toLong())
        for (kind in KINDS) {
            val oldest = rows.lastOrNull { it.kind == kind } ?: continue
            checkpoint["import.$kind.date"] = oldest.dateMs
            checkpoint["import.$kind.id"] = oldest.id
        }
        index.add(rows, replace = false, checkpoint = checkpoint)
        // Not the last word: only the empty batch ends it.
        if (done < total) report(done, total)
        return Step.MORE
    }

    /** The newest message of every conversation, so the list can be drawn at once. */
    private suspend fun first(): Step {
        val lights = KINDS.flatMap { kind ->
            val all = (store.lights(kind) as? Stored.Ok)?.value ?: return Step.FAILED
            all.map { kind to it }
        }
        val newest = lights.sortedByDescending { it.second.dateMs }.distinctBy { it.second.threadId }
        for (part in newest.chunked(batch)) {
            val rows = KINDS.flatMap { kind ->
                val ids = part.filter { it.first == kind }.map { it.second.id }
                (store.rows(kind, ids) as? Stored.Ok)?.value ?: return Step.FAILED
            }
            index.add(rows, replace = false)
        }
        index.add(emptyList(), checkpoint = mapOf(FIRST to 1L, TOTAL to lights.size.toLong()))
        report(0, lights.size)
        return Step.MORE
    }

    private fun value(name: String) = state.value(name)

    /** At most twice a second, and always the end. */
    private fun report(done: Int, total: Int) {
        val at = now()
        if (done < total && at - reportedAt < 500) return
        reportedAt = at
        changes.importing(done, total)
    }

    companion object {
        const val DONE = "import.done"
        const val FIRST = "import.first"

        /** When [DONE] was reached, in ms. Missing where that was before 1.1.0. */
        const val READ_AT = "import.readAt"
        private const val TOTAL = "import.total"
        private const val COUNT = "import.count"
        private val KINDS = listOf(Kind.SMS, Kind.MMS)

        private val low: CoroutineDispatcher by lazy {
            Executors.newSingleThreadExecutor { work ->
                Thread({ Process.setThreadPriority(Process.THREAD_PRIORITY_BACKGROUND); work.run() }, "import")
            }.asCoroutineDispatcher()
        }
    }
}
