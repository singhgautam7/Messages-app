package com.grs.sms.sorting

/** 05 section 2.1: a code and a keyword within 90 characters of each other. */
object Otp {
    private const val WINDOW = 90

    // Standing alone: not inside a token, decimal, date or spaced phone number.
    private val CODE = Regex(
        "(?:(?<![\\p{L}\\p{N}_])|(?<=otp|code))(?<!\\d[.,/:-])(?<!\\d{4} )(?:\\d{3}-\\d{3}|\\d{4,8})(?![\\p{L}\\p{N}_])" +
            "(?![.,/:-]\\d)(?! \\d{4})(?! ?(?:off\\b|%|points\\b))",
        RegexOption.IGNORE_CASE,
    )
    private val NOT_A_CODE_AFTER = words("(?:[₹$£€*]|\\b(?:rs\\.?:?|inr|aed|sgd|usd|gbp|eur|aud)|xx|\\bending|a/c|\\bcard|" +
        // a number to send something to
        "\\b(?:sms|send|text|reply)(?: \\w{1,10}){0,2} to|\\bstop au) ?$")
    // Letters may not touch the word, digits may ("OTP482019").
    private val KEYWORD = words(
        "(?<!\\p{L})(?:otp|one[- ]time (?:password|passcode|pin)|verification code|netcode|passcode|tan|code|to log ?in|" +
            "(?:bestätigungs|sicherheits|anmelde|verifizierungs|einmal)(?:code|kennwort|passwort))(?!\\p{L})|" +
            "ओ\\.?टी\\.?पी|कोड",
    )

    fun code(body: String): String? = codeIn(normalise(body))

    fun isOtp(body: String): Boolean = code(body) != null

    /** The digits of the code nearest to a keyword, or null. [text] is already normalised. */
    internal fun codeIn(text: String): String? {
        val keywords = KEYWORD.findAll(text).map { it.range }.toList()
        if (keywords.isEmpty()) return null
        var best: String? = null
        var bestGap = WINDOW + 1
        var next = 0 // first keyword not wholly before the current code; both lists are in text order
        for (m in CODE.findAll(text)) {
            val from = m.range.first
            if (NOT_A_CODE_AFTER.containsMatchIn(text.substring(maxOf(0, from - 32), from))) continue
            while (next < keywords.size && keywords[next].last < from) next++
            var gap = if (next > 0) from - keywords[next - 1].last - 1 else Int.MAX_VALUE
            if (next < keywords.size) gap = minOf(gap, keywords[next].first - m.range.last - 1)
            if (gap < bestGap) {
                bestGap = gap
                best = m.value.replace("-", "")
            }
        }
        return best
    }
}
