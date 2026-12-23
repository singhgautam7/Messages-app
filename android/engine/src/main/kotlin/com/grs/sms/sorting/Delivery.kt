package com.grs.sms.sorting

/** Rule 10, category only: no parcel is matched or read. */
object Delivery {
    /** Phrases that are about a parcel by themselves. */
    private val STATUS = words(
        "\\b(?:out for delivery|order (?:has been |is )?placed|shipped|dispatched|in transit|delivered|" +
            "ready for (?:pick-?up|collection)|awaiting collection|delivery (?:has )?(?:failed|(?:was )?attempted)|" +
            "(?:attempted|failed) delivery|re-?attempted|could not be delivered|return pick-?up (?:is |has been )?scheduled|" +
            "return (?:has been |was )?picked up|picked up your order|expected delivery|stops away|zugestellt)\\b|" +
            "\\bdeliver (?:ho|kar) (?:gaya|diya)|\\bdelivery (?:ke liye nik|nahi ho)|\\b(?:ship|dispatch) ho (?:gaya|chuka)|" +
            "डिलीवर (?:हो|कर|किया)|डिलीवरी के लिए|शिप (?:हो|कर)",
    )

    /** Phrases that need a parcel word too: a meeting is "held", a friend is "arriving". */
    private val WEAK_STATUS = words(
        "\\b(?:ordered|packed|arriving|arrives|held|delayed|running .{0,20}?late|on (?:the|its) way|reached|" +
            "bhej (?:diya|di)|ra+ste me(?:in)?|pahu?nch)|भेज (?:दिया|दी)|रास्ते में|पहु[ंँ]च",
    )
    private val PARCEL = words("\\b(?:parcel|package|shipment|courier|consignment|awb|paket)\\b|पार्सल|पैकेट")
    private val GOODS = words("\\b(?:order|item|cylinder|cheque ?book|(?:debit|credit) card)\\b|ऑर्डर")

    /** Bookings and rides stay in Others unless a parcel is named. */
    private val TRAVEL = words("\\b(?:flight|train|bus|pnr|hotel|homestay|check-?in|boarding|trip|ride|seat)\\b|cab\\b")

    private val TRACKING_ID = words(
        "\\b(?:awb|tracking|order|consignment|shipment)(?: (?:id|no\\.?|number))? ?[:#]? ?(?=[a-z-]{0,10}+\\d)[a-z0-9-]{5}",
    )
    private val FREE_DELIVERY = words("free (?:home )?delivery")

    fun looksLikeDelivery(body: String, address: String, country: String): Boolean =
        matches(normalise(body), address, country)

    internal fun matches(text: String, address: String, country: String): Boolean {
        if (Senders.type(address) == Senders.Type.NUMBER) return false
        if (Senders.header(address, country).suffix == 'P') return false
        val parcel = PARCEL.containsMatchIn(text)
        val status = STATUS.containsMatchIn(text) ||
            ((parcel || GOODS.containsMatchIn(text)) && WEAK_STATUS.containsMatchIn(text))
        if (!status || (!parcel && TRAVEL.containsMatchIn(text))) return false
        if (!Wording.isOffer(text) && !FREE_DELIVERY.containsMatchIn(text)) return true
        return TRACKING_ID.containsMatchIn(text)
    }
}
