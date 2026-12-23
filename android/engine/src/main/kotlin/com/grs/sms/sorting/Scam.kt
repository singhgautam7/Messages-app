package com.grs.sms.sorting

/** 05 section 8. A hit only warns. The caller leaves out saved contacts, sent messages and "not a scam" senders. */
internal object Scam {
    // "host.tld/path" is found from its last dot, which keeps the search linear.
    private val LINK = words("https?://|www\\.|(?<=[a-z0-9-])\\.[a-z]{2,24}/")
    private val LURE = words(
        "\\b(?:block(?:ed)?|suspend(?:ed)?|expire[sd]?|kyc|pan|verify|reactivate|disconnect(?:ed|ion)?|refund(?:ed)?|won|" +
            "lucky|lottery|prize|rewards?|free|fees?|penalty|held|returned|re-?schedule[d]?|delivery failed|jobs?|earn|" +
            "by mistake|reversed?|debited|claim(?:ed)?)\\b|काट|भुगतान",
    )
    private val URGENCY = words(
        "\\b(?:today|tonight|now|immediately|urgent(?:ly)?|within \\d{1,3} ?(?:hrs?|hours?)|last chance|final)\\b|तुरंत|आज",
    )
    // Nine digits or more, spaces or hyphens allowed, starting within 30 characters of the word.
    private val CALLBACK = words("\\b(?:call|whatsapp|contact|return to)\\b.{0,30}?(?<!\\d)\\d(?:[ -]?\\d){8}")

    fun hit(text: String, address: String, country: String, dateMs: Long): Boolean {
        if (Senders.type(address) == Senders.Type.NUMBER) {
            val link = LINK.containsMatchIn(text)
            if (!link && !CALLBACK.containsMatchIn(text)) return false
            return LURE.containsMatchIn(text) || URGENCY.containsMatchIn(text)
        }
        if (Banks.name(Senders.header(address, country).name, country) != null) return false
        if (Government.isSender(address, country, dateMs)) return false
        return LINK.containsMatchIn(text) && LURE.containsMatchIn(text)
    }
}
