package com.grs.sms.parcels

import com.grs.sms.Graph
import com.grs.sms.channel.parcels.ParcelsAction
import com.grs.sms.channel.parcels.ParcelsApi
import com.grs.sms.channel.parcels.ParcelsCard
import com.grs.sms.channel.parcels.ParcelsDetails
import com.grs.sms.channel.parcels.ParcelsLine
import com.grs.sms.channel.parcels.ParcelsState
import com.grs.sms.channel.parcels.ParcelsStep
import com.grs.sms.data.Db
import com.grs.sms.delivery.CardState
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

private val LINK = Regex("(?i)\\b(https?://\\S+|(?:[a-z0-9-]+\\.)+[a-z]{2,}/\\S*)")

internal fun linkIn(body: String): String? = LINK.find(body)?.value?.trimEnd('.', ',', ')', ';', ':', '!')

class ParcelsApiImpl(
    private val db: Db,
    private val parcels: Parcels,
    private val settled: suspend () -> Unit = { Graph.alarms.plan() },
    private val withdraw: (Long) -> Unit = ParcelLines::withdraw,
    private val rules: () -> Pair<String, Boolean> = { Graph.settings.string("delivery.cards") to Graph.settings.bool("delivery.askArrived") },
) : ParcelsApi {
    private val dao get() = db.parcels()

    private suspend fun <T> io(block: suspend () -> T): T = withContext(Dispatchers.IO) { block() }

    /** What a list needs. [full] adds what only an open card shows. */
    private fun card(p: ParcelEntity, full: Boolean = true): ParcelsCard {
        val texts = dao.textsOf(p.id)
        val newest = texts.lastOrNull()
        val (done, steps) = progress(p)
        val senders = texts.mapTo(HashSet()) { it.address }.size
        val other = if (full && p.maybe.isNotEmpty()) {
            p.maybe.split(',').firstNotNullOfOrNull { id -> dao.byId(id.toLong())?.takeIf { it.state <= CardState.ASKING.ordinal } }
        } else {
            null
        }
        val state = if (p.state == CardState.ASKING.ordinal && !rules().second) CardState.OPEN.ordinal else p.state
        return ParcelsCard(
            id = p.id,
            title = title(p),
            subtitle = subtitle(p),
            state = ParcelsState.ofRaw(state)!!,
            status = p.status.toLong(),
            statusText = statusText(p.status, p.food),
            statusMs = p.statusMs,
            lastMs = p.lastMs,
            closedMs = p.closedMs,
            done = done.toLong(),
            steps = steps.toLong(),
            expectedDay = p.expectedDay,
            code = p.code,
            cashMinor = p.cashMinor,
            currency = p.currency,
            tracking = p.tracking,
            order = p.order,
            shop = p.shop,
            link = if (full) texts.asReversed().firstNotNullOfOrNull { linkIn(it.body) } else null,
            senders = if (senders < 2) null else listOfNotNull(p.shop, p.courier).distinctBy { it.lowercase() }.takeIf { it.size > 1 }?.joinToString(" and "),
            linked = linkedByName(p) && senders > 1,
            food = p.food,
            muted = full && parcels.muted(p.id),
            texts = texts.size.toLong(),
            senderCount = senders.toLong(),
            chatId = newest?.chatId ?: 0,
            messageId = newest?.messageId ?: 0,
            maybeId = other?.id,
            maybeText = other?.let { o ->
                val who = o.courier ?: o.shop ?: "Another sender"
                if (o.tracking != null) "$who also has a parcel for you, ${o.tracking}." else "$who also has a parcel for you."
            },
        )
    }

    private fun openRows(): List<ParcelEntity> = when (rules().first) {
        "none" -> emptyList()
        "parcels" -> dao.open().filterNot { it.food }
        else -> dao.open()
    }

    override suspend fun open(): List<ParcelsCard> = io { openRows().map { card(it) } }

    override suspend fun closed(beforeMs: Long?, beforeId: Long?, limit: Long): List<ParcelsCard> = io {
        dao.closed(beforeMs ?: Long.MAX_VALUE, beforeId ?: Long.MAX_VALUE, limit.toInt()).map { card(it, full = false) }
    }

    override suspend fun details(id: Long): ParcelsDetails? = io {
        val p = dao.byId(id) ?: return@io null
        val texts = dao.textsOf(id).associateBy { it.messageId }
        val timeline = p.steps.split('|').filter { it.isNotEmpty() }.asReversed().mapNotNull { step ->
            val (status, at, ids) = step.split(':')
            val text = ids.split(',').mapNotNull { texts[it.toLong()] }.lastOrNull() ?: return@mapNotNull null
            ParcelsStep(statusText(status.toInt(), p.food), at.toLong(), text.body, text.address, text.chatId, text.messageId)
        }
        ParcelsDetails(card(p), timeline)
    }

    override suspend fun line(messageId: Long): ParcelsLine? = io {
        val p = dao.parcelOf(messageId)?.let(dao::byId) ?: return@io null
        val step = p.steps.split('|').firstOrNull { s -> s.substringAfterLast(':').split(',').any { it == "$messageId" } } ?: return@io null
        val (status, at) = step.split(':')
        ParcelsLine(p.id, statusText(status.toInt(), p.food), p.item ?: title(p), p.expectedDay, at.toLong())
    }

    private suspend fun done(token: Int): Long {
        if (token != 0) settled()
        return token.toLong()
    }

    override suspend fun act(id: Long, action: ParcelsAction): Long = io {
        done(
            when (action) {
                ParcelsAction.DELIVERED -> parcels.delivered(id).also { withdraw(id) }
                ParcelsAction.CLOSE -> parcels.close(id).also { withdraw(id) }
                ParcelsAction.REOPEN -> parcels.reopen(id)
                ParcelsAction.SEPARATE -> parcels.separate(id)
                ParcelsAction.MUTE -> parcels.mute(id, true)
                ParcelsAction.UNMUTE -> parcels.mute(id, false)
                ParcelsAction.NOT_YET -> parcels.notYet(id).also { withdraw(id) }
            },
        )
    }

    override suspend fun same(id: Long, otherId: Long): Long = io { done(parcels.same(id, otherId)) }

    override suspend fun notSame(id: Long, otherId: Long): Long = io { done(parcels.notSame(id, otherId)) }

    override suspend fun candidates(id: Long): List<ParcelsCard> = io {
        // ponytail: the open ones and the last few closed, not a search over all history.
        (openRows() + dao.closed(Long.MAX_VALUE, Long.MAX_VALUE, 10)).filter { it.id != id }.map { card(it, full = false) }
    }

    override suspend fun undo(token: Long) = io {
        parcels.undo(token.toInt())
        settled()
    }
}
