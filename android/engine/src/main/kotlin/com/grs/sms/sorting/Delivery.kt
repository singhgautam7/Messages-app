package com.grs.sms.sorting

/** Rule 10, category only: no parcel is matched or read. */
object Delivery {
    /** A status that is about a parcel by itself. */
    private val STATUS = words(
        "\\b(?:out (?:for|4) delivery|shipped|des?patched|dispatched|in transit|deli?ve?re?d|dlvrd|" +
            "ready (?:for|to) (?:pick ?-?up|collect(?:ion)?)|awaiting collection|delivery (?:has |was )?(?:failed|attempt)|" +
            "(?:attempted|failed) delivery|re-?attempted|could not be delivered|return pick ?-?up|picked up your order|" +
            "expected delivery|stops away|zugestellt)\\b|" +
            "\\bdeliver (?:ho|kar|nahi)|\\bdelivery (?:ho |ke liye nik)|\\b(?:ship|dispatch) ho\\b|" +
            "डिलीवर |डिलीवरी के लिए|शिप (?:हो|कर)|वितरण हेतु",
    )

    /** A status that needs a parcel word too: a meeting is "held", a friend is "arriving". */
    private val WEAK_STATUS = words(
        "\\b(?:ordered|order (?:has been |is )?(?:placed|confirmed)|packed|arriv(?:e[sd]?|ing)|" +
            "(?<!payment )failed|reach(?:es|ed|ing)?(?! your (?:bank|account))|held|on hold|stuck|delay(?:ed)?|late|re-?scheduled|" +
            "on (?:the |its )?way|left (?:our|the)|leaving|approaching|(?:mins?|minutes) away|picked up|collect|posted|" +
            "received\\b.{0,30}?\\bat (?:our|the)|unsuccessful|unavailable|nikal|pah?u?nch\\w{0,6}|aa(?:ye|ya|e)g[ai]|" +
            "aa (?:raha|rahi|gaya)|bhej di(?:ya)?|ra+ste)\\b|भेज |रास्ते|पहु[ंँ]च|निकल|आ(?:एगा|येगा| रहा| गया)",
    )
    private val PARCEL = words(
        "\\b(?:parcel|package|pkg|shipment|courier|consignment|awb|speed post|paket|sendung)\\b|पार्सल|पैकेट|पैकेज",
    )
    private val GOODS = words(
        "\\b(?:order|item|article|cylinder|cheque ?book|(?:debit|credit|atm) card|delivery|return(?:ed)?|saa?man)\\b|" +
            "ऑर्डर|सामान|डिलीवरी",
    )

    /** Bookings and rides stay in Others unless a parcel is named. */
    private val TRAVEL = words("\\b(?:flight|train|bus|pnr|hotel|homestay|check-?in|boarding|trip|ride|seat)\\b|cab\\b")

    private val TRACKING_ID = words(
        "\\b(?:awb|tracking|order|consignment|shipment)(?: (?:id|no\\.?|number))? ?[:#]? ?(?=[a-z-]{0,10}+\\d)[a-z0-9-]{4}",
    )
    private val YOURS = words("(?:\\b(?:your|ur|aapka|aapki|apka)\\b|आपका).{0,40}?(?:order|parcel|package|pkg|shipment|item)")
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
        // Sales wording beside a status: it has to be about a parcel of the reader's.
        return TRACKING_ID.containsMatchIn(text) || YOURS.containsMatchIn(text)
    }
}
