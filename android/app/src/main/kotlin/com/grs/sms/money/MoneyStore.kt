package com.grs.sms.money

import com.grs.sms.Category
import com.grs.sms.data.Db
import com.grs.sms.data.DerivedRow
import com.grs.sms.sorting.Senders
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.util.concurrent.atomic.AtomicBoolean
import org.json.JSONArray
import org.json.JSONObject

private typealias Set_ = MoneySetEntity.Companion

/** Everything worked out from the stored rows at one moment. */
class Snap(
    /** Oldest first, edits and pairing applied. */
    val rows: List<Row>,
    val txns: Map<Long, MoneyTxnEntity>,
    val settings: AccountSettings,
    val sets: Map<Pair<Int, String>, String>,
    val edits: Map<Long, MoneyEditEntity>,
    val dues: List<Due>,
    /** By the newer row of the two. */
    val gaps: Map<Long, Gap>,
    val stamp: Long,
    val today: Long,
) {
    val byId = rows.associateBy { it.id }
    fun fingerprint(id: Long) = txns[id]?.fingerprint
    override fun toString() = "Snap"
}

fun accountKey(bank: String, ending: String?) = "$bank|${ending.orEmpty()}"
private fun parseKey(s: String) = AccountKey(s.substringBeforeLast('|'), s.substringAfterLast('|').ifEmpty { null })

/** A reminder to post. [key] is stored once it is posted. */
class Reminder(val key: String, val atMs: Long, val title: String, val text: String, val messageId: Long) {
    override fun toString() = "Reminder"
}

/**
 * The money tables, the snapshot over them, and every change the user can make. Blocking calls:
 * never on the main thread.
 */
class MoneyStore(
    private val db: Db,
    private val now: () -> Long = System::currentTimeMillis,
    private val zone: () -> ZoneId = ZoneId::systemDefault,
) {
    private val dao get() = db.money()
    private val dirty = AtomicBoolean(true)
    /** Set by [update], whose transaction is not committed yet. */
    private val touched = AtomicBoolean()
    private var cached: Snap? = null
    private var undoLast: (() -> Unit)? = null

    fun today(): Long = Instant.ofEpochMilli(now()).atZone(zone()).toLocalDate().toEpochDay()

    fun changed() = dirty.set(true)

    /** Inside the deriver's transaction. */
    fun update(rows: List<DerivedRow>) {
        for (row in rows) {
            val m = row.message
            var gone = dao.forget(m.id, m.fingerprint) + dao.forgetTrip(m.id, m.fingerprint)
            // Texts from ordinary numbers are people, not banks.
            if (m.incoming && Senders.type(row.address) != Senders.Type.NUMBER) {
                val input = MoneyText(row.address, row.body, m.dateMs, row.country, Category.of(m.category), m.isOtp, m.scam, zone().id)
                MoneyReader.read(input)?.let { f ->
                    dao.put(
                        MoneyTxnEntity(
                            m.id, m.fingerprint, row.senderKey, row.address, Senders.header(row.address, row.country).name, m.dateMs, m.subId,
                            MoneyLines.means(row.body), f.amount, f.currency, f.direction?.id, f.status.id, f.instrument.id, f.ending,
                            f.mentions.joinToString(","), f.bank, f.bankHint, f.merchant, f.day, f.dueDay, f.reference, f.balance, f.limit,
                            f.minDue, f.totalDue, f.saysFailed, f.print, f.shape,
                        ),
                    )
                    gone++
                }
                TripReader.read(input)?.let { t ->
                    dao.put(MoneyTripEntity(m.id, m.fingerprint, t.kind.id, t.day, t.minute, t.title))
                    gone++
                }
            }
            if (gone > 0) touched.set(true)
        }
    }

    fun prune() {
        if (dao.prune() + dao.pruneTrips() > 0) touched.set(true)
    }

    /** After the deriver's transaction: whether the screens have something new to read. */
    fun settle(): Boolean {
        if (touched.getAndSet(false)) changed()
        return stale()
    }

    /** Whether anything would be different if read again. */
    @Synchronized
    fun stale() = dirty.get() || cached?.let { it.stamp != dao.stamp() || it.today != today() } != false

    @Synchronized
    fun snap(): Snap {
        cached?.takeIf { !stale() }?.let { return it }
        dirty.set(false)
        return build().also { cached = it }
    }

    private fun build(): Snap {
        val stamp = dao.stamp()
        val entities = dao.txns()
        val sets = dao.sets().associate { (it.type to it.k) to it.v }
        val edits = dao.edits().associateBy { it.fingerprint }
        fun of(type: Int) = sets.filterKeys { it.first == type }.mapKeys { it.key.second }
        val settings = AccountSettings(
            bankOfHeader = of(Set_.BANK),
            merged = of(Set_.MERGE).entries.associate { parseKey(it.key) to parseKey(it.value) },
            hidden = of(Set_.HIDDEN).keys.map(::parseKey).toSet(),
            instruments = of(Set_.KIND).entries.associate { (k, v) -> parseKey(k) to Instrument.entries.first { it.id == v.toInt() } },
        )
        val renames = of(Set_.MERCHANT)
        val dueEdits = of(Set_.DUE_EDIT)
        val idOfPrint = entities.associate { it.fingerprint to it.messageId }
        val stored = entities.map { t ->
            val e = edits[t.fingerprint]
            val due = dueEdits[t.fingerprint.toString()]?.split(',')
            val facts = if (due == null) t.facts else t.copy(amount = due[0].toLong(), dueDay = due[1].toLong()).facts
            val renamed = facts.merchant?.let { renames[it.lowercase()] }
            val edit = Edit(
                e?.amount, e?.currency, e?.direction?.let { d -> Direction.entries.first { it.id == d } }, e?.merchant ?: renamed, e?.ending, e?.day,
                e?.status?.let { s -> Status.entries.first { it.id == s } }, e?.excluded == true, e?.notTransaction == true,
                e?.unlinked.orEmpty().split(',').mapNotNull { it.toLongOrNull()?.let(idOfPrint::get) }.toSet(),
            )
            StoredTxn(t.messageId, t.senderKey, t.header, t.timeMs, facts, edit)
        }
        val today = today()
        val rows = Ledger.rows(stored, settings)
        val marked = of(Set_.DUE_STATE).mapNotNull { (k, v) -> idOfPrint[k.toLong()]?.let { id -> id to DueState.entries.first { it.id == v.toInt() } } }.toMap()
        val fixed = dueEdits.keys.mapNotNull { idOfPrint[it.toLong()] }.toSet()
        return Snap(
            rows, entities.associateBy { it.messageId }, settings, sets, edits, Ledger.upcoming(rows, today, marked, fixed),
            Ledger.gaps(rows).associateBy { it.toId }, stamp, today,
        )
    }

    // Changes. Each remembers how to take itself back.

    private fun change(block: () -> Unit) {
        db.runInTransaction(Runnable(block))
        changed()
    }

    @Synchronized
    fun undo() {
        val back = undoLast ?: return
        undoLast = null
        change(back)
    }

    /** Changes one transaction's edit. False when the message is gone. */
    fun editRow(id: Long, rename: Pair<String, String>? = null, block: (MoneyEditEntity) -> MoneyEditEntity) =
        editRows(listOf(id), rename) { _, e -> block(e) }

    /** The same change to several rows, taken back by one undo. */
    fun editRows(ids: List<Long>, rename: Pair<String, String>? = null, block: (Long, MoneyEditEntity) -> MoneyEditEntity): Boolean {
        val prints = ids.mapNotNull { id -> dao.txn(id)?.let { id to it.fingerprint } }
        if (prints.isEmpty()) return false
        change {
            val olds = prints.map { (id, print) ->
                val old = dao.edit(print)
                dao.put(block(id, old ?: MoneyEditEntity(print)).copy(changedAt = now()))
                print to old
            }
            // "All from this name": every text with that merchant, past and future.
            val renamed = rename?.let { (from, to) -> Triple(Set_.MERCHANT, from.lowercase(), dao.set(Set_.MERCHANT, from.lowercase())?.v).also { dao.put(MoneySetEntity(it.first, it.second, to)) } }
            undoLast = {
                olds.forEach { (print, old) -> if (old == null) dao.deleteEdit(print) else dao.put(old.copy(changedAt = now())) }
                renamed?.let(::write)
            }
        }
        return true
    }

    /** Either side can link the pair again, so that takes the mark off both. */
    fun setUnlinked(id: Long, other: Long, on: Boolean): Boolean {
        val print = dao.txn(id)?.fingerprint?.toString() ?: return false
        val otherPrint = dao.txn(other)?.fingerprint?.toString() ?: return false
        return editRows(if (on) listOf(id) else listOf(id, other)) { row, e ->
            val gone = if (row == id) otherPrint else print
            val all = e.unlinked.split(',').filter { it.isNotEmpty() && it != gone } + listOfNotNull(gone.takeIf { on })
            e.copy(unlinked = all.joinToString(","))
        }
    }

    /** Sets or, with a null value, removes. One undo takes all of them back. */
    fun put(changes: List<Triple<Int, String, String?>>) = change {
        val before = changes.map { (type, k, _) -> Triple(type, k, dao.set(type, k)?.v) }
        changes.forEach(::write)
        undoLast = { before.forEach(::write) }
    }

    private fun write(c: Triple<Int, String, String?>) {
        val (type, k, v) = c
        if (v == null) dao.unset(type, k) else dao.put(MoneySetEntity(type, k, v))
    }

    fun put(type: Int, k: String, v: String?) = put(listOf(Triple(type, k, v)))

    fun flag(type: Int, k: String) = dao.set(type, k)?.v

    fun merge(bank: String, ending: String?, into: String?) {
        val from = accountKey(bank, ending)
        val to = accountKey(bank, into)
        if (from == to) return
        // What already pointed at the merged account follows it.
        val followers = dao.sets().filter { it.type == Set_.MERGE && it.v == from }.map { Triple(Set_.MERGE, it.k, to) }
        put(followers + Triple(Set_.MERGE, from, to))
    }

    fun unmerge(bank: String, ending: String?) {
        val target = accountKey(bank, ending)
        put(dao.sets().filter { it.type == Set_.MERGE && it.v == target }.map { Triple<Int, String, String?>(Set_.MERGE, it.k, null) })
    }

    // Reminders

    private fun moment(day: Long, minute: Int): Long = LocalDate.ofEpochDay(day).atStartOfDay(zone()).plusMinutes(minute.toLong()).toInstant().toEpochMilli()

    /**
     * Reminders still to come or due now: the day before a payment at [dueMinute], the evening before a trip. Each stays
     * for a day. One whose moment had passed when the history was first read, at [readAt], is only for a text that came after.
     */
    fun reminders(bills: Boolean, travel: Boolean, dueMinute: Int, readAt: Long = 0): List<Reminder> {
        val snap = snap()
        val day = java.time.format.DateTimeFormatter.ofPattern("EEE d MMM", java.util.Locale.ENGLISH)
        fun date(d: Long) = day.format(LocalDate.ofEpochDay(d))
        val out = ArrayList<Reminder>()
        if (bills) {
            snap.dues.filter { it.state == DueState.OPEN }.forEach { due ->
                val print = snap.fingerprint(due.id) ?: return@forEach
                val whenDue = if (due.dueDay - snap.today <= 0) "today" else "tomorrow"
                out += Reminder(
                    "due:$print", moment(due.dueDay - 1, dueMinute), "${due.payee} due $whenDue",
                    "${MoneyLines.amount(due.amount, due.currency)}. Due ${date(due.dueDay)}", due.id,
                )
            }
        }
        if (travel) {
            // The same journey in two texts is one reminder.
            dao.trips().distinctBy { it.day to it.title }.forEach { t ->
                val time = t.minute?.let { ", %d:%02d %s".format(java.util.Locale.ENGLISH, (it / 60 + 11) % 12 + 1, it % 60, if (it < 720) "AM" else "PM") }.orEmpty()
                val whenGoing = if (t.day - snap.today <= 0) "today" else "tomorrow"
                out += Reminder("trip:${t.fingerprint}", moment(t.day - 1, EVENING), "Your trip is $whenGoing", "${t.title}, ${date(t.day)}$time", t.messageId)
            }
        }
        val now = now()
        fun sent(id: Long) = snap.txns[id]?.timeMs ?: db.messages().byId(id)?.dateMs ?: 0
        return out.filter {
            it.atMs + DAY_MS > now && (it.atMs > readAt || sent(it.messageId) > readAt) && dao.set(Set_.REMINDED, it.key) == null
        }
    }

    fun reminded(key: String) = dao.put(MoneySetEntity(Set_.REMINDED, key, "1"))

    // Backup

    fun save(): JSONObject = JSONObject()
        .put(
            "edits",
            JSONArray(
                dao.edits().map {
                    JSONObject().put("f", it.fingerprint).putOpt("amount", it.amount).putOpt("currency", it.currency).putOpt("direction", it.direction)
                        .putOpt("merchant", it.merchant).putOpt("ending", it.ending).putOpt("day", it.day).putOpt("status", it.status)
                        .put("excluded", it.excluded).put("not", it.notTransaction).put("unlinked", it.unlinked).put("at", it.changedAt)
                },
            ),
        )
        .put("sets", JSONArray(dao.sets().map { JSONObject().put("t", it.type).put("k", it.k).put("v", it.v) }))

    /** A newer edit on this phone wins, and so does a setting already there. */
    fun restore(saved: JSONObject) = change {
        val edits = saved.optJSONArray("edits") ?: JSONArray()
        for (i in 0 until edits.length()) {
            val o = edits.getJSONObject(i)
            fun long(k: String) = if (o.has(k)) o.getLong(k) else null
            fun int(k: String) = if (o.has(k)) o.getInt(k) else null
            fun string(k: String) = if (o.has(k)) o.getString(k) else null
            val new = MoneyEditEntity(
                o.getLong("f"), long("amount"), string("currency"), int("direction"), string("merchant"), string("ending"), long("day"), int("status"),
                o.optBoolean("excluded"), o.optBoolean("not"), o.optString("unlinked"), o.optLong("at"),
            )
            if ((dao.edit(new.fingerprint)?.changedAt ?: -1) < new.changedAt) dao.put(new)
        }
        val sets = saved.optJSONArray("sets") ?: JSONArray()
        for (i in 0 until sets.length()) {
            val o = sets.getJSONObject(i)
            if (dao.set(o.getInt("t"), o.getString("k")) == null) dao.put(MoneySetEntity(o.getInt("t"), o.getString("k"), o.getString("v")))
        }
    }

    companion object {
        /** Evening before a trip. No setting for it. */
        const val EVENING = 18 * 60
        const val DAY_MS = 24 * 60 * 60_000L
    }
}
