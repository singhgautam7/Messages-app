package com.grs.sms.delivery

import com.grs.sms.delivery.ParcelStatus.*

private const val MINUTE = 60_000L
private const val HOUR = 60 * MINUTE
private const val DAY = 24 * HOUR
private val RETURN_LINE = listOf(PICKUP_SCHEDULED, PICKED_UP, REFUNDED)
private val ENDS = setOf(DELIVERED, CANCELLED, RETURNED, REFUNDED)

internal class Settings(val nowMs: Long, val closeAtOnce: Boolean, val foodHours: Int, val overrides: List<Override>)

/** The status after each text, newest by sent time, as steps. */
private fun steps(card: Card): List<Step> {
    val steps = ArrayList<Step>()
    var status: ParcelStatus? = null
    var at = 0L
    for (f in card.facts) {
        val next = accept(card, status, at, f) ?: continue
        val last = steps.lastOrNull()
        if (last != null && last.status == next && f.text.sentMs - last.atMs < DAY / 2) {
            steps[steps.lastIndex] = Step(next, last.atMs, last.texts + f.text.id)
        } else {
            steps += Step(next, f.text.sentMs, listOf(f.text.id))
        }
        status = next
        at = f.text.sentMs
    }
    return steps
}

/** What this text makes the status, or null when it changes nothing. */
private fun accept(card: Card, was: ParcelStatus?, wasMs: Long, f: Facts): ParcelStatus? {
    var next = f.status ?: return null
    // A code alone says nothing about where the parcel is; one that says it is coming does, and a bank's refund.
    val atDoor = f.text.category == com.grs.sms.Category.OTP && next == OUT_FOR_DELIVERY
    if (f.text.category != com.grs.sms.Category.DELIVERY && next != REFUNDED && !atDoor) return null
    // "Handed to Suresh" may be the rider or the neighbour. A parcel is never closed on a guess: the card asks later.
    if (f.givenToName && next == SHIPPED && was == OUT_FOR_DELIVERY) return null
    if (card.returnCard) {
        if (next == IN_TRANSIT || next == RETURNING || next == SHIPPED || next == DELIVERED) next = PICKED_UP
        return next.takeIf { it == CANCELLED || RETURN_LINE.indexOf(it) >= RETURN_LINE.indexOf(was) && it in RETURN_LINE }
    }
    if (next == REFUNDED) return null
    if (was == null || next == was) return next
    if (was == DELIVERED && next != RETURNING && next != RETURNED) return null
    val soon = f.text.sentMs - wasMs <= 30 * MINUTE
    return next.takeUnless { soon && next.step > 0 && next.step < was.step }
}

internal fun parcel(card: Card, s: Settings, index: Map<Card, Int>): Parcel {
    val steps = steps(card)
    val last = steps.lastOrNull()
    val status = last?.status ?: // A tracking number is given when somebody takes the parcel.
        if (card.returnCard) PICKUP_SCHEDULED else if (card.tracking != null) SHIPPED else ORDERED
    val facts = card.facts
    val expected = facts.lastOrNull { it.expectedDay != null }?.expectedDay
    val food = facts.any { it.food }
    val statusMs = last?.atMs ?: facts.first().text.sentMs
    val state = state(card, s, status, statusMs, expected, food)
    val shop = facts.firstNotNullOfOrNull { f -> f.names.shops.values.firstOrNull { nameKey(it) !in card.couriersSeen() } }
    val courier = facts.firstNotNullOfOrNull { it.names.couriers.values.firstOrNull() }
        ?: facts.firstOrNull { it.tracking != null && it.order == null }?.names?.self
    val self = facts.firstNotNullOfOrNull { f -> f.names.self?.takeIf { it != courier } }
    val cash = facts.lastOrNull { it.cash != null }?.cash
    return Parcel(
        texts = facts.map { it.text.id },
        linkedBy = card.linkedBy,
        status = status,
        statusMs = statusMs,
        steps = steps,
        state = state,
        food = food,
        tracking = card.tracking,
        order = card.order,
        shop = shop ?: self,
        courier = courier,
        item = facts.firstNotNullOfOrNull { it.item },
        expectedDay = expected,
        cashMinor = cash?.minor,
        cashCurrency = cash?.currency,
        code = facts.lastOrNull { it.code != null }?.code?.takeIf { state == CardState.OPEN || state == CardState.ASKING },
        returnOf = card.returnOf?.let(index::get),
        sameOrderAs = index.keys.filter { other ->
            other !== card && !card.returnCard && !other.returnCard && card.order != null && other.order == card.order &&
                other.shops.any { it in card.shops }
        }.map(index::getValue),
        maybeSame = card.maybe.filter { it.tracking == null || card.tracking == null || it.tracking == card.tracking }
            .filterNot { separated(card, it, s.overrides) }.mapNotNull(index::get),
    )
}

private fun Card.couriersSeen(): Set<String> = facts.flatMapTo(HashSet()) { it.names.couriers.keys }

private fun separated(a: Card, b: Card, overrides: List<Override>) = overrides.any { o ->
    o is Override.Separate && a.facts.any { it.text.id == o.text || it.text.id == o.other } &&
        b.facts.any { it.text.id == o.text || it.text.id == o.other }
}

private fun state(card: Card, s: Settings, status: ParcelStatus, statusMs: Long, expected: Long?, food: Boolean): CardState {
    val ids = card.facts.mapTo(HashSet()) { it.text.id }
    val closedAt = s.overrides.filterIsInstance<Override.Closed>().filter { it.text in ids }.maxOfOrNull { it.atMs }
    if (closedAt != null) {
        val reopens = card.facts.any { it.text.sentMs > closedAt && (it.status == FAILED || it.status == HELD) }
        if (!reopens || status in ENDS) return CardState.CLOSED
    }
    val offset = card.facts.last().text.offsetMinutes
    val today = dayOf(s.nowMs, offset)
    val quiet = s.nowMs - card.lastMs
    if (food && quiet >= s.foodHours * HOUR) return CardState.CLOSED
    if (status in ENDS) {
        return if (s.closeAtOnce || today > dayOf(statusMs, offset)) CardState.CLOSED else CardState.OPEN
    }
    if (food) return CardState.OPEN
    if (quiet >= 21 * DAY && (expected == null || today > expected + 2)) return CardState.HISTORY
    val due = if (expected != null) today >= expected + 2 else quiet >= 7 * DAY
    val notYet = s.overrides.filterIsInstance<Override.NotYet>().filter { it.text in ids }.maxOfOrNull { it.atMs }
    val waiting = notYet != null && s.nowMs < notYet + 3 * DAY
    return if (due && !waiting && (!card.returnCard || status == PICKUP_SCHEDULED)) CardState.ASKING else CardState.OPEN
}
