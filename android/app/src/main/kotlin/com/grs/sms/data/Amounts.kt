package com.grs.sms.data

import java.math.BigDecimal
import java.math.RoundingMode

private const val NUMBER = "(\\d[\\d,]{0,14}(?:\\.\\d{1,2})?)"

// ponytail: marks people type, and points as decimals. "5 lakh" and "1.234,50" are not understood.
private val BEFORE = Regex("(?i)(?:[₹$£€¥]|(?<![\\p{L}])(?:rs|inr|usd|aed|sgd|aud|cad|gbp|eur)\\b\\.?|रु\\.?|रू\\.?)\\s*$NUMBER")
private val AFTER = Regex("(?i)(?<![\\d.,])$NUMBER\\s*(?:/-|[₹€]|(?:rs|inr|rupees?|rupaye|bucks|dollars?|usd|euros?|pounds?|dirhams?|aed)(?![\\p{L}])|रुपये|रुपए|रु)")

/** Every sum of money a text names, in hundredths, for search. What it was for is the money reader's job. */
fun amountsIn(body: String): Set<Long> =
    sequenceOf(BEFORE, AFTER).flatMap { it.findAll(body) }.mapNotNull { m ->
        m.groupValues[1].replace(",", "").toBigDecimalOrNull()?.multiply(BigDecimal(100))?.setScale(0, RoundingMode.HALF_UP)?.toLong()
    }.toSet()
