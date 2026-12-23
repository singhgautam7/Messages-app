package com.grs.sms.delivery

import com.grs.sms.delivery.ParcelStatus.*
import java.time.DateTimeException
import java.time.LocalDate

private const val DAY_MS = 86_400_000L

/** Days since 1970 in the phone's zone. */
internal fun dayOf(ms: Long, offsetMinutes: Int): Long = Math.floorDiv(ms + offsetMinutes * 60_000L, DAY_MS)

private const val MONTH = "(jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)(?:[a-z]{0,6})"
private val HINDI_MONTHS = listOf("जनवरी", "फरवरी", "मार्च", "अप्रैल", "मई", "जून", "जुलाई", "अगस्त", "सितंबर", "अक्टूबर", "नवंबर", "दिसंबर")
private val EN_MONTHS = listOf("jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec")
private val DAY_MONTH = rx("(?<![a-z0-9])(\\d{1,2})(?:st|nd|rd|th)?[ -]?$MONTH\\b")
private val MONTH_DAY = rx("\\b$MONTH\\.? ?(\\d{1,2})(?:st|nd|rd|th)?\\b")
private val HINDI_DATE = rx("(\\d{1,2}) ?(${HINDI_MONTHS.joinToString("|")}|दिसम्बर|नवम्बर|सितम्बर)")
private val NUMERIC = rx("(?<![a-z0-9./-])(\\d{1,2})([./-])(\\d{1,2})(?:\\2(\\d{4}|\\d{2}))?(?![a-z0-9]|[./-]\\d| ?(?:din|days?|business|working|hours?|hrs|am\\b|pm\\b|baje))")
private val ORDINAL = rx("(?<![a-z0-9])(\\d{1,2})(?:(?:st|nd|rd|th)\\b| ?(?:तारीख|tarikh|(?:ko|tak)\\b|को(?![ऀ-ॿ])|तक))")
private val WEEKDAY = rx("\\b(mon|tues?|wed(?:nes)?|thu(?:rs)?|fri|satur|sun)day\\b|\\b(?:by|on) (mon|tue|wed|thu|fri|sat|sun)\\b")
private val TODAY = rx("\\btoday\\b|\\btonight\\b|\\baaj\\b|आज|\\bthis (?:morning|afternoon|evening)\\b|\\d{1,3} ?(?:min|mins|minute|minutes|मिनट)\\b")
private val TOMORROW = rx("\\btomorrow\\b|\\btmrw?\\b|\\bkal\\b|(?<![ऀ-ॿ])कल(?![ऀ-ॿ])")

/** The day the text says the parcel is due, counted from when it was sent. */
internal fun expectedDay(low: String, status: ParcelStatus?, t: ParcelText): Long? {
    if (status in setOf(DELIVERED, CANCELLED, RETURNED, REFUNDED, PICKED_UP, HELD)) return null
    val sent = LocalDate.ofEpochDay(dayOf(t.sentMs, t.offsetMinutes))
    dates(low, sent).lastOrNull()?.let { return it.toEpochDay() }
    return when {
        TOMORROW.containsMatchIn(low) -> sent.toEpochDay() + 1
        status == FAILED -> null
        TODAY.containsMatchIn(low) || status == OUT_FOR_DELIVERY -> sent.toEpochDay()
        else -> weekday(low, sent)
    }
}

/** Every date in the text that can be a due date: not long past, not half a year away. */
private fun dates(low: String, sent: LocalDate): List<LocalDate> {
    val found = sortedMapOf<Int, LocalDate>()
    fun add(at: Int, day: String, month: Int, year: String = "") {
        val d = nearest(day.toInt(), month, year, sent) ?: return
        if (d.toEpochDay() - sent.toEpochDay() in -1..120) found[at] = d
    }
    for (m in DAY_MONTH.findAll(low)) add(m.range.first, m.groupValues[1], EN_MONTHS.indexOf(m.groupValues[2]) + 1)
    for (m in MONTH_DAY.findAll(low)) add(m.range.first, m.groupValues[2], EN_MONTHS.indexOf(m.groupValues[1]) + 1)
    for (m in HINDI_DATE.findAll(low)) {
        val name = m.groupValues[2].replace("म्ब", "ंब")
        add(m.range.first, m.groupValues[1], HINDI_MONTHS.indexOfFirst { fold(it) == name } + 1)
    }
    for (m in NUMERIC.findAll(low)) add(m.range.first, m.groupValues[1], m.groupValues[3].toInt(), m.groupValues[4])
    if (found.isEmpty()) {
        for (m in ORDINAL.findAll(low)) {
            val day = m.groupValues[1].toInt()
            val month = if (day >= sent.dayOfMonth) sent else sent.plusMonths(1)
            if (day in 1..month.lengthOfMonth()) found[m.range.first] = month.withDayOfMonth(day)
        }
    }
    return found.values.toList()
}

private fun nearest(day: Int, month: Int, year: String, sent: LocalDate): LocalDate? = try {
    if (year.isNotEmpty()) {
        LocalDate.of(year.toInt().let { if (it < 100) 2000 + it else it }, month, day)
    } else {
        listOf(sent.year - 1, sent.year, sent.year + 1).map { LocalDate.of(it, month, day) }
            .minBy { kotlin.math.abs(it.toEpochDay() - sent.toEpochDay()) }
    }
} catch (_: DateTimeException) {
    null
}

private fun weekday(low: String, sent: LocalDate): Long? {
    val m = WEEKDAY.find(low) ?: return null
    val name = m.groupValues[1].ifEmpty { m.groupValues[2] }.take(3)
    val target = listOf("mon", "tue", "wed", "thu", "fri", "sat", "sun").indexOf(name) + 1
    return sent.toEpochDay() + Math.floorMod(target - sent.dayOfWeek.value, 7)
}
