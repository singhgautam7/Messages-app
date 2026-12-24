package com.grs.sms.delivery

import com.grs.sms.Category
import com.grs.sms.delivery.ParcelStatus.*
import com.grs.sms.sorting.Senders
import java.text.Normalizer

/** A word of a text that may be an ID. [value] is upper case without spaces and hyphens. No [shape]: only another text can say. */
internal class Id(val value: String, val label: Label, val shape: Label, val weak: Boolean = false) {
    enum class Label { TRACKING, ORDER, NONE }
}

/** Everything one text says, read on its own. */
internal class Facts(
    val text: ParcelText,
    val sender: String,
    val ids: List<Id>,
    val status: ParcelStatus?,
    val returning: Boolean,
    /** Handed to somebody by name: the last step when it was already out for delivery. */
    val givenToName: Boolean,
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
private val URL = Regex("(?:https?://|www\\.)\\S+|\\b[a-z0-9-]{2,40}\\.[a-z]{2,10}(?:\\.[a-z]{2,4})?/\\S+", RegexOption.IGNORE_CASE)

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
    val sender = senderKey(t)
    val sentences = Words.sentences(plain)
    val names = namesIn(sentences, urls.mapNotNull(::hostIn), sender, headers)
    val food = FOOD.containsMatchIn(low)
    val fromCarrier = ids.any { it.label == Id.Label.TRACKING || it.label == Id.Label.NONE && it.shape == Id.Label.TRACKING } &&
        ids.none { it.label == Id.Label.ORDER } && names.couriers.isEmpty() && !names.linksAway && !(urls.isNotEmpty() && ORDER_WORD.containsMatchIn(low))
    val reading = Reader(plain, sentences, fromCarrier, food).read()
    // Somebody else's tracking number with the order's: it was handed over.
    val handed = ids.any { it.label == Id.Label.TRACKING || it.shape == Id.Label.TRACKING } && names.couriers.isNotEmpty()
    val due = expectedDay(fold(reading.stated), reading.status, t)
    // Somebody who carries it and only says when it is due has it on the way.
    val status = reading.status ?: when {
        handed && ids.distinctBy { it.value }.size > 1 && !fromCarrier -> SHIPPED
        fromCarrier && due != null -> IN_TRANSIT
        else -> null
    }
    return Facts(
        text = t,
        sender = sender,
        ids = ids,
        status = status,
        returning = reading.returning,
        givenToName = reading.givenToName,
        expectedDay = due,
        cash = cashIn(low),
        code = if (t.category == Category.OTP) codeIn(low) else null,
        item = names.item,
        names = names,
        food = food,
        aboutDelivery = ABOUT_DELIVERY.containsMatchIn(low),
    )
}

// ---- IDs ----

// "1550 2201 33", "EM 482 910 335 IN", "MK/2024/1234", "MK-1234".
private val TOKEN = Regex(
    "(?<![A-Za-z0-9])(?:\\d{3,4}(?: \\d{3,4})+(?: \\d{1,4})?|[A-Z]{2} \\d{3} ?\\d{3} ?\\d{3} ?[A-Z]{2}|[A-Z]{2,6}[/_][A-Za-z0-9/_-]{1,24})(?![A-Za-z0-9])|" +
        "[A-Za-z0-9]+(?:-[A-Za-z0-9]+)*",
)
private val GLUED = Regex("^(?:awbno|awb|orderid|orderno|order)(?=[A-Za-z]{0,5}\\d)", RegexOption.IGNORE_CASE)
private const val FILLER = "(?:[\\s.:#(\\-]|\\b(?:id|no|number|num|is|hai)\\b|नंबर|संख्या|आईडी){0,6}$"
private val TRACKING_LABEL = rx("(?:\\bawb|\\btracking|\\btrack|\\btrk|\\bshipment|\\bconsignment|\\bwaybill|\\bdocket|\\blr|\\bcn|ट्रैकिंग|डॉकेट|डाकेट|वेबिल|कंसाइनमेंट|कन्साइनमेंट)$FILLER")
private val PARCEL_LABEL = rx("(?:\\bparcel|\\bpackage|\\bpacket|\\bpkg|\\bbox|पार्सल|पैकेट)$FILLER")
private val ORDER_LABEL = rx("(?:\\border|\\bord|\\bbooking|बुकिंग|ऑर्डर|आर्डर)$FILLER|#\\s?$")
private val NOT_ID_BEFORE = rx("(?:rs\\.?|inr|₹|£|\\$|a/c|acct?\\.?|account|card ending|ending|pnr|flight|otp|pin|code|कोड)[\\s:]{0,3}$")
private val SHAPED = Regex("\\d{0,3}[A-Z]{1,5}-?\\d{3,}(?:-?\\d+)?[A-Z]{0,3}")
internal val TRACKING_SHAPE = Regex("\\d{0,3}[A-Z]{1,5}\\d{6,}[A-Z]{0,3}")
private val ORDER_SHAPE = Regex("[A-Z]{1,5}-\\d{3,}(?:-\\d+)?")
private val UNIT = Regex("\\d+(?:W|MM|CM|ML|KG|GM|G|L|X|PM|AM|HRS|TH|ST|ND|RD|GB|MB|MAH|V|INCH|MIN|MINS)")
private val ACCOUNT = Regex("X{2,}\\d+|(?:RS|INR|AED|USD|GBP|SGD|EUR)\\d+|\\d{1,2}-\\d{1,2}-\\d{2,4}")
private val COUNTED = rx("^ ?(?:min|din\\b|day|hour|hrs?\\b|ghant|item|pcs|pack|x\\b|kg|gm|km|%|[ap]m\\b|baje|of \\d|st\\b|nd\\b|rd\\b|th\\b|tarikh|[/.:]\\d|" +
    "(?:jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)|मिनट|दिन|घंट|बजे|आइटम|तारीख)")
private val PHONE_BEFORE = rx("(?:call|phone|mobile|contact|agent|rider|boy|\\bph|\\bmob|\\bno|कॉल|फोन|\\+\\d{0,3}|\\()[\\s:.]{0,3}$")

private fun idsIn(plain: String): List<Id> = TOKEN.findAll(plain).mapNotNull { m ->
    var word = m.value
    var start = m.range.first
    GLUED.find(word)?.let { word = word.substring(it.value.length); start += it.value.length }
    val before = fold(plain.substring(maxOf(0, start - 30), start))
    val upper = word.uppercase()
    val value = upper.filter { it.isLetterOrDigit() }
    val digits = value.count { it.isDigit() }
    if (digits < 2 || value.length > 30 || UNIT.matches(value) || ACCOUNT.matches(upper)) return@mapNotNull null
    if (NOT_ID_BEFORE.containsMatchIn(before) || before.endsWith("*") || before.endsWith("..")) return@mapNotNull null
    if (digits == value.length && digits < 5 && COUNTED.containsMatchIn(fold(plain.substring(m.range.last + 1, minOf(plain.length, m.range.last + 12))))) return@mapNotNull null
    val weak = !TRACKING_LABEL.containsMatchIn(before) && !ORDER_LABEL.containsMatchIn(before)
    val label = when {
        TRACKING_LABEL.containsMatchIn(before) -> Id.Label.TRACKING
        ORDER_LABEL.containsMatchIn(before) -> Id.Label.ORDER
        PARCEL_LABEL.containsMatchIn(before) && !ORDER_SHAPE.matches(upper) -> Id.Label.TRACKING
        else -> Id.Label.NONE
    }
    val number = digits == value.length
    val shape = when {
        TRACKING_SHAPE.matches(upper) || number && digits >= 11 -> Id.Label.TRACKING
        number && label == Id.Label.NONE -> Id.Label.NONE
        else -> Id.Label.ORDER
    }
    if (label == Id.Label.NONE && !(if (number) digits >= 6 && !PHONE_BEFORE.containsMatchIn(before) else digits >= 3 && SHAPED.matches(upper))) return@mapNotNull null
    Id(value, label, shape, weak && label == Id.Label.TRACKING)
}.toList()

private val LINK_ORDER = Regex("order[_-]?(?:id|no)?[=/]([A-Za-z0-9-]{4,30})", RegexOption.IGNORE_CASE)
private val LINK_PART = Regex("[=/]([A-Za-z]{0,5}\\d{6,20}[A-Za-z]{0,3})(?![A-Za-z0-9])")

private val LINK_TRACKS = Regex("track|awb|pod|ship|consign|courier|parcel", RegexOption.IGNORE_CASE)

/** Whose site it is: the word before the ending. */
private fun hostIn(url: String): String? =
    url.substringAfter("//").removePrefix("www.").substringBefore('/').split('.').let { it.getOrNull(it.size - 2) }

/** Links are text and are never opened. */
private fun idInLink(url: String): Id? {
    LINK_ORDER.find(url)?.let { return Id(it.groupValues[1].uppercase().replace("-", ""), Id.Label.ORDER, Id.Label.ORDER) }
    val value = LINK_PART.findAll(url).lastOrNull()?.groupValues?.get(1)?.uppercase() ?: return null
    if (!TRACKING_SHAPE.matches(value) && !LINK_TRACKS.containsMatchIn(url)) return null
    return Id(value, Id.Label.TRACKING, Id.Label.TRACKING)
}

// ---- Cash, code, item, kind ----

private val CASH_WORDS = rx("\\bcod\\b|\\bcash\\b|नकद|कैश|payable|pay on delivery|\\bkeep\\b.{0,30}ready|due on delivery|amt to pay|" +
    // "Pay Rs.349" and nothing more, or to whoever brings it.
    "\\bpay (?:rs\\.?|inr|₹) ?[\\d,]+(?:\\.\\d\\d)?(?:\\.?$| (?:to|at) (?:the |our )?(?:rider|agent|delivery|door))")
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

private val FOOD = rx(
    "\\bzepto|\\bblinkit|\\binstamart|\\bmeal|lunch|dinner|breakfast|tiffin|टिफिन|नाश्ता|restaurant|\\bcake\\b|केक|\\brider\\b.{0,30}min|\\bfood\\b|grocer|pizza|biryani|burger|paneer|dosa|\\bmilk\\b|sabzi|" +
        "सब्ज|किराना|भोजन|खाना|\\b\\d{1,2} ?(?:min|mins|minute|minutes|मिनट)\\b",
)
private val ORDER_WORD = rx("\\border\\b|ऑर्डर")
private val ABOUT_DELIVERY = rx("deliver|parcel|package|shipment|courier|collect|locker|rider|receive|order|डिलीवरी|पार्सल|ऑर्डर")
