package com.grs.sms.library

import androidx.sqlite.db.SimpleSQLiteQuery
import com.grs.sms.channel.SearchQuery
import com.grs.sms.data.Db
import com.grs.sms.data.MessageEntity
import com.grs.sms.data.MmsState

/**
 * FTS prefix match with the filters as SQL, newest first, by keyset. An amount is the one filter SQLite can't
 * answer, so those rows are read in batches and checked here.
 */
class Search(private val db: Db) {
    private val messages = db.messages()

    fun page(q: SearchQuery, date: Long, id: Long, limit: Int): List<MessageEntity> {
        if (q.amountFrom == null && q.amountTo == null) return messages.byIds(ids(q, date, id, limit))
        val out = ArrayList<MessageEntity>()
        scan(q, date, id) { found ->
            out += found
            out.size < limit
        }
        return out.take(limit)
    }

    // ponytail: with an amount every candidate is read once to count. A column of amounts if 150 ms is ever missed.
    fun count(q: SearchQuery): Long {
        if (q.amountFrom == null && q.amountTo == null) {
            val (where, args) = where(q)
            return db.query(SimpleSQLiteQuery("SELECT COUNT(*) FROM message m WHERE $where", args.toTypedArray()))
                .use { if (it.moveToFirst()) it.getLong(0) else 0 }
        }
        var n = 0L
        scan(q, Long.MAX_VALUE, Long.MAX_VALUE) { n += it.size; true }
        return n
    }

    private fun scan(q: SearchQuery, fromDate: Long, fromId: Long, take: (List<MessageEntity>) -> Boolean) {
        var date = fromDate
        var id = fromId
        while (true) {
            val batch = messages.byIds(ids(q, date, id, BATCH))
            if (batch.isEmpty()) return
            val bodies = messages.bodies(batch.map { it.id }).associate { it.id to it.body }
            val found = batch.filter { m ->
                amounts(bodies[m.id].orEmpty()).any { it >= (q.amountFrom ?: 0.0) && it <= (q.amountTo ?: Double.MAX_VALUE) }
            }
            if (!take(found) || batch.size < BATCH) return
            date = batch.last().dateMs
            id = batch.last().id
        }
    }

    private fun ids(q: SearchQuery, date: Long, id: Long, limit: Int): List<Long> {
        val (where, args) = where(q)
        val sql = "SELECT m.id FROM message m WHERE $where AND m.date_ms <= ? AND (m.date_ms < ? OR m.id < ?) " +
            "ORDER BY m.date_ms DESC, m.id DESC LIMIT ?"
        return db.query(SimpleSQLiteQuery(sql, (args + listOf<Any>(date, date, id, limit)).toTypedArray())).use { c ->
            buildList { while (c.moveToNext()) add(c.getLong(0)) }
        }
    }

    private fun where(q: SearchQuery): Pair<String, List<Any>> {
        val parts = mutableListOf("1")
        val args = mutableListOf<Any>()
        fun add(sql: String, vararg values: Any) {
            parts += sql
            args.addAll(values)
        }
        match(q.text)?.let { add("m.id IN (SELECT rowid FROM message_fts WHERE message_fts MATCH ?)", it) }
        q.chatId?.let { add("m.chat_id = ?", it) }
        q.fromMs?.let { add("m.date_ms >= ?", it) }
        q.toMs?.let { add("m.date_ms < ?", it) }
        q.simSlot?.let { add("m.sub_id = ?", it) }
        q.chip?.takeIf { it.raw != 0 }?.let { add("m.category = ?", it.raw) }
        q.incoming?.let { add("m.incoming = ?", if (it) 1 else 0) }
        if (q.unread) add("m.read = 0 AND m.incoming = 1")
        if (q.starred) add("m.starred = 1")
        if (q.hasAttachment) add("m.kind = 1 AND m.mms_state = ${MmsState.READY}")
        if (q.hasLink) {
            add("m.id IN (SELECT rowid FROM message_fts WHERE body LIKE '%http://%' OR body LIKE '%https://%' OR body LIKE '%www.%')")
        }
        return parts.joinToString(" AND ") to args
    }

    companion object {
        private const val BATCH = 500
        private val WORD = Regex("[\\p{L}\\p{M}\\p{N}]+")
        private val AMOUNT = Regex("(?i)(?:₹|\\brs\\.?|\\binr)\\s*([\\d,]+(?:\\.\\d+)?)")

        /** Every word as a prefix. Lower case, so that AND, OR and NEAR are only words. Null matches everything. */
        fun match(text: String): String? =
            WORD.findAll(text.lowercase()).map { "${it.value}*" }.joinToString(" ").ifEmpty { null }

        fun amounts(body: String): List<Double> =
            AMOUNT.findAll(body).mapNotNull { it.groupValues[1].replace(",", "").toDoubleOrNull() }.toList()
    }
}
