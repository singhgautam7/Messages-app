package com.grs.sms.delivery

import com.grs.sms.delivery.ParcelStatus.*

/** A wording of one status. [fact] false: the words are about the future by nature, so "will" doesn't block them. */
private class Wording(val status: ParcelStatus, pattern: String, val fact: Boolean = true, val onReturn: Boolean? = null) {
    val regex = rx(pattern)
}

private const val PLACE = "hub|centre|center|facility|gateway|warehouse|city|sheher|shehar|sorting|depot|post office|शहर|केंद्र|सेंटर|हब|डाकघर"
private const val SOFAR = "(?:ho |kar |kiya |diya |कर |हो |किया )?"
private const val DONE = "(?:gaya|gayi|gaye|diya|diye|di|chuka|chuki|hai|hua|गया|गई|गए|दिया|दिए|दी|चुका|चुकी|है|हुआ|हुई)"

/** The wordings of each status, English, Hinglish and Hindi. */
private val WORDINGS = listOf(
    Wording(CANCELLED, "(?<!to )(?<!can )\\bcancell?ed\\b|\\bcancel (?:kar|ho|hua|karna pada)|रद्द"),
    Wording(REFUNDED, "\\brefunded\\b|\\brefund\\b.{0,40}?\\b(?:initiated|processed|credited|issued|completed)\\b|\\bas (?:a )?refund\\b|" +
        "\\b(?:credited|processed|initiated)\\b.{0,30}?\\brefund\\b|रिफंड.{0,20}?(?:कर दिया|हो गया|जमा)|पैसे वापस कर दि|\\bpaisa wapas (?:aa|ho) ga|\\brefund\\b.{0,30}?\\bjama\\b"),
    Wording(RETURNED, "(?<!being )\\breturned to (?:the )?(?:seller|sender|shipper|origin)|\\bhas been returned\\b|\\brto delivered\\b|विक्रेता को लौटा"),
    Wording(RETURNING, "\\brto\\b|\\breturn(?:ing)? to (?:the )?(?:origin|seller|sender)|\\bbeing returned\\b|\\bway back\\b|\\bback to (?:the )?(?:seller|sender)|" +
        "\\bwapas bhej|वापस भेज", onReturn = null),
    Wording(PICKED_UP, "\\bpicked ?up\\b(?! (?:on|by) )|\\bpick ?up (?:complete|done|successful)|\\bcollected\\b|\\ble liya\\b|\\bpick ho ga|ले लिया|पिकअप हो ग", onReturn = true),
    Wording(PICKUP_SCHEDULED, "\\bpick[ -]?up\\b|\\bwill (?:be )?(?:pick|collect)|\\breturn (?:request|rma)\\b.{0,40}?(?:accept|approv|receiv|book|mil|creat|regist)|" +
        "\\brma\\b.{0,40}?approv|पिकअप|रिटर्न.{0,30}?(?:स्वीकार|दर्ज)", fact = false, onReturn = true),
    Wording(FAILED, "\\b(?:could ?n[o']t|could not|cannot|can't|unable to|was ?n[o']t|was not|not) (?:be )?deli?ve?r|\\bundelivered\\b|" +
        "\\b(?:delivery|attempt)\\b.{0,20}?\\b(?:failed|unsuccessful)\\b|\\b(?:failed|unsuccessful) (?:delivery|attempt)|\\bmissed you\\b|\\bdelivery attempted\\b|\\b(?:customer|recipient|consignee) (?:was )?(?:not available|unavailable)\\b|" +
        "\\bdeli?ve?r(?:y)? nahi\\b|डिलीवर(?:ी)? नहीं|वितरण नहीं|डिलीवरी (?:विफल|असफल)"),
    Wording(HELD, "(?<!with)\\bheld\\b(?! for (?:pick|collect))|\\bon hold\\b|\\bstuck\\b|\\bruk[ai] (?:hai|hua)\\b|\\brok[ai] (?:gaya|gayi|hai)|रोक[ाी]? (?:गया|गई|लिया)|रुक[ाी] (?:हुआ|हुई|है)"),
    Wording(DELAYED, "(?<!for )(?<!any )(?<!no )(?<!कोई )(?:\\bdelayed\\b|\\bdelay\\b(?! alert: no))|\\brunning (?:late|behind)\\b|\\btaking longer\\b|\\bre-?scheduled\\b|" +
        "\\blate ho\\b|\\bderi (?:hai|ho)|देरी|विलंब"),
    Wording(READY_FOR_PICKUP, "\\bready (?:for|to) (?:pick ?-?up|collect(?:ion)?|be (?:picked|collected))|\\bawaiting (?:your )?(?:collection|pick ?up)|" +
        "\\bwaiting (?:at|for you)\\b|\\bin locker\\b|\\b(?:delivered|dropped) (?:to|in|at) (?:the |your )?locker|\\bcollect (?:it|your|within|from|before|by)\\b|" +
        "\\bcounter (?:pe|par) (?:rakha|ready)|\\ble (?:jaa?yein|jaa?o|jaiye)\\b|काउंटर से ले|लेने के लिए तैयार|पिकअप के लिए तैयार|(?:काउंटर|लॉकर) (?:पर|में) रखा"),
    Wording(DELIVERED, "(?<!be )\\b(?:delivered|dlvd|dlvrd|delvd)\\b(?! status)(?! tomorrow)(?! (?:by|before|within) (?:\\d|today|tomorrow|mon|tue|wed|thu|fri|sat|sun|end))|" +
        "\\bdelivery (?:is |has been )?(?:complete|completed|successful|done)\\b|\\bhanded (?:over )?(?:[a-z0-9-]{4,20} )?(?:at your|to (?:you|the security|security|reception|your|neighbou?r|guard))|" +
        "\\b(?:was|been) handed over\\b(?! to)|^handed over\\b(?! to)|\\bhandover ho|\\bdropped (?:it )?off\\b|\\bleft (?:it )?(?:at|with) (?:your|the) |\\breceived by\\b|\\breached you\\b|" +
        "\\bcollected (?:from|at) (?:the )?(?:counter|locker|store)|\\b(?:parcel|package|order) (?:has been |was )?collected\\b|\\benjoy your meal\\b|" +
        "\\bdeli?ve?r(?:y)? (?:ho |kar )$DONE|\\bde diya (?:gaya|hai)|(?:aapko|apko).{0,15}?mil ga|\\bpah?u?n[cg]h? ?(?:gaya|gayi|gaye|chuka)\\b(?!.{0,20}(?:$PLACE))(?<!(?:$PLACE).{0,30})|" +
        "(?<!(?:$PLACE).{0,30})पहुंच (?:गया|गई|चुका|चुकी)|डिलीवर $SOFAR$DONE|डिलीवरी हो ग|वितरित $SOFAR$DONE|सौंप (?:दिया|दी|दिए)|दे दिया गया|पहुंचा (?:दिया|दी|दिए)|पहुंचाया (?:जा चुका|गया)|आपको.{0,15}?मिल (?:गया|गई|गए|चुका)"),
    Wording(DELIVERED, "आपको.{0,15}?मिल (?:गया|गई|गए) (?:होगा|होगी|होंगे)", fact = false),
    Wording(OUT_FOR_DELIVERY, "\\bout (?:for|4) deli?ve?ry\\b|\\bofd\\b|\\bout with\\b|\\bis (?:also )?out\\b|\\bout (?:again|today)\\b|\\bon (?:our|the) (?:bike|van)\\b|" +
        "\\bwith (?:our|the) (?:rider|agent|delivery)|\\b(?:assigned to|with) (?:a )?delivery (?:agent|partner|boy|executive)|\\bon the road\\b|\\bstops? away\\b|" +
        "\\b(?:reaching|arriving|there) in \\d{1,3} ?min|\\b\\d{1,3} ?(?:min|mins|minute|minutes) (?:away|me\\b|mein\\b)|\\bdelivery (?:ke liye|pe|par)\\b|\\bdobara nik|" +
        "\\bout in your area\\b|^(?:today|aaj|आज) ?:$|\\bkeep\\b.{0,30}\\bready\\b|\\bcash ready\\b|नकद तैयार|डिलीवरी के लिए (?:निकल|रवाना)|कर्मचारी निकल|\\d{1,3} मिनट में"),
    Wording(IN_TRANSIT, "\\bin[ -]transit\\b|\\b(?:reached|arrived|received)\\b.{0,30}?(?:$PLACE)|\\b(?:$PLACE) (?:pe |par )?pah?u?n[cg]h|\\b(?:$PLACE)\\b.{0,30}?\\baa (?:chuka|gaya)|" +
        "\\bcleared\\b.{0,20}?(?:$PLACE|customs)|\\breleased (?:by|from) customs|\\bclearance ho|\\bis moving\\b|\\bmoving to\\b|^scan\\b|\\bhas your (?:shipment|parcel|package)\\b|" +
        "\\b(?-i:left) (?!our|the|at|it|with|a |your)[a-z]+$|\\baage rawana|रास्ते में|पहुंच (?:गया|गई|चुका|चुकी)|(?<!आप तक )पहुंचा(?![ऀ-ॿ])(?! (?:दि|जाए))|\\bpah?u?n[cg]h? ?(?:gaya|gayi)\\b"),
    Wording(SHIPPED, "\\bshipped\\b|\\bdes?patched\\b|\\bdispatched\\b|\\bon (?:the|its|it's) (?:way|move)\\b|\\bhanded (?:over )?to\\b|\\b(?:is|are) with [a-z]+ now\\b|\\bsent (?:by|via|with)\\b|" +
        "\\bposted\\b|\\btravell?ing\\b|\\bleft (?:our|the)\\b|\\bpicked up (?:from|by|your|the)\\b|\\b(?:consignment|article|item|parcel|shipment)\\b.{0,30}\\bbooked\\b|\\bpick (?:kar|up kar) liya|\\b(?:ship|dispatch) (?:ho|kar) |\\bnikal (?:chuka|gaya|chuki|gayi)|\\bnikla hai|" +
        "\\bbhej (?:diy|di|dia)|\\bra+ste (?:me|mein)\\b|भेज (?:दिया|दिए|दी)|भेज[ाी]? (?:गया|गई)|भेजे गए|रवाना|शिप (?:हो|कर)"),
    Wording(PACKED, "\\bpacked\\b|\\bpack (?:ho|kar|hua|kiya)|पैक (?:हो|कर|किया)|\\bready to (?:ship|dispatch)\\b"),
    Wording(ORDERED, "\\border(?:ed)?\\b.{0,40}?\\b(?:confirmed|confirm|placed|received)\\b|\\b(?:confirmed|placed)\\b|\\bthank(?:s| you) for (?:your )?(?:order|purchase|shopping)|" +
        "\\border\\b.{0,30}?\\b(?:lag gaya|mil gaya|ho gaya)\\b|ऑर्डर.{0,25}?(?:मिल (?:गया|गई)|दर्ज|कन्फर्म|पक्का)"),
)

private val PRIORITY = listOf(
    CANCELLED, REFUNDED, RETURNED, RETURNING, PICKED_UP, PICKUP_SCHEDULED, FAILED, HELD, DELAYED, READY_FOR_PICKUP,
    DELIVERED, OUT_FOR_DELIVERY, IN_TRANSIT, SHIPPED, PACKED, ORDERED,
)

private val CLAUSE_END = Regex("(?<=[.!?।|;])\\s+|\\n")
private val NOT_FACT = rx(
    "(?:\\b(?:will|shall|would|to be|can be|may be|should be|if|once|when|whenever|after|until|unless|yet to|not|never|agar|jab|get it|get your order)\\b|n't\\b|अगर|यदि|जब )[^,:]{0,20}$",
)
private val NOT_YET = rx("^[^,]{0,12}?(?:\\bsoon\\b|\\bshortly\\b|\\bhoga\\b|होगा|होगी)")
private val NOW = rx("\\bnow\\b|\\bagain\\b|\\bfinally\\b|\\bdobara\\b|\\bab\\b|अब|फिर")

private val TODAY = rx("\\btoday\\b|\\btonight\\b|\\baaj\\b|आज|\\bthis (?:morning|afternoon|evening)\\b")
private val COMING = rx("deliver|arriv|reach|aa(?:ye|e)ga|aa ?jaa?ye|pah?u?n[cg]h|milega|मिल ?जा|मिलेगा|डिलीवर|आएगा|आयेगा|पहुंच|with (?:our|the) rider")

/** The status the text states as a fact now, or null. */
internal fun statusOf(low: String, returning: Boolean): ParcelStatus? {
    val found = LinkedHashSet<Wording>()
    val clauses = low.split(CLAUSE_END).filterNot { it.trimEnd().endsWith('?') }.map { it.trimEnd(' ', '.', '!', '।') }
    for (clause in clauses) {
        for (w in WORDINGS) {
            if (w.onReturn == true && !returning) continue
            if (w.regex.findAll(clause).any { !w.fact || isFact(clause, it.range) }) found += w
        }
    }
    var statuses = found.map { it.status }.distinct().sortedBy(PRIORITY::indexOf)
    val moving = statuses.any { it == OUT_FOR_DELIVERY || it == DELIVERED }
    if (moving && NOW.containsMatchIn(low)) statuses = statuses - setOf(FAILED, DELAYED, HELD)
    val first = statuses.firstOrNull()
    val early = first == null || first == ORDERED && !rx("confirm|placed|मिल गया|lag gaya").containsMatchIn(low)
    val dueToday = clauses.any { TODAY.containsMatchIn(it) && COMING.containsMatchIn(it) && !it.startsWith("if ") }
    return if (early && dueToday) OUT_FOR_DELIVERY else first
}

private fun isFact(clause: String, at: IntRange): Boolean =
    !NOT_FACT.containsMatchIn(clause.substring(maxOf(0, at.first - 30), at.first)) &&
        !NOT_YET.containsMatchIn(clause.substring(at.last + 1, minOf(clause.length, at.last + 20)))
