package com.grs.sms.parcels

import androidx.room.withTransaction
import com.grs.sms.Category
import com.grs.sms.data.Db
import com.grs.sms.data.DerivedRow
import com.grs.sms.delivery.CardState
import com.grs.sms.delivery.LinkedBy
import com.grs.sms.delivery.Override
import com.grs.sms.delivery.Parcel
import com.grs.sms.delivery.ParcelMatcher
import com.grs.sms.delivery.ParcelStatus
import com.grs.sms.delivery.ParcelText
import com.grs.sms.parcels.ParcelOverrideEntity.Companion.CLOSED
import com.grs.sms.parcels.ParcelOverrideEntity.Companion.DELIVERED
import com.grs.sms.parcels.ParcelOverrideEntity.Companion.MUTED
import com.grs.sms.parcels.ParcelOverrideEntity.Companion.NOT_YET
import com.grs.sms.parcels.ParcelOverrideEntity.Companion.REOPENED
import com.grs.sms.parcels.ParcelOverrideEntity.Companion.SAME
import com.grs.sms.parcels.ParcelOverrideEntity.Companion.SEPARATE
import java.util.TimeZone
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock

private const val HOUR = 3_600_000L
private const val DAY = 24 * HOUR

/** A return may point to an order from this far back, so older parcels are left as they are. */
private const val FROZEN_AFTER = 120 * DAY
/** A parcel that had a message this recently can still be joined. */
private const val LIVE = 45 * DAY
private const val NEW = -1L
/** Cards only from the last 30 days; anything quieter is history. */
private const val YOUNG = 30 * DAY

/** What the settings say, read each time. */
class ParcelRules(val closeAtOnce: Boolean, val foodHours: Int, val ask: Boolean, val cards: String)

private val CODE_WORDS = Regex("(?i)deliver|parcel|shipment|courier|package|order|डिलीवरी|पार्सल")

/** Which texts the matcher should see. */
internal fun isParcelText(category: Int, isOtp: Boolean, body: String): Boolean = when (category) {
    Category.DELIVERY.id -> true
    Category.TRANSACTIONS.id -> body.contains("refund", ignoreCase = true)
    Category.OTP.id -> isOtp && CODE_WORDS.containsMatchIn(body)
    else -> false
}

/**
 * The matcher's answers in Room, and what the user decides about them. [changed] runs after every write, outside
 * any lock of this class.
 */
class Parcels(
    private val db: () -> Db,
    private val rules: () -> ParcelRules,
    private val changed: suspend () -> Unit = {},
    private val now: () -> Long = System::currentTimeMillis,
    private val zone: () -> TimeZone = TimeZone::getDefault,
) {
    private val lock = Mutex()
    private val dao get() = db().parcels()

    /** Inside the deriver's transaction. */
    fun collect(rows: List<DerivedRow>) {
        val (keep, drop) = rows.partition { it.message.incoming && isParcelText(it.message.category, it.message.isOtp, it.body) }
        drop.map { it.message.id }.chunked(500).forEach(dao::drop)
        // What is already there keeps its parcel, so ids stay when a text is read again.
        val old = keep.map { it.message.id }.associateWith { dao.parcelOf(it) ?: 0L }
        dao.put(keep.map { ParcelTextEntity(it.message.id, it.address, it.country, it.isContact, old.getValue(it.message.id)) })
    }

    fun prune() = dao.pruneTexts()

    suspend fun recompute() {
        lock.withLock { write() }
        changed()
    }

    private suspend fun write() {
        val db = db()
        val dao = db.parcels()
        val at = now()
        val rules = rules()
        val cutoff = at - FROZEN_AFTER
        // Texts from before the cutoff that were never matched: an import or a restore, so nothing is left out.
        val from = if (dao.unseenBefore(cutoff) > 0) Long.MIN_VALUE else cutoff
        val inputs = dao.inputs(from)
        val overrides = dao.overrides()
        val zone = zone()
        val texts = inputs.map { it.text(zone) }
        val decided = decided(inputs, overrides)
        val found = ParcelMatcher.match(texts, decided, at, rules.closeAtOnce, rules.foodHours)
        val printOf = inputs.associate { it.messageId to it.fingerprint }
        val timeOf = inputs.associate { it.messageId to it.atMs }

        // A parcel keeps the id most of its texts had.
        val oldOf = inputs.associate { it.messageId to it.parcelId }
        val pairs = found.flatMapIndexed { i, p ->
            p.texts.mapNotNull { oldOf[it]?.takeIf { id -> id != 0L } }.groupingBy { it }.eachCount().map { (id, n) -> Triple(i, id, n) }
        }.sortedWith(compareByDescending<Triple<Int, Long, Int>> { it.third }.thenBy { it.second }.thenBy { it.first })
        val ids = HashMap<Int, Long>()
        val taken = HashSet<Long>()
        for ((i, id, _) in pairs) if (i !in ids && id !in taken) { ids[i] = id; taken += id }

        db.withTransaction {
            val have = dao.all().associateBy { it.id }
            val rows = found.mapIndexed { i, p ->
                val mine = overrides.filter { it.print in p.texts.mapNotNullTo(HashSet()) { id -> printOf[id] } }
                row(p, mine, ids[i]?.let(have::get), at, zone, rules.foodHours, p.texts.maxOf { timeOf.getValue(it) })
            }
            val stored = rows.mapIndexed { i, r ->
                if (r.id != 0L && r.id in have) r.id.also { dao.update(r) } else dao.insert(r.copy(id = 0))
            }
            found.forEachIndexed { i, p ->
                if (p.maybeSame.isNotEmpty()) dao.update(rows[i].copy(id = stored[i], maybe = p.maybeSame.joinToString(",") { stored[it].toString() }))
            }
            inputs.map { it.messageId }.chunked(500).forEach { dao.assign(it, 0) }
            found.forEachIndexed { i, p -> p.texts.chunked(500).forEach { dao.assign(it, stored[i]) } }
            // Gone: read this time and not in the answer, or left without a text.
            val read = inputs.mapTo(HashSet()) { it.parcelId }
            val kept = stored.toHashSet()
            dao.delete(have.values.filter { it.id !in kept && (it.id in read || dao.textsOf(it.id).isEmpty()) })
        }
    }

    private fun ParcelInput.text(zone: TimeZone) = ParcelText(
        messageId, address, body, atMs, Category.of(category), isContact, country, zone.getOffset(atMs) / 60_000,
    )

    private fun decided(inputs: List<ParcelInput>, overrides: List<ParcelOverrideEntity>): List<Override> {
        val byPrint = inputs.associateBy { it.fingerprint }
        return overrides.mapNotNull { o ->
            val text = byPrint[o.print]?.messageId ?: return@mapNotNull null
            val other = byPrint[o.other]?.messageId
            when (o.kind) {
                SEPARATE -> other?.let { Override.Separate(text, it) }
                SAME -> other?.let { Override.Same(text, it) }
                DELIVERED, CLOSED -> Override.Closed(text, o.atMs)
                NOT_YET -> Override.NotYet(text, o.atMs)
                else -> null
            }
        }
    }

    /**
     * Whether a text that is not stored yet would join a muted parcel. It only reads and matches the live texts, so
     * that the receive path has its answer before the 300 ms plain notification.
     */
    fun joinsMuted(address: String, body: String, atMs: Long, category: Category, isContact: Boolean, country: String): Boolean {
        val overrides = dao.overrides()
        val muted = overrides.filter { it.kind == MUTED }.mapTo(HashSet()) { it.print }
        if (muted.isEmpty()) return false
        val cutoff = now() - LIVE
        val inputs = dao.inputs(cutoff).filter { it.parcelId != 0L || it.atMs >= cutoff }
        val zone = zone()
        // Stored messages have positive ids.
        val new = ParcelText(NEW, address, body, atMs, category, isContact, country, zone.getOffset(atMs) / 60_000)
        val rules = rules()
        val found = ParcelMatcher.match(inputs.map { it.text(zone) } + new, decided(inputs, overrides), now(), rules.closeAtOnce, rules.foodHours)
        val mates = found.firstOrNull { NEW in it.texts }?.texts?.toHashSet() ?: return false
        return inputs.any { it.messageId in mates && it.fingerprint in muted }
    }

    private fun row(p: Parcel, mine: List<ParcelOverrideEntity>, old: ParcelEntity?, at: Long, zone: TimeZone, foodHours: Int, lastMs: Long): ParcelEntity {
        val offset = zone.getOffset(at)
        fun dayStart(day: Long) = day * DAY - offset
        val today = (at + offset) / DAY
        val closing = mine.filter { it.kind == DELIVERED || it.kind == CLOSED }.maxByOrNull { it.atMs }
        val reopened = mine.filter { it.kind == REOPENED }.maxOfOrNull { it.atMs }
        val notYet = mine.filter { it.kind == NOT_YET }.maxOfOrNull { it.atMs }
        var state = p.state
        var status = p.status
        val expected = p.expectedDay
        if (state <= CardState.ASKING && lastMs < at - YOUNG && (expected == null || expected < today)) state = CardState.HISTORY
        if (state == CardState.CLOSED && closing?.kind == DELIVERED) status = ParcelStatus.DELIVERED
        if (reopened != null && state >= CardState.CLOSED && (closing == null || closing.atMs < reopened)) state = CardState.OPEN
        val returnPickup = p.returnOf != null || p.status.step == 0 && p.status in RETURN_LINE
        val next = if (state >= CardState.CLOSED) null else listOfNotNull(
            (lastMs + foodHours * HOUR).takeIf { p.food },
            dayStart((p.statusMs + offset) / DAY + 1).takeIf { p.status in ENDS },
            expected?.let { dayStart(it + 2) } ?: (lastMs + 7 * DAY),
            notYet?.plus(3 * DAY),
            maxOf(lastMs + 21 * DAY, expected?.let { dayStart(it + 3) } ?: 0),
            lastMs + YOUNG,
        ).filter { it > at }.minOrNull()
        return ParcelEntity(
            id = old?.id ?: 0,
            state = state.ordinal,
            status = status.id,
            statusMs = if (status != p.status && closing != null) closing.atMs else p.statusMs,
            lastMs = lastMs,
            closedMs = if (state >= CardState.CLOSED) closing?.atMs ?: p.statusMs else 0,
            food = p.food,
            returnPickup = returnPickup,
            linkedBy = p.linkedBy.id,
            tracking = p.tracking,
            order = p.order,
            shop = p.shop,
            courier = p.courier,
            item = p.item,
            expectedDay = expected,
            cashMinor = p.cashMinor,
            currency = p.cashCurrency,
            code = p.code,
            steps = p.steps.joinToString("|") { "${it.status.id}:${it.atMs}:${it.texts.joinToString(",")}" },
            maybe = "",
            nextMs = next,
            // A card already waiting when it is first made is not announced: that is an import.
            asked = if (old == null) state == CardState.ASKING else old.asked && (notYet == null || state == CardState.ASKING),
        )
    }

    // ── the alarm ──

    fun next(): Long? = dao.next()

    /** Moves cards on, then asks about the quiet ones. [ask] gets each only once. */
    suspend fun run(ask: (Long, String) -> Unit) {
        recompute()
        val rules = rules()
        if (!rules.ask || rules.cards == "none") return
        lock.withLock {
            dao.open().filter { it.state == CardState.ASKING.ordinal && !it.asked && !(rules.cards == "parcels" && it.food) && !muted(it.id) }
                .forEach {
                    ask(it.id, title(it))
                    dao.update(it.copy(asked = true))
                }
        }
    }

    // ── what the user decides ──

    private class Undo(val added: List<ParcelOverrideEntity>, val removed: List<ParcelOverrideEntity>)

    // ponytail: undo lives as long as the process; the snackbar is shorter than that.
    private val undos = LinkedHashMap<Int, Undo>()
    private var token = 0

    fun muted(parcelId: Long): Boolean {
        val prints = dao.textsOf(parcelId).mapTo(HashSet()) { it.fingerprint }
        return dao.overrides().any { it.kind == MUTED && it.print in prints }
    }

    private suspend fun decide(work: (all: List<ParcelOverrideEntity>, add: MutableList<ParcelOverrideEntity>, remove: MutableList<ParcelOverrideEntity>) -> Unit): Int {
        val result = lock.withLock {
            val add = ArrayList<ParcelOverrideEntity>()
            val remove = ArrayList<ParcelOverrideEntity>()
            db().withTransaction {
                work(dao.overrides(), add, remove)
                if (remove.isNotEmpty()) dao.remove(remove)
                add.indices.forEach { add[it] = add[it].copy(id = dao.add(add[it])) }
            }
            add.removeAll { it.id < 0 }
            if (add.isEmpty() && remove.isEmpty()) return@withLock 0
            undos[++token] = Undo(add, remove)
            if (undos.size > 20) undos.remove(undos.keys.first())
            write()
            token
        }
        if (result != 0) changed()
        return result
    }

    suspend fun undo(token: Int) {
        lock.withLock {
            val undo = undos.remove(token) ?: return
            db().withTransaction {
                dao.remove(undo.added)
                undo.removed.forEach { dao.add(it) }
            }
            write()
        }
        changed()
    }

    suspend fun delivered(id: Long) = close(id, DELIVERED)

    suspend fun close(id: Long, kind: Int = CLOSED) = decide { all, add, remove ->
        val texts = dao.textsOf(id)
        val prints = texts.mapTo(HashSet()) { it.fingerprint }
        val first = texts.firstOrNull() ?: return@decide
        remove += all.filter { it.print in prints && it.kind in listOf(DELIVERED, CLOSED, REOPENED, NOT_YET) }
        add += ParcelOverrideEntity(kind = kind, print = first.fingerprint, atMs = now())
    }

    suspend fun reopen(id: Long) = decide { all, add, remove ->
        val texts = dao.textsOf(id)
        val prints = texts.mapTo(HashSet()) { it.fingerprint }
        val first = texts.firstOrNull() ?: return@decide
        remove += all.filter { it.print in prints && it.kind in listOf(DELIVERED, CLOSED, REOPENED) }
        add += ParcelOverrideEntity(kind = REOPENED, print = first.fingerprint, atMs = now())
    }

    suspend fun notYet(id: Long) = decide { all, add, remove ->
        val texts = dao.textsOf(id)
        val prints = texts.mapTo(HashSet()) { it.fingerprint }
        val first = texts.firstOrNull() ?: return@decide
        remove += all.filter { it.print in prints && it.kind == NOT_YET }
        add += ParcelOverrideEntity(kind = NOT_YET, print = first.fingerprint, atMs = now())
    }

    suspend fun mute(id: Long, on: Boolean) = decide { all, add, remove ->
        val texts = dao.textsOf(id)
        val prints = texts.mapTo(HashSet()) { it.fingerprint }
        val first = texts.firstOrNull() ?: return@decide
        val have = all.filter { it.kind == MUTED && it.print in prints }
        if (!on) remove += have else if (have.isEmpty()) add += ParcelOverrideEntity(kind = MUTED, print = first.fingerprint, atMs = now())
    }

    /** The other senders' texts leave; with one sender, the newest text leaves. */
    suspend fun separate(id: Long) = decide { all, add, remove ->
        val texts = dao.textsOf(id)
        if (texts.size < 2) return@decide
        val first = texts.first()
        val gone = texts.filter { it.address != first.address }.ifEmpty { listOf(texts.last()) }
        val prints = texts.mapTo(HashSet()) { it.fingerprint }
        remove += all.filter { it.kind == SAME && it.print in prints && it.other in prints }
        gone.forEach { add += ParcelOverrideEntity(kind = SEPARATE, print = it.fingerprint, other = first.fingerprint, atMs = now()) }
    }

    suspend fun same(id: Long, otherId: Long) = decide { all, add, remove ->
        val a = dao.textsOf(id)
        val b = dao.textsOf(otherId)
        if (a.isEmpty() || b.isEmpty() || id == otherId) return@decide
        val prints = (a + b).mapTo(HashSet()) { it.fingerprint }
        remove += all.filter { it.kind == SEPARATE && it.print in prints && it.other in prints }
        add += ParcelOverrideEntity(kind = SAME, print = a.first().fingerprint, other = b.first().fingerprint, atMs = now())
    }

    suspend fun notSame(id: Long, otherId: Long) = decide { _, add, _ ->
        val a = dao.textsOf(id).firstOrNull() ?: return@decide
        val b = dao.textsOf(otherId).firstOrNull() ?: return@decide
        add += ParcelOverrideEntity(kind = SEPARATE, print = a.fingerprint, other = b.fingerprint, atMs = now())
    }

    companion object {
        private val ENDS = setOf(ParcelStatus.DELIVERED, ParcelStatus.CANCELLED, ParcelStatus.RETURNED, ParcelStatus.REFUNDED)
        private val RETURN_LINE = listOf(ParcelStatus.PICKUP_SCHEDULED, ParcelStatus.PICKED_UP, ParcelStatus.REFUNDED)
    }
}

internal fun statusOf(id: Int) = ParcelStatus.entries.first { it.id == id }

internal fun statusText(id: Int, food: Boolean): String = when (val s = statusOf(id)) {
    ParcelStatus.OUT_FOR_DELIVERY, ParcelStatus.IN_TRANSIT, ParcelStatus.SHIPPED ->
        if (food) "On the way" else mainWords(s)
    else -> mainWords(s)
}

private fun mainWords(s: ParcelStatus) = when (s) {
    ParcelStatus.ORDERED -> "Ordered"
    ParcelStatus.PACKED -> "Packed"
    ParcelStatus.SHIPPED -> "Shipped"
    ParcelStatus.IN_TRANSIT -> "In transit"
    ParcelStatus.OUT_FOR_DELIVERY -> "Out for delivery"
    ParcelStatus.READY_FOR_PICKUP -> "Ready for pickup"
    ParcelStatus.DELIVERED -> "Delivered"
    ParcelStatus.DELAYED -> "Delayed"
    ParcelStatus.FAILED -> "Delivery failed"
    ParcelStatus.HELD -> "Held"
    ParcelStatus.CANCELLED -> "Cancelled"
    ParcelStatus.RETURNING -> "Returning"
    ParcelStatus.RETURNED -> "Returned"
    ParcelStatus.PICKUP_SCHEDULED -> "Pickup booked"
    ParcelStatus.PICKED_UP -> "Picked up"
    ParcelStatus.REFUNDED -> "Refunded"
}

internal fun title(p: ParcelEntity): String {
    val name = p.item ?: (p.shop ?: p.courier)?.let { if (p.food) it else "Parcel from $it" } ?: if (p.food) "Food order" else "Parcel"
    return if (p.returnPickup) "Return pickup: $name" else name
}

internal fun subtitle(p: ParcelEntity): String {
    if (p.food) return if (p.item != null) p.shop ?: "Food order" else "Food order"
    val shop = p.shop
    val courier = p.courier?.takeIf { !it.equals(shop, ignoreCase = true) }
    return if (shop != null && courier != null) "$shop by $courier" else shop ?: courier.orEmpty()
}

/** Steps lit, and how many there are. */
internal fun progress(p: ParcelEntity): Pair<Int, Int> {
    val all = p.steps.split('|').mapNotNull { it.substringBefore(':').toIntOrNull()?.let(::statusOf) } + statusOf(p.status)
    if (p.returnPickup) {
        val done = when {
            ParcelStatus.REFUNDED in all -> 3
            ParcelStatus.PICKED_UP in all -> 2
            else -> 1
        }
        return done to 3
    }
    return maxOf(1, all.maxOf { it.step }) to 6
}

internal fun linkedByName(p: ParcelEntity) = p.linkedBy == LinkedBy.NAMED.id
