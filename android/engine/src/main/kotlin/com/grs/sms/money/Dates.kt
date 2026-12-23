package com.grs.sms.money

import com.grs.sms.sorting.words
import java.time.LocalDate
import kotlin.math.abs

/** A day written in a text. What "5th", "Friday" or "kal" means depends on whether the thing is done or still to come. */
internal class DateHit(val from: Int, val to: Int, val spelled: Boolean, private val past: LocalDate?, private val coming: LocalDate?) {
    fun day(due: Boolean): LocalDate? = if (due) coming else past
}

/** The one reader of dates for money and trips: every written form, day first unless that is impossible. */
internal object Dates {
    private const val MONTH = "(jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|june?|july?|aug(?:ust)?|sept?(?:ember)?|oct(?:ober)?|nov(?:ember)?|dec(?:ember)?|" +
        "जनवरी|फरवरी|मार्च|अप्रैल|मई|जून|जुलाई|अगस्त|सितंबर|सितम्बर|अक्टूबर|नवंबर|नवम्बर|दिसंबर|दिसम्बर)(?![\\p{L}\\p{M}])"
    private val MONTHS = listOf("jan जनवरी", "feb फरवरी", "mar मार्च", "apr अप्रैल", "may मई", "jun जून", "jul जुलाई", "aug अगस्त", "sep सितंबर सितम्बर", "oct अक्टूबर", "nov नवंबर नवम्बर", "dec दिसंबर दिसम्बर")
    private const val YEAR = "(20\\d\\d|\\d\\d)(?![\\d:.]\\d|\\d)"
    private val ISO = Regex("(?<![\\d./-])(20\\d\\d)([-/:.])(\\d{1,2})\\2(\\d{1,2})(?!\\d)")
    private val NAMED = words("(?<![\\p{L}\\d.,])(\\d{1,2})(?:st|nd|rd|th)?[-/ .,]{0,2}(?:of )?$MONTH(?:[-/ .,']{0,2}$YEAR)?")
    private val MONTH_FIRST = words("(?<![\\p{L}\\d])$MONTH[-/ .]{0,2}(\\d{1,2})(?:st|nd|rd|th)?(?![\\d:]|[.,]\\d)(?:,? ?(20\\d\\d)(?!\\d))?")
    private val NUMERIC = words("(?<![\\p{L}\\d./:-])(\\d{1,2})([-/.])(\\d{1,2})\\2$YEAR(?![/-])")
    private val SHORT = words("(?<![\\p{L}\\d./:-])(?!24/7)(\\d{1,2})[/-](\\d{1,2})(?![\\p{L}\\d]|[./:-]\\d| ?(?:days?|din|hours?|hrs|working|business|months?|baje|am\\b|pm\\b))")
    private val ORDINAL = words("(?<![\\p{L}\\d])(\\d{1,2})(?:(?:st|nd|rd|th)(?!\\p{L})| ?(?:tarikh|tareekh|तारीख))")
    private val WEEKDAY = words("(?<![\\p{L}\\p{M}])(?:(mon|tues|wednes|thurs|fri|satur|sun)day|(?:on|by|before|this|next) (mon|tue|wed|thu|fri|sat|sun)|(som|mangal|budh|guru|shukra|shani|ravi)[vw]a+r|(सोम|मंगल|बुध|गुरु|शुक्र|शनि|रवि)वार)(?![\\p{L}\\p{M}])")
    private val NEAR = words("(?<![\\p{L}\\p{M}])(?:(today|tonight|aaj|आज|heute)|(tomorrow|tmrw|morgen)|(yesterday)|(kal|कल)|(parso|parson|परसों)|(?:in|within) (\\d{1,2}) days?|(\\d{1,2}) (?:din|दिन) (?:mein|me|में))(?![\\p{L}\\p{M}])")

    fun find(text: String, near: LocalDate, country: String): List<DateHit> {
        val found = ArrayList<DateHit>()
        fun add(m: MatchResult, spelled: Boolean, past: LocalDate?, coming: LocalDate? = past) {
            if (found.none { m.range.first < it.to && it.from <= m.range.last }) found += DateHit(m.range.first, m.range.last + 1, spelled, past, coming)
        }
        fun date(y: String, month: Int, day: Int): LocalDate? = runCatching {
            if (y.isNotEmpty()) LocalDate.of(y.toInt().let { if (it < 100) 2000 + it else it }, month, day)
            else (-1..1).map { LocalDate.of(near.year + it, month, day) }.minByOrNull { abs(it.toEpochDay() - near.toEpochDay()) }
        }.getOrNull()
        fun numeric(a: String, b: String, y: String): LocalDate? {
            val dayFirst = date(y, b.toInt(), a.toInt())
            val monthFirst = date(y, a.toInt(), b.toInt())
            return if (country == "US") monthFirst ?: dayFirst else dayFirst ?: monthFirst
        }
        fun month(name: String) = MONTHS.indexOfFirst { m -> m.split(' ').any { name.lowercase().startsWith(it) } } + 1

        for (m in ISO.findAll(text)) add(m, true, date(m.groupValues[1], m.groupValues[3].toInt(), m.groupValues[4].toInt()))
        for (m in NAMED.findAll(text)) add(m, true, date(m.groupValues[3], month(m.groupValues[2]), m.groupValues[1].toInt()) ?: continue)
        for (m in NUMERIC.findAll(text)) add(m, true, numeric(m.groupValues[1], m.groupValues[3], m.groupValues[4]) ?: continue)
        for (m in MONTH_FIRST.findAll(text)) add(m, true, date(m.groupValues[3], month(m.groupValues[1]), m.groupValues[2].toInt()) ?: continue)
        for (m in SHORT.findAll(text)) add(m, true, numeric(m.groupValues[1], m.groupValues[2], "") ?: continue)
        for (m in ORDINAL.findAll(text)) {
            val day = m.groupValues[1].toInt()
            fun on(month: LocalDate) = runCatching { month.withDayOfMonth(day) }.getOrNull()
            val this_ = on(near) ?: continue
            add(m, false, if (this_ <= near) this_ else on(near.minusMonths(1)), if (this_ >= near) this_ else on(near.plusMonths(1)))
        }
        for (m in WEEKDAY.findAll(text)) {
            val name = m.groupValues.drop(1).first { it.isNotEmpty() }.lowercase()
            val at = WEEKDAYS.indexOfFirst { d -> d.split(' ').any { name.startsWith(it) } } + 1
            val ahead = Math.floorMod(at - near.dayOfWeek.value, 7).toLong()
            add(m, false, near.minusDays((7 - ahead) % 7), near.plusDays(ahead))
        }
        for (m in NEAR.findAll(text)) {
            val g = m.groupValues
            val days = (g[6] + g[7]).toLongOrNull()
            when {
                g[1].isNotEmpty() -> add(m, false, near)
                g[2].isNotEmpty() -> add(m, false, null, near.plusDays(1))
                g[3].isNotEmpty() -> add(m, false, near.minusDays(1), null)
                g[4].isNotEmpty() -> add(m, false, near.minusDays(1), near.plusDays(1))
                g[5].isNotEmpty() -> add(m, false, near.minusDays(2), near.plusDays(2))
                days != null -> add(m, false, null, near.plusDays(days))
            }
        }
        return found.sortedBy { it.from }
    }

    private val WEEKDAYS = listOf("mon som सोम", "tue mangal मंगल", "wed budh बुध", "thu guru गुरु", "fri shukra शुक्र", "sat shani शनि", "sun ravi रवि")
}
