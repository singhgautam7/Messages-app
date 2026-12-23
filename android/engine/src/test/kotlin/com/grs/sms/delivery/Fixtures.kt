package com.grs.sms.delivery

import com.grs.sms.Category
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.ZoneOffset

internal const val IST = 330

/** December 2026 in India. */
internal fun at(day: Int, hour: Int = 10, minute: Int = 0, month: Int = 12): Long =
    LocalDateTime.of(2026, month, day, hour, minute).toInstant(ZoneOffset.ofHoursMinutes(5, 30)).toEpochMilli()

internal fun date(day: Int, month: Int = 12, year: Int = 2026) = LocalDate.of(year, month, day).toEpochDay()

internal var nextId = 1000L

internal fun sms(
    body: String,
    sender: String = "VM-LUMORA-S",
    sent: Long = at(20),
    category: Category = Category.DELIVERY,
    contact: Boolean = false,
    id: Long = nextId++,
) = ParcelText(id, sender, body, sent, category, contact, "IN", IST)

internal fun match(vararg texts: ParcelText, now: Long = at(23), overrides: List<Override> = emptyList()) =
    ParcelMatcher.match(texts.toList(), overrides, now)
