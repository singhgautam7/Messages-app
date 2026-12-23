package com.grs.sms.notify

import com.grs.sms.Graph
import com.grs.sms.library.LibraryFeature
import com.grs.sms.money.MoneyLines
import com.grs.sms.parcels.ParcelLines

// Where notifications take what other features know. Each is one line, and a null answer means the plain template.

/** What a bank text says about money. [amount] is shown as it is, without a sign. */
class MoneyLine(
    val amount: String,
    val incoming: Boolean,
    /** "Northway", "XX4821". */
    val bank: String?,
    val account: String?,
    /** Who it went to or came from. */
    val party: String?,
    /** In paise or cents, for the rules' "amount is above". */
    val minor: Long,
    val currency: String,
    /** "UPI". */
    val means: String? = null,
) {
    override fun toString() = "MoneyLine"
}

/** One parcel as its notification shows it. */
class ParcelLine(
    val parcelId: Long,
    /** The item, "Desk lamp". */
    val title: String,
    /** "Out for delivery". */
    val status: String,
    val tracking: String?,
    /** "today before 8 PM". */
    val expected: String?,
    /** Steps done out of [steps]: 6, or 3 for a return pickup. */
    val done: Int,
    val steps: Int = 6,
    val code: String? = null,
    /** Cash to pay. */
    val cash: String? = null,
    /** The message this step came from, as `Notifier.ref` names it, so its plain notification is replaced. */
    val ref: Long = 0,
    val address: String = "",
    val body: String = "",
    val timeMs: Long = 0,
    val chatId: Long = 0,
) {
    override fun toString() = "ParcelLine"
}

/** Null: not a bank text that moved money, or it can't be read. The message's SIM isn't known here. */
fun moneyLine(address: String, body: String, timeMs: Long): MoneyLine? =
    MoneyLines.line(address, body, timeMs, runCatching { Graph.sims.countryIso(Graph.sims.defaultSubId() ?: -1) }.getOrNull()?.ifEmpty { null } ?: "IN")

/** The parcel a message (its index id) belongs to, or null. */
suspend fun parcelLine(messageId: Long): ParcelLine? = ParcelLines.forMessage(messageId)?.line

/** "Mark as delivered", and "Yes, delivered" to "Did this arrive?". */
suspend fun markDelivered(parcelId: Long) = ParcelLines.markDelivered(parcelId)

/** "Not yet" and "Close" on "Did this arrive?". */
suspend fun notArrivedYet(parcelId: Long) = ParcelLines.notYet(parcelId)
suspend fun closeParcel(parcelId: Long) = ParcelLines.close(parcelId)

/** Delete moves to the recycle bin, never for good. Index ids. Null would hide the button. */
val binMessages: (suspend (List<Long>) -> Unit)? = { LibraryFeature.library.deleteMessages(it) }

/** Null would hide Block. */
val blockSender: (suspend (address: String) -> Unit)? = { LibraryFeature.library.blockAddress(it) }
