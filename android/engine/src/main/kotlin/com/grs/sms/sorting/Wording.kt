package com.grs.sms.sorting

/** The wording tests of 05 sections 2.3 and 2.4. They decide categories only; no amounts are read here. */
internal object Wording {
    private const val CURRENCY = "(?<![a-z])(?:rs\\.?:?|inr|aed|sgd|usd|gbp|eur|aud|sar|qar|chf|cad|hkd|nzd|rupees?|rupaye)|[₹£€$]|रु\\.?"

    private val OFFER = words(
        "\\boffers?\\b|\\*on |pre-?approved|limit unlocked|redeem|coupon|\\bsale\\b|\\bbonus\\b|cash in|disbursed|" +
            "ready to be credited|supercoins|reward points|exchange your|apply (?:now|:)|आवेदन करें|" +
            // discounts, in figures or words
            "(?<!\\d)\\d{1,3}+ ?% ?(?:\\S{1,8} )?(?:off|instant|discount|cashback|chhoot|की छूट|छूट)|" +
            "-\\d{1,2}+ ?%|flat (?:rs\\.? ?|₹ ?)?\\d|(?:$CURRENCY) ?[\\d,]{1,9}+ off|\\bdiscount\\b|\\bsave up ?to\\b|" +
            "chhoot|छूट|ऑफ[रऱ]|सेल |buy \\d get \\d|" +
            // selling a loan, card or plan
            "\\bloan\\b.{0,40}?(?:apply|awaiting|\\d ?%|आवेदन)|\\b(?:apply|get|instant)\\b.{0,30}?\\bloan\\b|लोन|" +
            "no[- ]cost emi|upgrade to .{0,30}?card|annual fee waived|limit of (?:rs|₹|inr)|" +
            "\\b(?:get|earn|win|enjoy)\\b.{0,30}?cashback|\\bspend\\b.{0,60}?\\b(?:get|earn|win)\\b|" +
            "shop now|order now|register (?:today|now)|free (?:home )?delivery on",
    )
    // Capitals matter here: "code EATWELL" is a promo code, "code shortly" is not.
    private val PROMO_CODE = Regex("(?i:code|promo):? (?=[A-Z0-9]{0,12}?[A-Z]{3})[A-Z0-9]{4,}\\b")

    /** Selling money that has not moved, even when worded as if it had. */
    private val LOAN_PITCH = words("pre-?approved|apply now|\\b(?:apply|get|instant)\\b.{0,40}?\\bloan\\b|\\bloan\\b.{0,40}?\\b(?:offer|apply)\\b")

    private val AMOUNT = words(
        "(?:$CURRENCY) ?\\d|\\d ?(?:(?:eur|rs|inr|rupees?|rupaye)\\b|€|रुपये)|(?:debited|credited) (?:by|for|with) \\d",
    )

    // An account, card or wallet: a word for one followed by a short or masked number, or "your ... account".
    private val NUMBERED = words(
        "(?:(?<![a-z])(?:a/c|a/?cx|ac|acc|acct|account|bank|konto|karte|checking|savings|rekening|cuenta|compte|khat[ae])|" +
            "card|खात[ाे]|कार्ड)(?: ?no\\.?| number)?(?: (?:ending(?: in| with)?|eindigend op))? ?[(:#]? ?" +
            "(?:\\d{0,4}[x*•]+ ?)?\\d{3,6}(?!\\d)",
    )
    private val UNNUMBERED = words(
        "\\d{3}XXX\\d{4}|\\*\\*\\d{4}|wallet|pay balance|your (?:[a-z&]{1,20} ){0,3}(?:account\\b|a/c|card\\b)|" +
            "direct (?:debit|deposit)|\\bvpa\\b|आपके (?:\\S{1,20} ){0,3}(?:खाते|कार्ड)",
    )

    private val EVENT = words(
        "\\b(?:debit|credit(?!\\.? ?card| limit| score)|spent|sent|paid|withdr|purchase|transfer|charged|deducted|used|" +
            "received|deposit|refund|reversed|added|arrived|posted|approved|transaction|txn|returned|bounced|dr\\b|cr\\b|" +
            "kartenzahlung|gutschrift|afschrijving|abbuchung|lastschrift|declined|failed|unsuccessful|statement|" +
            "amount due|total due|imps\\b|neft\\b|rtgs\\b|successful|due\\b|will leave|goes out|bal(?:ance)?\\b|payment of|kharcha|kat (?:gaye|gaya)|jama|" +
            "(?:add|pay) ho)|जमा|निकाल|कट |डेबिट|क्रेडिट|भुगतान|लेनदेन|स्टेटमेंट|बैलेंस|शेष",
    )
    private val COMPLETED = words(
        "(?<!\\bbe )(?<!\\bget )(?:\\b(?:debited|credited|spent|withdrawn|paid|sent|received|deducted|deposited|refunded|" +
            "charged|kat (?:gaye|gaya)|jama|(?:add|pay) ho)\\b|जमा|निकाले|डेबिट|क्रेडिट)(?!\\*| limit)",
    )
    private val NOT_DONE = words("\\b(?:declined|failed|fail ho|unsuccessful)\\b|विफल")

    fun isOffer(text: String) = OFFER.containsMatchIn(text) || PROMO_CODE.containsMatchIn(text)

    /**
     * The caller has already checked for a letter sender or short code. A known bank or wallet header stands in for an
     * account number when the message says the money moved, or failed to.
     */
    fun isTransaction(text: String, knownBank: Boolean): Boolean {
        if (!AMOUNT.containsMatchIn(text)) return false
        val completed = COMPLETED.containsMatchIn(text)
        val numbered = NUMBERED.containsMatchIn(text)
        if (!numbered && LOAN_PITCH.containsMatchIn(text)) return false
        if (!completed && isOffer(text)) return false
        if (numbered || UNNUMBERED.containsMatchIn(text)) return EVENT.containsMatchIn(text)
        return knownBank && (completed || NOT_DONE.containsMatchIn(text))
    }
}
