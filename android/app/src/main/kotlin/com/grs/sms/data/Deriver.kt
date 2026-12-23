package com.grs.sms.data

import androidx.room.withTransaction
import com.grs.sms.Category
import java.util.concurrent.atomic.AtomicBoolean
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock

/** One message as a [Derived] reads it. */
class DerivedRow(val message: MessageEntity, val address: String, val senderKey: String, val body: String, val isContact: Boolean, val country: String) {
    override fun toString() = "DerivedRow"
}

/** What a feature works out from messages: transactions, parcels. It can always be worked out again. */
interface Derived {
    /**
     * Inside a transaction. [rows] are new, or their category or text changed, so what was derived from them before
     * goes first. A row can come more than once. Newest batches come first during an import.
     */
    fun update(rows: List<DerivedRow>)

    /** Inside a transaction: drop what belongs to messages that are gone. Ids are never used again. */
    fun prune()

    /** After the transaction, when anything was touched: pairing, totals, events. */
    suspend fun settled() {}
}

/**
 * Feeds [Derived]. `message.derived` is 0 until every feature has seen the row, in the same transaction as their
 * tables, so a kill at any point only means doing one batch again.
 */
class Deriver(private val db: Db, private val parts: () -> List<Derived>, private val country: (Int) -> String, private val batch: Int = 300) {
    private val lock = Mutex()
    private val wanted = AtomicBoolean()

    /** Set when messages were deleted. */
    val pruneNext = AtomicBoolean(true)

    /** Works through everything not derived yet. Joins a run in progress. */
    suspend fun run() {
        wanted.set(true)
        lock.withLock {
            var touched = false
            while (wanted.getAndSet(false)) {
                if (pruneNext.getAndSet(false)) {
                    db.withTransaction { parts().forEach { guard { it.prune() } } }
                    touched = true
                }
                while (step()) touched = true
            }
            if (touched) parts().forEach { try { it.settled() } catch (e: CancellationException) { throw e } catch (_: Exception) {} }
        }
    }

    private suspend fun step(): Boolean = db.withTransaction {
        val dao = db.messages()
        val rows = dao.underived(batch)
        if (rows.isEmpty()) return@withTransaction false
        val chats = rows.map { it.chatId }.distinct().mapNotNull { db.chats().byId(it) }.associateBy { it.id }
        val texts = rows.map { m ->
            val chat = chats[m.chatId]
            DerivedRow(
                m, m.author ?: chat?.address.orEmpty(), chat?.senderKey.orEmpty(), dao.body(m.id).orEmpty(),
                chat?.contactName != null && chat.type != SenderType.GROUP, country(m.subId),
            )
        }
        parts().forEach { part -> guard { part.update(texts) } }
        rows.map { it.id }.chunked(500).forEach(dao::markDerived)
        true
    }

    /** One bad message or feature must not stop the others. The message itself is already safe. */
    private fun guard(block: () -> Unit) { try { block() } catch (_: Exception) {} }

    companion object {
        /** Raise when a parser changes: every message is read again. */
        const val VERSION = 1L

        /** Categories worth reading: bookings and bills can sit under any of them. */
        val ALL = Category.entries.map { it.id }
    }
}
