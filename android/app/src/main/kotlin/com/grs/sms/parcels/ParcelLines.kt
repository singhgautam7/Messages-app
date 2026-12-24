package com.grs.sms.parcels

import com.grs.sms.Graph
import com.grs.sms.data.Arrival
import com.grs.sms.data.Db
import com.grs.sms.notify.Notifier
import com.grs.sms.notify.ParcelLine
import com.grs.sms.store.StoreRow
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/** [isNew]: this message is what changed the status, so it is worth showing. */
class ParcelNews(val line: ParcelLine, val isNew: Boolean) {
    override fun toString() = "ParcelNews"
}

/** What notifications need from parcels. */
object ParcelLines {
    /** Null: the message is in no parcel, or that parcel's updates are muted. */
    suspend fun forMessage(messageId: Long): ParcelNews? {
        Graph.derive()
        return withContext(Dispatchers.IO) { read(Graph.db, ParcelsFeature.parcels, messageId, System.currentTimeMillis()) }
    }

    /**
     * Before a new message is announced: is it a text of a muted parcel? Its delivery code and its refund are too,
     * whatever chip they are on.
     */
    fun muted(
        row: StoreRow,
        arrival: Arrival,
        parcels: Parcels = ParcelsFeature.parcels,
        country: (Int) -> String = Graph.sims::countryIso,
    ): Boolean = isParcelText(arrival.category.id, arrival.isOtp, row.body) &&
        parcels.joinsMuted(row.address, row.body, row.dateMs, arrival.category, arrival.contactName != null, country(row.subId))

    internal fun read(db: Db, parcels: Parcels, messageId: Long, now: Long): ParcelNews? {
        val dao = db.parcels()
        val p = dao.parcelOf(messageId)?.takeIf { it != 0L }?.let(dao::byId) ?: return null
        if (parcels.muted(p.id)) return null
        val text = dao.textsOf(p.id).firstOrNull { it.messageId == messageId } ?: return null
        val steps = p.steps.split('|').filter { it.isNotEmpty() }
        val last = steps.lastOrNull()?.substringAfterLast(':')?.split(',')
        val (done, count) = progress(p)
        val line = ParcelLine(
            parcelId = p.id,
            title = title(p),
            status = statusText(p.status, p.food),
            tracking = p.tracking,
            expected = p.expectedDay?.let { expectedText(it, now) },
            done = done,
            steps = count,
            code = p.code,
            cash = p.cashMinor?.let { money(it, p.currency) },
            ref = db.messages().byId(messageId)?.let { Notifier.ref(it.kind, it.providerId) } ?: 0,
            address = text.address,
            body = text.body,
            timeMs = text.atMs,
            chatId = text.chatId,
        )
        return ParcelNews(line, last?.first() == "$messageId")
    }

    /** "Mark as delivered", and "Yes, delivered" to "Did this arrive?". */
    suspend fun markDelivered(parcelId: Long) = after(parcelId) { ParcelsFeature.parcels.delivered(parcelId) }

    suspend fun notYet(parcelId: Long) = after(parcelId) { ParcelsFeature.parcels.notYet(parcelId) }

    suspend fun close(parcelId: Long) = after(parcelId) { ParcelsFeature.parcels.close(parcelId) }

    private suspend fun after(parcelId: Long, work: suspend () -> Unit) {
        withContext(Dispatchers.IO) { work() }
        withdraw(parcelId)
        Graph.alarms.plan()
    }

    fun withdraw(parcelId: Long) {
        Graph.notifier.withdraw("ask:$parcelId")
        Graph.notifier.withdraw("parcel:$parcelId")
    }
}

internal fun expectedText(day: Long, now: Long): String {
    val today = (now + TimeZone.getDefault().getOffset(now)) / 86_400_000
    return when (day) {
        today -> "today"
        today + 1 -> "tomorrow"
        else -> "by " + SimpleDateFormat("EEE d MMM", Locale.getDefault()).apply { timeZone = TimeZone.getTimeZone("UTC") }.format(Date(day * 86_400_000))
    }
}

private fun money(minor: Long, currency: String?): String {
    val amount = if (minor % 100 == 0L) "${minor / 100}" else "%.2f".format(Locale.ROOT, minor / 100.0)
    return if (currency == null || currency == "INR") "₹$amount" else "$currency $amount"
}
