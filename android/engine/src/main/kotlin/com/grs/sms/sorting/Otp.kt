package com.grs.sms.sorting

import com.grs.sms.sorting.Idea.*

/** 05 section 2.1: a short number standing alone, and a word near it that says it is a code or tells you to use it. */
object Otp {
    private const val WINDOW = 90

    // Standing alone: not inside a token, amount, decimal, date or spaced phone number.
    private val SHAPE = Regex(
        "(?:(?<![a-zA-Z\u00C0-\u024F\\p{N}_])|(?<=otp|code|tan|pin))(?<!\\d[.,/:-])(?<!\\d{3,5} )(?:\\d{3}[- ]\\d{3}|\\d{4,8})(?![a-zA-Z\u00C0-\u024F\\p{N}_])" +
            "(?![.,/:-]\\d)(?! \\d{3})(?! ?(?:off\\b|%|points\\b|/-|rs\\b|inr\\b|eur\\b|aed\\b|rupees?\\b|[€₹£元]|درهم|रुपय))",
        RegexOption.IGNORE_CASE,
    )
    /** What stands before a number that is something else: money, an account, a reference, a number to ring or text. */
    private val LABEL = words(
        "(?:[₹$£€¥*•]|\\b(?:rs\\.?:?|inr|aed|sgd|usd|gbp|eur|aud|rm)|xx|\\bending(?: in| with)?|尾号|a/c(?: no\\.?)?|\\bcard|\\baccount|" +
            "(?<!otp |code |pin |verification )\\b(?:ref|refno|no|number|id|order|awb|ticket|token|policy|booking|pnr|bill|invoice|flight|train|trn|docket|shipment|parcel|vehicle|request|pincode)[.:#]?|(?:नंबर|नं\\.?|सं\\.?)|" +
            "\\b(?:sms|send|text|reply|call|dial)(?: (?!otp|code|pin|is\\b)\\w{1,10}){0,2}|\\bstop au|\\b(?:jan|feb|mar|apr|may|june?|july?|aug|sept?|oct|nov|dec)[a-z]{0,6}) ?$",
    )
    /** "Never share your OTP" speaks of codes in general. */
    private val WARNING = words("\\b(?:never|not|don't|dont|no one|nobody|kabhi|won't|mat)\\b.{0,30}?\\b(?:share|asks?|asking|disclose|reveal|give|tell)\\b[^.]{0,20}$")
    private val OTHER_CODE = words("\\b(?:pin|zip|area|ifsc|branch|dress|product|country|swift|promo|coupon|qr|postal|error|gate|door|bar|locker|wifi) ?$")

    private val YEAR = Regex("20[2-4]\\d")

    fun code(body: String): String? = codeIn(Facts(normalise(body), "", ""))

    fun isOtp(body: String): Boolean = code(body) != null

    internal fun codeIn(facts: Facts): String? {
        val text = facts.text
        val words = facts.hits.filter { h -> h.ideas.any { it == OTP || it == CODE || it == PIN || it == USE || it == LOGIN } }
        if (words.isEmpty()) return null
        val general = HashMap<Facts.Hit, Boolean>()
        fun isGeneral(h: Facts.Hit) = general.getOrPut(h) {
            val before = text.substring(maxOf(0, h.from - 60), h.from)
            WARNING.containsMatchIn(before) || (CODE in h.ideas && OTHER_CODE.containsMatchIn(before))
        }

        val numbers = SHAPE.findAll(text).filterNot { LABEL.containsMatchIn(text.substring(maxOf(0, it.range.first - 32), it.range.first)) }.toList()
        // No word for a code ("enter 882190 to finish"): a business tells you to use a number, and there is a use for it.
        val told = !facts.isPerson && !facts.offer && !facts.has(DONE)
        val purpose = facts.has(LOGIN) || (facts.has(USE) && facts.any(RIDER, VISIT, GOODS, PARCEL, MOVE))
        val alone = numbers.size == 1 && !facts.amount && !facts.any(STATE, BILL)

        fun fits(h: Facts.Hit, gap: Int, number: MatchResult): Boolean = when {
            OTP in h.ideas -> gap <= WINDOW && (gap <= 4 || !isGeneral(h))
            CODE in h.ideas -> gap <= WINDOW && !isGeneral(h) && !facts.offer
            PIN in h.ideas -> gap <= WINDOW / 2 && !isGeneral(h) &&
                (facts.any(USE, LOGIN) || (h.to <= number.range.first && number.value.length == 4 && !YEAR.matches(number.value)))
            else -> told && if (USE in h.ideas && gap <= 2) purpose || alone else purpose && alone && gap <= WINDOW / 2
        }

        var best: String? = null
        var bestGap = Int.MAX_VALUE
        var next = 0 // first word not wholly before the current number; both lists are in text order
        for (m in numbers) {
            val from = m.range.first
            while (next < words.size && words[next].to <= from) next++
            // The three nearest on each side are enough, and keep this linear.
            for (i in maxOf(0, next - 3) until minOf(words.size, next + 3)) {
                val h = words[i]
                val gap = if (h.to <= from) from - h.to else h.from - m.range.last - 1
                if (gap < bestGap && fits(h, gap, m)) {
                    bestGap = gap
                    best = m.value.filter { it.isDigit() }
                }
            }
        }
        return best
    }
}
