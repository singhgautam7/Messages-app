package com.grs.sms.delivery

import com.grs.sms.Category

/** Numbers are stored: never change them. [step] orders the main line. */
enum class ParcelStatus(val id: Int, val step: Int) {
    ORDERED(1, 1), PACKED(2, 2), SHIPPED(3, 3), IN_TRANSIT(4, 4), OUT_FOR_DELIVERY(5, 5), READY_FOR_PICKUP(6, 5), DELIVERED(7, 6),
    DELAYED(8, 0), FAILED(9, 0), HELD(10, 0), CANCELLED(11, 0), RETURNING(12, 0), RETURNED(13, 0),
    PICKUP_SCHEDULED(14, 0), PICKED_UP(15, 0), REFUNDED(16, 0),
}

enum class LinkedBy(val id: Int) { NONE(0), TRACKING(1), ORDER(2), BOTH(3), NAMED(4), SENDER(5), USER(6) }

enum class CardState { OPEN, ASKING, CLOSED, HISTORY }

/** One text as the matcher gets it. Only business senders' texts and the user's own moves reach it as DELIVERY. */
class ParcelText(
    val id: Long,
    val address: String,
    val body: String,
    val sentMs: Long,
    val category: Category,
    val isContact: Boolean,
    val country: String,
    /** Minutes east of UTC where the phone is, for "today", "by 8 PM" and the end of a day. */
    val offsetMinutes: Int,
) {
    override fun toString() = "ParcelText"
}

/** What the user decided. It wins over every rule. Members are text ids, so it survives sorting again. */
sealed interface Override {
    /** This text is not part of the parcel that holds [other]. */
    class Separate(val text: Long, val other: Long) : Override

    class Same(val text: Long, val other: Long) : Override

    /** Marked as delivered or closed at [atMs]. */
    class Closed(val text: Long, val atMs: Long) : Override

    /** "Not yet" to "Did this arrive?". */
    class NotYet(val text: Long, val atMs: Long) : Override
}

class Step(val status: ParcelStatus, val atMs: Long, val texts: List<Long>)

class Parcel(
    /** Every text of it, by sent time. */
    val texts: List<Long>,
    val linkedBy: LinkedBy,
    val status: ParcelStatus,
    val statusMs: Long,
    val steps: List<Step>,
    val state: CardState,
    /** For HISTORY and reopening: which words the card shows. */
    val food: Boolean,
    val tracking: String?,
    val order: String?,
    val shop: String?,
    val courier: String?,
    val item: String?,
    /** Days since 1970 in the phone's zone. */
    val expectedDay: Long?,
    /** In paise or the currency's smallest unit, to pay on delivery. */
    val cashMinor: Long?,
    val cashCurrency: String?,
    val code: String?,
    /** Index into the result list: the parcel this return belongs to. */
    val returnOf: Int?,
    val sameOrderAs: List<Int>,
    /** Cards to ask about: "Same parcel?" */
    val maybeSame: List<Int>,
) {
    override fun toString() = "Parcel"
}
