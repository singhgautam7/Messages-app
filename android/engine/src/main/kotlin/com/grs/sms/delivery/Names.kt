package com.grs.sms.delivery

/** Who a text is from and who it names, as comparison keys, plus the words to show. */
internal class Names(
    /** The sender's header and the name it signs with. */
    val own: Set<String>,
    val shops: Map<String, String>,
    val couriers: Map<String, String>,
    /** Every other sender in the set that the text writes by name. */
    val mentioned: Set<String>,
    val self: String?,
)

private val ENDINGS = listOf("express", "logistics", "courier", "couriers")

/** Names compare without case, spaces, punctuation and common endings. */
internal fun nameKey(name: String): String {
    var key = name.filter { it.isLetterOrDigit() || Character.getType(it) == Character.NON_SPACING_MARK.toInt() ||
        Character.getType(it) == Character.COMBINING_SPACING_MARK.toInt() }.lowercase().replace("\u093C", "")
    for (end in ENDINGS) if (key.length > end.length + 2) key = key.removeSuffix(end)
    return key
}

/** A header is a name with letters left out: SWFTEX is SwiftEx. */
internal fun abbreviates(header: String, name: String): Boolean {
    if (header.length < 4 || name.isEmpty() || header[0] != name[0] || header.length * 2 < name.length) return false
    var i = 0
    for (c in name) if (i < header.length && header[i] == c) i++
    return i == header.length
}

private const val LATIN = "[A-Z][A-Za-z]{2,20}(?: [A-Z][a-z]{2,20})?"
private const val HINDI = "[ऀ-ॣ]{3,20}(?: टोकरी| बैंक| भंडार| स्टोर)?"
private const val ANY = "($LATIN|$HINDI)"

private val SHOP = listOf(
    Regex("(?i:\\b(?:your|ur|aapka|aapki|apka)) ($LATIN) (?i:order|parcel|package|pkg|shipment|item)"),
    Regex("$ANY (?:(?i:order|parcel|package)\\b|ऑर्डर|#)"),
    Regex("$ANY (?i:ka|se aaya) (?i:parcel|order|package)?"),
    Regex("(?i:\\bfrom|\\bseller ?:) ?($LATIN)"),
    Regex("($HINDI) से आया"),
)
private val COURIER = listOf(
    Regex("(?i:\\bwith|\\bvia|\\bby|\\bthrough|\\bhanded to|\\bfor) ($LATIN)"),
    Regex("($LATIN) (?i:awb|tracking|consignment|waybill|update|logistics)\\b"),
    Regex("$ANY (?:से भेज|करेगा|ki taraf)"),
)
private val SIGNATURE = listOf(Regex("^$ANY(?: (?i:update|alert))?:"), Regex("[-–~] ?($LATIN)\\.?$"))
private val WORD = Regex("[A-Za-z]{3,20}(?: [A-Z][a-z]{2,20})?")
private val NOT_NAMES = setOf(
    "your", "the", "order", "delivery", "parcel", "package", "shipment", "our", "you", "sms", "cod", "awb", "otp", "return",
    "delivered", "shipped", "dispatched", "today", "tomorrow", "new", "item", "courier", "partner", "seller", "intl",
    "sorry", "scan", "aapka", "aapki", "apka", "aaj", "alert", "update", "pickup", "rider", "agent", "mon", "tue", "wed", "thu", "fri", "sat", "sun",
    "आपका", "आपकी", "आपके", "आज", "डिलीवरी", "पार्सल", "ऑर्डर", "अपना", "नया", "विदेशी", "दूसरा",
)

private fun found(patterns: List<Regex>, text: String): Map<String, String> = buildMap {
    for (p in patterns) for (m in p.findAll(text)) {
        val name = m.groupValues[1]
        val words = name.split(' ')
        val kept = words.filter { it.lowercase() !in NOT_NAMES }.joinToString(" ")
        if (kept.length >= 3) put(nameKey(kept), kept)
    }
}

internal fun namesIn(plain: String, sender: String, headers: Set<String>): Names {
    val written = HashSet<String>()
    var self: String? = null
    for (m in WORD.findAll(plain)) {
        val whole = m.value
        for (word in listOf(whole, whole.substringBefore(' '), whole.substringAfter(' '))) {
            val key = nameKey(word)
            if (key == sender || abbreviates(sender, key)) { if (self == null || word.length > self.length) self = word }
            for (h in headers) if (h != sender && (h == key || abbreviates(h, key))) { written += h; written += key }
        }
    }
    val signed = found(SIGNATURE, plain)
    if (self == null) self = signed.values.firstOrNull()
    val own = setOfNotNull(sender, self?.let(::nameKey), signed.keys.firstOrNull())
    val shops = found(SHOP, plain)
    val couriers = found(COURIER, plain)
    return Names(own, shops, couriers, written + (shops.keys + couriers.keys) - own, self)
}
