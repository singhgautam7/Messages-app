package com.grs.sms.sorting

/** 05 section 2.2 and notes/government.md 3: the sender only, never the body, no fuzzy matching. */
internal object Government {
    /** Indian headers that may arrive as -S or -T. Checked 2026-12-23 against the 2020 TRAI list only. */
    private val LISTED = setOf("INPOST", "MEAXPD", "SMNDMA", "ADHAAR")

    private val OTHER_COUNTRIES = setOf(
        "SG|gov.sg", "SG|POLICE 999", "SG|SCDF 995", "GB|GOV.UK", "GB|HMRC", "US|91040", "US|34381",
    )

    /** Tests add the corpus's invented code here, as "COUNTRY|sender". Empty in the app. */
    val extra = HashSet<String>()

    private val SUFFIX_G = words("[A-Z]{2}-[A-Z0-9]{2,11}-G")
    private val NO_SUFFIX_HYPHENLESS = Regex("[A-Z]{2}(?:${LISTED.joinToString("|")})")

    /** Operators began adding suffixes in May 2025: 2025-06-01 00:00 IST. */
    private const val SUFFIXES_FROM_MS = 1_748_716_200_000L

    fun isSender(address: String, country: String, dateMs: Long): Boolean {
        if (country != "IN") return "$country|$address".let { it in OTHER_COUNTRIES || it in extra }
        // ASCII only, so a look-alike letter never passes a case-insensitive match.
        if (address.any { it.code > 127 }) return false
        if (SUFFIX_G.matches(address)) return true
        val h = Senders.header(address, country)
        return when {
            h.suffix == 'G' -> true
            h.route != null && h.name in LISTED ->
                h.suffix == 'S' || h.suffix == 'T' || (h.suffix == null && dateMs < SUFFIXES_FROM_MS)
            else -> dateMs < SUFFIXES_FROM_MS && NO_SUFFIX_HYPHENLESS.matches(address)
        }
    }
}
