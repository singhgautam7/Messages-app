package com.grs.sms.library

import androidx.sqlite.db.SimpleSQLiteQuery
import com.grs.sms.channel.SearchQuery
import com.grs.sms.data.Db
import com.grs.sms.data.MessageEntity
import com.grs.sms.data.MmsState
import com.grs.sms.money.MoneySetEntity

/**
 * FTS prefix match with the filters as SQL, newest first, by keyset. Amounts come from
 * `money_txn` and `message_amount`, banks from `money_txn`, tracking IDs from the parcel tables.
 */
class Search(private val db: Db) {
    private val messages = db.messages()

    fun page(q: SearchQuery, date: Long, id: Long, limit: Int): List<MessageEntity> = messages.byIds(ids(q, date, id, limit))

    fun count(q: SearchQuery): Long {
        val (where, args) = where(q)
        return db.query(SimpleSQLiteQuery("SELECT COUNT(*) FROM message m WHERE $where", args.toTypedArray()))
            .use { if (it.moveToFirst()) it.getLong(0) else 0 }
    }

    fun banks(): List<String> = db.query(
        SimpleSQLiteQuery("SELECT DISTINCT $BANK_NAME FROM money_txn t $BANK_SET ORDER BY 1 COLLATE NOCASE"),
    ).use { c -> buildList { while (c.moveToNext()) add(c.getString(0)) } }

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
        if (q.amountFrom != null || q.amountTo != null) {
            // A transaction by the amount the money reader found, or the user's correction of it, so that a balance
            // doesn't match. Any other text by every amount it names.
            val from = q.amountFrom?.let { Math.round(it * 100) } ?: 0L
            val to = q.amountTo?.let { Math.round(it * 100) } ?: Long.MAX_VALUE
            add(
                "m.id IN (SELECT message_id FROM money_txn WHERE ${hundredths("amount", "currency")} BETWEEN ? AND ? " +
                    "AND fingerprint NOT IN (SELECT fingerprint FROM money_edit WHERE amount IS NOT NULL) " +
                    "UNION ALL SELECT t.message_id FROM money_edit e JOIN money_txn t ON t.fingerprint = e.fingerprint " +
                    "WHERE ${hundredths("e.amount", "IFNULL(e.currency, t.currency)")} BETWEEN ? AND ? " +
                    "UNION ALL SELECT message_id FROM message_amount WHERE hundredths BETWEEN ? AND ? " +
                    "AND message_id NOT IN (SELECT message_id FROM money_txn WHERE amount IS NOT NULL))",
                from, to, from, to, from, to,
            )
        }
        q.bank?.let {
            // The name the money screens give it: the user's for the header, else the reader's, else the header.
            add("m.id IN (SELECT t.message_id FROM money_txn t $BANK_SET WHERE $BANK_NAME = ?)", it)
        }
        q.tracking?.let {
            add(
                "m.id IN (SELECT message_id FROM parcel_text WHERE parcel_id IN " +
                    "(SELECT id FROM parcel WHERE instr(REPLACE(REPLACE(UPPER(tracking), ' ', ''), '-', ''), ?) > 0))",
                it.uppercase().replace(" ", "").replace("-", ""),
            )
        }
        if (q.hasLink) {
            add("m.id IN (SELECT rowid FROM message_fts WHERE body LIKE '%http://%' OR body LIKE '%https://%' OR body LIKE '%www.%')")
        }
        return parts.joinToString(" AND ") to args
    }

    companion object {
        private const val BANK_SET = "LEFT JOIN money_set s ON s.type = ${MoneySetEntity.BANK} AND s.k = t.header"
        private const val BANK_NAME = "COALESCE(s.v, t.bank, t.header)"

        /** Amounts are kept in each currency's smallest unit: yen has no decimals, the dinar three. */
        private val PLACES = java.util.Currency.getAvailableCurrencies().groupBy({ it.defaultFractionDigits }, { "'${it.currencyCode}'" })

        private fun hundredths(amount: String, currency: String) =
            "$amount * CASE WHEN $currency IN (${PLACES[0].orEmpty().joinToString()}) THEN 100 " +
                "WHEN $currency IN (${PLACES[3].orEmpty().joinToString()}) THEN 0.1 ELSE 1 END"

        private val WORD = Regex("[\\p{L}\\p{M}\\p{N}]+")

        /** Every word as a prefix. Lower case, so that AND, OR and NEAR are only words. Null matches everything. */
        fun match(text: String): String? =
            WORD.findAll(text.lowercase()).map { "${it.value}*" }.joinToString(" ").ifEmpty { null }
    }
}
