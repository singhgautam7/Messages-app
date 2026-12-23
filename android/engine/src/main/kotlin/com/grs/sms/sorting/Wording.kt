package com.grs.sms.sorting

/** The wording tests of 05 sections 2.3 and 2.4. They decide categories only; no amounts are read here. */
internal object Wording {
    private val OFFER = words(
        "\\boffers?\\b|\\*on |pre-?approved|limit unlocked|redeem|coupon|(?<!\\d)\\d{1,3}+% ?(?:off|instant)|" +
            "flat \\d{1,3}+%|[$₹£€] ?\\d{1,9}+ off|\\bsale\\b|\\bbonus\\b|cash in|disbursed|ready to be credited|" +
            "supercoins|reward points|exchange your|apply (?:now|:)",
    )
    // Capitals matter here: "code EATWELL" is a promo code, "code shortly" is not.
    private val PROMO_CODE = Regex("(?i:code) [A-Z]{4}")

    private val AMOUNT = words(
        "(?:₹|(?<![a-z])(?:rs\\.?|inr|aed|sgd|usd|gbp|eur|aud)|£|€|\\$) ?\\d|\\d ?(?:eur\\b|€)|(?:debited|credited) by \\d",
    )
    private val ACCOUNT = words(
        "\\b(?:a/c|acct?|account|konto|karte|checking|savings)(?: no\\.?)?(?: ending)? ?[x*]*\\d{3,4}\\b|" +
            "card(?: no\\.)?(?: ending)? ?[x*]*\\d{4}|\\d{3}XXX\\d{4}|\\*\\*\\d{4}|a/?cX\\d{4}|(?:bank|ac) x+\\d{3,4}|" +
            "wallet|your (?:\\w{1,30} )?(?:account|card)|direct (?:debit|deposit)",
    )
    private val EVENT = words(
        "\\b(?:debit|credit|spent|sent|paid|withdraw|purchase|transferr?ed|charged|used for|received|deposit|refund|" +
            "reversed|added|arrived|posted|kartenzahlung|gutschrift|declined|failed|unsuccessful|statement|total due|" +
            "will leave|goes out|due on|bal(?:ance)?|payment of)",
    )
    private val COMPLETED = words(
        "(?<!\\bbe )(?<!\\bget )\\b(?:debited|credited|spent|withdrawn|paid|sent|received)\\b(?!\\*| limit)",
    )

    fun isOffer(text: String) = OFFER.containsMatchIn(text) || PROMO_CODE.containsMatchIn(text)

    /** The caller has already checked for a letter sender or short code. */
    fun isTransaction(text: String) = AMOUNT.containsMatchIn(text) && ACCOUNT.containsMatchIn(text) &&
        EVENT.containsMatchIn(text) && (!isOffer(text) || COMPLETED.containsMatchIn(text))
}
