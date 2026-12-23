package com.grs.sms.delivery

import com.grs.sms.Category
import com.grs.sms.delivery.ParcelStatus.*
import com.grs.sms.sorting.Senders
import java.text.Normalizer

/** A word of a text that may be an ID. [value] is upper case without spaces and hyphens. */
internal class Id(val value: String, val label: Label, val shape: Label) {
    enum class Label { TRACKING, ORDER, NONE }
}

/** Everything one text says, read on its own. */
internal class Facts(
    val text: ParcelText,
    val sender: String,
    val ids: List<Id>,
    val status: ParcelStatus?,
    val returning: Boolean,
    val expectedDay: Long?,
    val cash: Cash?,
    val code: String?,
    val item: String?,
    val names: Names,
    val food: Boolean,
    val aboutDelivery: Boolean,
) {
    /** Filled by [Matcher] once every text is read: the kind of an ID is the same in all of them. */
    var tracking: String? = null
    var order: String? = null
}

internal class Cash(val minor: Long, val currency: String)

// ponytail: a text is read up to 2,000 characters; the longest real SMS chain is far shorter.
private const val MAX_BODY = 2000
private val SPACES = Regex("[\\s\\p{Z}\\u200B-\\u200D\\uFEFF]+")
private val URL = Regex("(?:https?://|www\\.)\\S+", RegexOption.IGNORE_CASE)

/** As shown: compatibility forms, Latin digits, single spaces. */
internal fun display(body: String): String {
    val s = Normalizer.normalize(body.take(MAX_BODY), Normalizer.Form.NFKC).replace(SPACES, " ")
    return String(CharArray(s.length) { val c = s[it]; if (c in '०'..'९') '0' + (c - '०') else c })
}

/** For matching only: no nukta, chandrabindu as anusvara, lower case. */
internal fun fold(s: String): String = s.replace("\u093C", "").replace('ँ', 'ं').lowercase()

internal fun rx(pattern: String) = Regex(fold(pattern))

/** A business sender: no number, no contact, no promotional header. */
internal fun qualifies(t: ParcelText): Boolean = !t.isContact &&
    Senders.type(t.address) != Senders.Type.NUMBER &&
    Senders.header(t.address, t.country).suffix != 'P'

internal fun senderKey(t: ParcelText): String = nameKey(Senders.header(t.address, t.country).name)

internal fun extract(t: ParcelText, headers: Set<String>): Facts {
    val shown = display(t.body)
    val urls = URL.findAll(shown).map { it.value }.toList()
    val plain = URL.replace(shown, " ")
    val low = fold(plain)
    val ids = idsIn(plain) + urls.mapNotNull(::idInLink)
    val returning = RETURN_CONTEXT.containsMatchIn(low)
    val status = statusOf(low, returning)
    val sender = senderKey(t)
    return Facts(
        text = t,
        sender = sender,
        ids = ids,
        status = status,
        returning = returning && (status == PICKUP_SCHEDULED || status == PICKED_UP || status == REFUNDED),
        expectedDay = expectedDay(low, status, t),
        cash = cashIn(low),
        code = if (t.category == Category.OTP) codeIn(low) else null,
        item = itemIn(plain),
        names = namesIn(plain, sender, headers),
        food = FOOD.containsMatchIn(low),
        aboutDelivery = ABOUT_DELIVERY.containsMatchIn(low),
    )
}

// ---- IDs ----

private val TOKEN = Regex("[A-Za-z0-9]+(?:-[A-Za-z0-9]+)*")
private val GLUED = Regex("^(?:awbno|awb|orderid|orderno|order)(?=[A-Za-z]{0,5}\\d)", RegexOption.IGNORE_CASE)
private const val FILLER = "(?:[\\s.:#(\\-]|\\b(?:id|no|number|num|is|hai)\\b|नंबर|संख्या|आईडी){0,6}$"
private val TRACKING_LABEL = rx("(?:\\bawb|\\btracking|\\btrack|\\btrk|\\bshipment|\\bconsignment|\\bwaybill|\\bdocket|ट्रैकिंग|कन्साइनमेंट)$FILLER")
private val PARCEL_LABEL = rx("(?:\\bparcel|\\bpackage|\\bpacket|\\bpkg|\\bbox|पार्सल|पैकेट)$FILLER")
private val ORDER_LABEL = rx("(?:\\border|\\bord|ऑर्डर|आर्डर)$FILLER|#\\s?$")
private val NOT_ID_BEFORE = rx("(?:rs\\.?|inr|₹|£|\\$|a/c|acct?\\.?|account|card ending|ending|pnr|flight|otp|pin|code|कोड)[\\s:]{0,3}$")
private val SHAPED = Regex("[A-Z]{1,5}-?\\d{3,}(?:-?\\d+)?[A-Z]{0,3}")
private val TRACKING_SHAPE = Regex("[A-Z]{1,5}\\d{6,}[A-Z]{0,3}")
private val ORDER_SHAPE = Regex("[A-Z]{1,5}-\\d{3,}(?:-\\d+)?")
private val UNIT = Regex("\\d+(?:W|MM|CM|ML|KG|GM|G|L|X|PM|AM|HRS|TH|ST|ND|RD|GB|MB|MAH|V|INCH|MIN|MINS)")
private val ACCOUNT = Regex("X{2,}\\d+")

private fun idsIn(plain: String): List<Id> = TOKEN.findAll(plain).mapNotNull { m ->
    var word = m.value
    var start = m.range.first
    GLUED.find(word)?.let { word = word.substring(it.value.length); start += it.value.length }
    val before = fold(plain.substring(maxOf(0, start - 30), start))
    val upper = word.uppercase()
    val value = upper.replace("-", "")
    val digits = value.count { it.isDigit() }
    if (digits < 2 || value.length > 30 || UNIT.matches(value) || ACCOUNT.matches(value)) return@mapNotNull null
    if (NOT_ID_BEFORE.containsMatchIn(before)) return@mapNotNull null
    val label = when {
        TRACKING_LABEL.containsMatchIn(before) -> Id.Label.TRACKING
        ORDER_LABEL.containsMatchIn(before) -> Id.Label.ORDER
        PARCEL_LABEL.containsMatchIn(before) && !ORDER_SHAPE.matches(upper) -> Id.Label.TRACKING
        else -> Id.Label.NONE
    }
    if (label == Id.Label.NONE && !(digits >= 3 && SHAPED.matches(upper))) return@mapNotNull null
    Id(value, label, if (TRACKING_SHAPE.matches(upper)) Id.Label.TRACKING else Id.Label.ORDER)
}.toList()

private val LINK_ORDER = Regex("order[_-]?(?:id|no)?[=/]([A-Za-z0-9-]{4,30})", RegexOption.IGNORE_CASE)
private val LINK_PART = Regex("[=/]([A-Za-z]{0,5}\\d{6,20}[A-Za-z]{0,3})(?![A-Za-z0-9])")

/** Links are text and are never opened. */
private fun idInLink(url: String): Id? {
    LINK_ORDER.find(url)?.let { return Id(it.groupValues[1].uppercase().replace("-", ""), Id.Label.ORDER, Id.Label.ORDER) }
    if (!url.contains(Regex("track|awb|pod|/go/|ship|consign|courier|parcel", RegexOption.IGNORE_CASE))) return null
    val value = LINK_PART.findAll(url).lastOrNull()?.groupValues?.get(1)?.uppercase() ?: return null
    return Id(value, Id.Label.TRACKING, Id.Label.TRACKING)
}

// ---- Cash, code, item, kind ----

private val CASH_WORDS = rx("\\bcod\\b|\\bcash\\b|नकद|कैश|payable|pay on delivery|\\bkeep\\b.{0,30}ready|due on delivery|amt to pay")
private val NO_CASH = rx("prepaid|already paid|cash received|refund|cashback")
private val MONEY = rx("(₹|\\brs\\.?|\\binr|\\baed|£|\\$|\\bsgd|€)\\s?(\\d[\\d,]{0,9}(?:\\.\\d{1,2})?)")

private fun cashIn(low: String): Cash? {
    if (!CASH_WORDS.containsMatchIn(low) || NO_CASH.containsMatchIn(low)) return null
    val m = MONEY.find(low) ?: return null
    val minor = m.groupValues[2].replace(",", "").toBigDecimal().movePointRight(2).toLong()
    val currency = when (m.groupValues[1]) {
        "£" -> "GBP"; "$" -> "USD"; "€" -> "EUR"; "aed" -> "AED"; "sgd" -> "SGD"; else -> "INR"
    }
    return if (minor > 0) Cash(minor, currency) else null
}

private val CODE_WORD = rx("\\botp|\\bpin\\b|\\bcode|कोड|ओटीपी")
private val NUMBER = Regex("(?<![a-z0-9-])\\d{2,8}(?![a-z0-9])")

private fun codeIn(low: String): String? {
    val at = CODE_WORD.find(low)?.range?.first ?: 0
    val numbers = NUMBER.findAll(low).toList()
    return (numbers.firstOrNull { it.range.first >= at } ?: numbers.firstOrNull())?.value
}

private val ITEM_PATTERNS = listOf(
    Regex("\\(([^()\\d][^()]{1,40})\\)"),
    Regex("'([^']{3,60})'"),
    Regex("(?i)\\byour ([a-z][a-z-]{2,20}(?: [a-z][a-z-]{2,20})?)(?= (?:has|have|is|are|was|were|will)\\b| \\()"),
    Regex("(?i)\\b([a-z-]{3,20}) (?:wala packet|wala parcel|ship ho|dispatch ho|nikal chuka)"),
    Regex("(?i)\\b([a-z-]{3,20}) ka order\\b"),
    Regex("(?i)\\bka ([a-z-]{3,20}) (?:ship|dispatch|deliver|pack)\\b"),
    Regex("(?i)^(?:your )?([a-z-]{3,20}(?: [a-z-]{3,20})?) (?:has )?(?:shipped|dispatched|despatched)\\b"),
)
private val NOT_ITEM = setOf(
    "order", "parcel", "package", "packet", "shipment", "item", "items", "delivery", "consignment", "courier",
    "return", "refund", "cod", "prepaid", "the", "your", "has", "have", "been", "also", "bhi", "good", "news", "is", "of",
)

private fun itemIn(plain: String): String? = ITEM_PATTERNS.firstNotNullOfOrNull { p ->
    p.find(plain)?.groupValues?.get(1)?.trim()?.takeIf { found ->
        found.lowercase().split(' ').none { it in NOT_ITEM } && found.none { it.isDigit() && found.startsWith("ref") }
    }
}

private val FOOD = rx(
    "\\bmeal\\b|restaurant|\\brider\\b.{0,30}min|\\bfood\\b|grocer|pizza|biryani|burger|paneer|dosa|thali|\\bmilk\\b|sabzi|" +
        "सब्ज|किराना|भोजन|खाना|\\b\\d{1,2} ?(?:min|mins|minute|minutes|मिनट)\\b",
)
private val ABOUT_DELIVERY = rx("deliver|parcel|package|shipment|courier|collect|locker|rider|receive|order|डिलीवरी|पार्सल|ऑर्डर")
private val RETURN_CONTEXT = rx("\\breturn|\\bexchange|\\breverse|\\brma\\b|refund|रिटर्न|वापसी|रिफंड")
