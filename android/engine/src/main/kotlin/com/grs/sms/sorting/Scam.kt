package com.grs.sms.sorting

/** 05 section 8. A hit only warns. The caller leaves out saved contacts, sent messages and "not a scam" senders. */
internal object Scam {
    // "host.tld/path" is found from its last dot, which keeps the search linear.
    private val LINK = words("https?://|www\\.|(?<=[a-z0-9-])\\.[a-z]{2,24}/")
    // From a mobile number: a threat, money bait or a "fix this" errand.
    private val LURE = words(
        "\\b(?:block(?:ed)?|suspend(?:ed)?|expire[sd]?|kyc|pan|verify|reactivate|disconnect(?:ed|ion)?|refund(?:ed)?|" +
            "won(?!['’])|lucky|lottery|prize|rewards?|gift|free|fees?|penalty|overdue|held|detained|arrest(?:ed)?|police|" +
            "customs|illegal|returned|re-?schedule[d]?|delivery failed|jobs?|earn|loan|by mistake|reversed?|debited|" +
            "claim(?:ed)?|jeet\\w{0,6}|inaam|band ho)\\b|काट|भुगतान|लोन|इनाम|बंद|लॉटरी",
    )
    // Businesses mention fees, rewards and prizes all day, so only account threats and wins count for them.
    private val BUSINESS_LURE = words(
        "\\b(?:kyc|pan|verify|reactivate|blocked|suspended|disconnect(?:ed|ion)?|lottery|prize|won(?!['’]))\\b",
    )
    private val URGENCY = words(
        "\\b(?:today|tonight|now|immediately|urgent(?:ly)?|within \\d{1,3} ?(?:hrs?|hours?)|last chance|final)\\b|तुरंत|आज",
    )
    private val REFUND = words("\\brefund\\b")

    // A number to ring, on either side of the word. Nine digits or more, spaces or hyphens allowed.
    private val CALLBACK = words(
        "(?:\\b(?:call|whatsapp|contact|speak|dial|return to)\\b|कॉल|फोन).{0,30}?(?<!\\d)\\d(?:[ -]?\\d){8}|" +
            "(?<!\\d)\\d(?:[ -]?\\d){8}.{0,30}?(?:\\b(?:call|whatsapp)\\b|कॉल)",
    )

    fun hit(text: String, address: String, country: String, dateMs: Long): Boolean {
        if (Senders.type(address) == Senders.Type.NUMBER) {
            // Urgency is enough beside a link, not beside a number: "call me today" is how people talk.
            if (LINK.containsMatchIn(text)) return LURE.containsMatchIn(text) || URGENCY.containsMatchIn(text)
            return CALLBACK.containsMatchIn(text) && LURE.containsMatchIn(text)
        }
        if (Banks.name(Senders.header(address, country).name, country) != null) return false
        if (Government.isSender(address, country, dateMs)) return false
        if (!LINK.containsMatchIn(text)) return false
        // "Refund" is routine from a business; a refund that must be claimed in a hurry is not.
        return BUSINESS_LURE.containsMatchIn(text) || (REFUND.containsMatchIn(text) && URGENCY.containsMatchIn(text))
    }
}
