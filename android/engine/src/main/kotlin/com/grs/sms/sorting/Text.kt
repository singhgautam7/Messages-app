package com.grs.sms.sorting

import java.text.Normalizer

private val SPACES = Regex("[\\s\\p{Z}]+")

/** The body used for matching only; the stored body is never changed (05 section 1). */
internal fun normalise(body: String): String =
    Normalizer.normalize(body, Normalizer.Form.NFKC).replace(SPACES, " ")

internal fun words(pattern: String) = Regex(pattern, RegexOption.IGNORE_CASE)
