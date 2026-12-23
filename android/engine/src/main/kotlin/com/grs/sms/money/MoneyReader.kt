package com.grs.sms.money

import com.grs.sms.Category
import com.grs.sms.money.Status.*
import com.grs.sms.sorting.Banks
import com.grs.sms.sorting.Facts
import com.grs.sms.sorting.Senders
import com.grs.sms.sorting.normalise
import com.grs.sms.sorting.words
import java.math.BigDecimal
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.util.Currency

/** Reads the money facts of one message (05 section 3): by what a figure is next to, not by whole sentences. */
object MoneyReader {
    // ponytail: only the first 2000 characters are read, which bounds any text; an SMS alert is far shorter.
    private const val MAX = 2000

    fun read(input: MoneyText): MoneyFacts? {
        if (input.isOtp || input.scam) return null
        val category = input.category
        if (category != Category.TRANSACTIONS && category != Category.OTHERS) return null
        val text = normalise(input.body.take(MAX))
        val received = Instant.ofEpochMilli(input.timeMs).atZone(ZoneId.of(input.zone)).toLocalDate()
        val bank = Banks.name(Senders.header(input.address, input.country).name, input.country)
        val figures = figures(text, input.country)
        var main = figures.firstOrNull { it.role == Role.AMOUNT }
        var balance = figures.firstOrNull { it.role == Role.BALANCE }
        val limit = figures.firstOrNull { it.role == Role.LIMIT }
        val verb = direction(text)
        val direction = verb ?: placed(text)
        // "Balance in A/c XX12 as on 2 May is Rs 5": nothing moved, so the figure is what the balance word is about.
        if (verb == null && balance == null && limit == null && main != null && (BALANCE_WORD.find(text)?.range?.first ?: text.length) < main.at) {
            balance = main
            main = null
        }
        val hasCard = CARD.containsMatchIn(text)
        val dates = dates(text, received, input.country)

        var status = when {
            FAILED_WORDS.containsMatchIn(text) && !REVERSED_DONE.containsMatchIn(text) -> FAILED
            REVERSED_WORDS.containsMatchIn(text) -> REVERSED
            NOTICE_WORDS.containsMatchIn(text) -> NOTICE
            CARD_RECEIVED.containsMatchIn(text) -> CARD_BILL_RECEIVED
            STATEMENT_WORDS.containsMatchIn(text) || (hasCard && CARD_DUE.containsMatchIn(text) && !ACCOUNT.containsMatchIn(text)) -> STATEMENT
            CARD_DEBIT.containsMatchIn(text) && ACCOUNT.containsMatchIn(text) -> CARD_BILL_DEBIT
            OWN.containsMatchIn(text) -> OWN_TRANSFER
            UPCOMING_WORDS.containsMatchIn(text) -> UPCOMING
            main == null && (balance != null || limit != null) -> BALANCE
            REFUND_WORDS.containsMatchIn(text) -> REFUND
            else -> POSTED
        }

        val due = if (status == UPCOMING || status == STATEMENT || category == Category.OTHERS) dueDay(text, dates, received) else null
        if (category == Category.OTHERS) {
            // Only bills, a card statement and a biller's receipt are money here (05 section 5.5).
            if (Senders.type(input.address) == Senders.Type.NUMBER || main == null) return null
            status = when {
                due != null && BILL_WORDS.containsMatchIn(text) -> if (status == STATEMENT) STATEMENT else BILL_DUE
                RECEIPT_WORDS.containsMatchIn(text) -> RECEIPT
                bank != null && direction != null -> NOT_UNDERSTOOD
                else -> return null
            }
        } else {
            val moved = status == POSTED || status == REVERSED || status == REFUND
            if (moved && (main == null || (direction == null && status == POSTED))) {
                if (main == null && direction == null) return null
                status = NOT_UNDERSTOOD
            }
            if (main == null && balance == null && limit == null && status != NOT_UNDERSTOOD) return null
        }

        val endings = endings(text)
        val ending = endings.firstOrNull { !it.second }?.first ?: endings.firstOrNull()?.first
        val currency = main?.currency ?: balance?.currency ?: limit?.currency
        val way = when (status) {
            REVERSED, REFUND, CARD_BILL_RECEIVED -> Direction.IN
            BALANCE, NOTICE -> null
            STATEMENT, BILL_DUE -> Direction.OUT
            UPCOMING, CARD_BILL_DEBIT -> direction ?: Direction.OUT
            else -> direction
        }
        val day = dates.firstOrNull { Math.abs(it.toEpochDay() - received.toEpochDay()) <= 7 } ?: received
        return MoneyFacts(
            amount = main?.amount,
            currency = currency,
            direction = way,
            status = status,
            instrument = instrument(text, limit != null, balance != null, status, ending != null),
            ending = ending,
            mentions = endings.map { it.first }.distinct(),
            bank = bank,
            bankHint = BANK_HINT.find(text)?.value,
            merchant = if (status == BALANCE || status == NOT_UNDERSTOOD) null else merchant(text, way),
            day = day.toEpochDay(),
            dueDay = due,
            reference = reference(text),
            balance = balance?.amount,
            limit = limit?.amount,
            minDue = figures.firstOrNull { it.role == Role.MINIMUM }?.amount,
            saysFailed = FAILED_WORDS.containsMatchIn(text),
            print = text.hashCode(),
            shape = text.filterNot { it.isDigit() }.hashCode(),
        )
    }

    // Figures

    private enum class Role { AMOUNT, BALANCE, LIMIT, MINIMUM, OTHER }
    private class Figure(val amount: Long, val currency: String?, val role: Role, val at: Int)

    private const val MARK = "rs\\.?|inr|rupees?|aed|dhs?\\.?|sgd|usd|gbp|eur|aud|sar|qar|kwd|omr|bhd|chf|cad|hkd|nzd|myr|rm|cny|rmb|jpy|s\\$|a\\$|[₹£€$¥]|रु\\.?|रू\\.?"
    private val NUMBER = Regex("(?<!\\d)(?<!\\d[.,])\\d[\\d.,]{0,16}")
    private val MARK_BEFORE = words("(?<![a-z])($MARK) ?[:.]? ?-? ?$")
    private val MARK_AFTER = words("^ ?(?:(euros?|eur|aed|sgd|usd|gbp|rs|inr|rupees?|rupaye?|rupay|dirhams?|dollars?|pounds?|ringgit|درهم|ريال|دينار|रुपये|रुपए|रु)(?![a-z])|(/-)|([€£₹]))")
    private val OWN_FIGURE = Regex("^[.: ]{0,3}\\d")
    private val BARE_CUE = words("(?:(?:debited|credited|deducted) (?:by|for|with)|\\bamount of|\\bamt) ?:? ?$")
    private val DECIMAL_AMOUNT = Regex("\\d{1,3}(?:,\\d{2,3}){1,4}\\.\\d{2}|\\d{1,7}\\.\\d{2}")
    private val LABEL = words(
        "(below|under|less than|up ?to)|((?<![a-z])(?:limit|lmt)(?![a-z])|लिमिट)|((?<![a-z])min(?:imum)?(?![a-z])(?! bal))|" +
            "((?<![a-z])(?:(?:avl|avail|available|clr|total|tot)\\.? ?)?bal(?:ance)?(?![a-z])(?! se\\b| से)|\\bavailable\\b|\\bshesh\\b|शेष|बैलेंस|बाकी|\\bsaldo\\b|kontostand|الرصيد|余额|餘額)",
    )
    private val AVAILABLE_AFTER = words("^ (?:is )?(?:available|avl)\\b")

    private fun figures(text: String, country: String): List<Figure> {
        val out = ArrayList<Figure>()
        for (m in NUMBER.findAll(text)) {
            val number = m.value.trimEnd('.', ',')
            val start = m.range.first
            val end = start + number.length
            val before = text.substring(maxOf(0, start - 10), start)
            val after = text.substring(end, minOf(text.length, end + 14))
            val prefix = MARK_BEFORE.find(before)
            // A mark with its own figure behind it belongs to that one: "*5120 Rs:1000".
            val suffix = if (prefix == null) MARK_AFTER.find(after)?.takeIf { !OWN_FIGURE.containsMatchIn(after.substring(it.range.last + 1)) } else null
            val mark = prefix?.groupValues?.get(1) ?: suffix?.value?.trim()
            val from = if (prefix != null) start - before.length + prefix.range.first else start
            if (mark == null) {
                val cued = BARE_CUE.containsMatchIn(text.substring(maxOf(0, start - 24), start))
                val alone = start == 0 || !text[start - 1].isLetterOrDigit() && text[start - 1] !in "/-:"
                val stands = end >= text.length || !text[end].isLetterOrDigit() && text[end] !in "/-:%"
                if (!(cued || alone && stands && DECIMAL_AMOUNT.matches(number))) continue
            }
            val currency = mark?.let { code(it, country) }
            val amount = minor(number, currency) ?: continue
            // The label nearest before the figure, with no other figure or sentence between.
            var lead = text.substring(maxOf(0, from - 28), from)
            val cut = lead.indexOfLast { it.isDigit() }
            lead = lead.substring(cut + 1).substringAfterLast(". ")
            val label = LABEL.findAll(lead).lastOrNull()?.takeIf { lead.length - it.range.last <= 18 }
            val role = when {
                label != null && label.groups[1] != null -> Role.OTHER
                label != null && label.groups[2] != null -> Role.LIMIT
                label != null && label.groups[3] != null -> Role.MINIMUM
                label != null -> Role.BALANCE
                AVAILABLE_AFTER.containsMatchIn(text.substring(end + (suffix?.value?.length ?: 0))) -> Role.BALANCE
                else -> Role.AMOUNT
            }
            out += Figure(amount, currency, role, start)
        }
        return out
    }

    private fun code(mark: String, country: String): String? {
        val m = mark.lowercase().trimEnd('.')
        return when {
            m == "rs" || m == "/-" || m == "₹" || m.startsWith("रु") || m.startsWith("रू") || m.startsWith("rupa") || m.startsWith("rupee") ->
                if (m != "₹" && country in setOf("PK", "LK", "NP")) home(country) else "INR"
            m == "$" || m.startsWith("dollar") -> home(country).takeIf { it in DOLLARS } ?: "USD"
            m == "£" || m.startsWith("pound") -> "GBP"
            m == "€" || m.startsWith("euro") -> "EUR"
            m == "¥" -> if (country == "CN") "CNY" else "JPY"
            m.startsWith("dh") || m.startsWith("dirham") || m == "درهم" -> "AED"
            m == "ريال" -> if (country == "QA") "QAR" else "SAR"
            m == "دينار" -> if (country == "BH") "BHD" else "KWD"
            m == "rm" || m == "ringgit" -> "MYR"
            m == "rmb" -> "CNY"
            m == "s$" -> "SGD"
            m == "a$" -> "AUD"
            else -> m.uppercase()
        }
    }

    private val DOLLARS = setOf("USD", "SGD", "AUD", "CAD", "HKD", "NZD")
    private fun home(country: String) =
        if (country.length != 2) "" else runCatching { Currency.getInstance(java.util.Locale.Builder().setRegion(country).build())?.currencyCode }.getOrNull().orEmpty()

    internal fun decimals(currency: String?) =
        currency?.let { runCatching { Currency.getInstance(it).defaultFractionDigits }.getOrNull() } ?: 2

    /** "1,38,001.00", "2.480,00", "54,95": the last separator is the decimal point if one or two digits follow it. */
    private fun minor(number: String, currency: String?): Long? {
        val places = decimals(currency)
        val at = number.indexOfLast { it == '.' || it == ',' }
        val after = if (at < 0) 0 else number.length - at - 1
        val point = at >= 0 && (after in 1..2 || (places == 3 && after == 3 && number[at] == '.'))
        val whole = (if (point) number.substring(0, at) else number).filter { it.isDigit() }
        if (whole.length > 12) return null
        val value = BigDecimal(if (point) "$whole.${number.substring(at + 1)}" else whole)
        return value.movePointRight(places).toLong()
    }

    // Direction and status

    private val NOT_A_MOVE = words("credit ?card|debit ?card|cr\\.? ?card|direct debit|credit limit|क्रेडिट कार्ड|डेबिट कार्ड")
    private val DEBIT = words(
        "\\b(?:debited|debit|dr|spent|sent|paid|withdrawn|withdrawal|purchase|transferred|charged|charge|deducted|swiped|recovered|fee|pay ho|done at|was used|used at|using|swipe|will leave|goes out|kartenzahlung|lastschrift|abgebucht|afschrijving)\\b|" +
            "\\bkat(?:a|e)?\\b|\\bkateng|\\bkharch|डेबिट|\\bnikal|\\bupi se gay|निकाल|निकासी|भेज|काट|कटे|कटा|खर्च|خصم|سحب|شراء|消费|消費|支出|扣款|取款",
    )
    private val CREDIT = words(
        "\\b(?:credited|credit|cr|received|deposit|deposited|added|refund|refunded|reversed|reversal|cashback|arrived|posted|gutschrift|jama|aaya)\\b|क्रेडिट|aa gay|add ho|जमा|प्राप्त|मिले|إيداع|إضافة|存入|收到|到账|入账|退款",
    )
    private val SUCCEEDED = words("\\b(?:transaction|txn|payment|imps|neft|upi|autopay|mandate)\\b")

    private fun direction(text: String): Direction? {
        val t = NOT_A_MOVE.replace(text) { " ".repeat(it.value.length) }
        val out = DEBIT.find(t)?.range?.first
        val inn = CREDIT.find(t)?.range?.first
        return when {
            out != null && (inn == null || out < inn) -> Direction.OUT
            inn != null -> Direction.IN
            // A card alert that shows the limit left is a spend, whatever its words.
            SUCCEEDED.containsMatchIn(t) || (CARD.containsMatchIn(text) && LIMIT_LEFT.containsMatchIn(text)) -> Direction.OUT
            else -> null
        }
    }

    private val LIMIT_LEFT = words("\\b(?:avl|available) ?\\.?(?:credit )?(?:limit|lmt)")
    private val BALANCE_WORD = words("(?<![a-z])bal(?:ance)?(?![a-z])|शेष|बैलेंस|\\bsaldo\\b|kontostand")
    // With no verb, where the reader's account stands says which way: from it, into it, or a card used at a shop.
    private val OUT_OF = words("\\b(?:from|left) (?:your |ur )?(?:\\S{1,12} ){0,2}?(?:a/c|acct?\\b|account|wallet|ca\\b)|(?:khat[ae]|account|a/c|wallet)\\b.{0,20}? se\\b")
    private val INTO = words("\\b(?:in|into|to) (?:your |ur )(?:\\S{1,12} ){0,4}?(?:a/c|acct?\\b|account|wallet)|(?:account|a/c|wallet)\\b.{0,20}? (?:me|mein)\\b")

    private fun placed(text: String): Direction? = when {
        INTO.containsMatchIn(text) -> Direction.IN
        OUT_OF.containsMatchIn(text) || (CARD.containsMatchIn(text) && text.contains(" at ", true)) -> Direction.OUT
        else -> null
    }

    private val CARD = words("(?<![a-z])card\\b|कार्ड|信用卡|بطاقة")
    private val ACCOUNT = words("(?<![a-z])(?:a/c|acct?\\b|account)|खात[ाे]|\\bkhat[ae]\\b")
    private val FAILED_WORDS = words(
        "\\bdeclined\\b|unsuccessful|\\bfailed\\b|\\bfail ho|विफल|असफल|returned unpaid|\\bbounced\\b|fehlgeschlagen|abgelehnt|no (?:money|amount) (?:has been |was |is )?(?:debited|deducted)|blocked a (?:charge|transaction)|\\bnot (?:completed|(?:been )?debited)|could not be (?:processed|completed)|失败|رفض",
    )
    private val REVERSED_DONE = words("has been reversed|reversed to|is reversed|credited back")
    private val REVERSED_WORDS = words("(?<!will be )\\breversed\\b|credited back|\\breversal\\b")
    private val NOTICE_WORDS = words(
        "(?:set up|registered|created|activated)\\b.{0,40}?mandate|mandate\\b.{0,40}?(?:registered|set up|created)|converted in|\\blien\\b|\\bblocked in\\b|blocked till|will be disbursed|\\brefund\\b.{0,60}?\\bwill be\\b|will be refunded",
    )
    private val CARD_RECEIVED = words(
        "payment\\b.{0,60}?\\breceived\\b.{0,40}?card\\b|\\breceived\\b.{0,20}?payment\\b.{0,100}?card\\b|payment\\b.{0,40}?(?:credited|posted) to .{0,30}?card\\b",
    )
    private val STATEMENT_WORDS = words(
        "statement (?:for|of) (?:your )?(?:\\S{1,12} ){0,3}?card|statement (?:is )?(?:generated|ready|sent)|card\\b.{0,30}?statement (?:is|for|of|:)|total (?:amount |amt )?due|total of .{0,40}?due|\\bbill\\b.{0,50}?\\bgenerated|min(?:imum)?\\.? (?:amt |amount )?due",
    )
    private val CARD_DUE = words("\\bdue\\b|bharna|देय")
    private val CARD_DEBIT = words(
        "(?:towards|for) [^.;]{0,40}?card\\b[^.;]{0,30}?(?:payment|bill|dues)|towards (?:your )?(?:\\S{1,12} ){0,3}?(?:credit card|cc\\b)|card bill payment",
    )
    private val OWN = words(
        "\\bown (?:[\\w-]{1,12} ){0,3}?(?:a/c|acct?\\b|account)|self[- ]?transfer|\\bto self\\b|/self[-/ ]|(?:added|loaded) to your .{0,30}?wallet from|खुद के खाते|wallet (?:me|mein) .{0,30}?add ho|from .{0,40}?a/c.{0,60}?\\bto your (?:\\S{1,12} ){0,2}?a/c",
    )
    private val UPCOMING_WORDS = words(
        "will (?:be )?(?:auto[- ]?)?(?:debited|charged|deducted|debit)|will leave|goes out|\\bis due\\b|\\bdue (?:on|by|tomorrow|today|hai)\\b|auto[- ]?pay on|\\bupcoming\\b|debit hog|keep sufficient|will run from|\\bkateng|\\bkatega|kat jayeng|\\bbharna|काटे जा|कटेंगे|कटेगा|काटा जाएगा",
    )
    private val REFUND_WORDS = words("\\brefund|रिफंड|退款|rückerstattung")
    private val BILL_WORDS = words("\\bdue\\b|payable|pay by|pay before|clear it by|auto[- ]?pay|bharna|देय")
    private val RECEIPT_WORDS = words("(?:received|thank you for) (?:your |the )?payment|payment\\b.{0,50}?\\b(?:received|successful)")

    // Account

    private val GERMAN_ENDING = words("endziffern? ?\\d{3,4}(?!\\d)")
    private val NOT_ACTED = words("(?:loan|payee|beneficiary|deposit)\\b.{0,12}$")

    /** Endings in order, each with whether it belongs to something other than the account acted on. */
    private fun endings(text: String): List<Pair<String, Boolean>> {
        val masked = Facts.MASKED.findAll(text).filter { !Facts.OTHER_NUMBER.containsMatchIn(text.substring(maxOf(0, it.range.first - 24), it.range.first)) }
        return (Facts.ENDING.findAll(text) + masked + GERMAN_ENDING.findAll(text)).sortedBy { it.range.first }.filter { m -> text.getOrNull(m.range.last + 1).let { it == null || it !in 'a'..'z' && it !in 'A'..'Z' && it != '*' } }.map { m ->
            val digits = m.value.takeLastWhile { it.isDigit() }
            digits.takeLast(4) to NOT_ACTED.containsMatchIn(text.substring(maxOf(0, m.range.first - 20), m.range.first))
        }.filter { it.first.length >= 2 }.toList()
    }

    private val CREDIT_CARD = words("credit ?card|cr\\.? ?card|क्रेडिट कार्ड|信用卡")
    private val DEBIT_CARD = words("debit ?card|डेबिट कार्ड")
    private val WALLET = words("\\bwallet\\b|fastag|pay balance")

    private fun instrument(text: String, limit: Boolean, balance: Boolean, status: Status, ending: Boolean): Instrument {
        val account = ACCOUNT.containsMatchIn(text)
        return when {
            status == CARD_BILL_DEBIT -> Instrument.ACCOUNT
            CREDIT_CARD.containsMatchIn(text) -> Instrument.CREDIT_CARD
            // A fee for a debit card is taken from the account.
            DEBIT_CARD.containsMatchIn(text) && !account -> Instrument.DEBIT_CARD
            WALLET.containsMatchIn(text) -> Instrument.WALLET
            CARD.containsMatchIn(text) && !account ->
                if (limit || status == STATEMENT) Instrument.CREDIT_CARD else if (balance) Instrument.DEBIT_CARD else Instrument.CARD
            account || ending -> Instrument.ACCOUNT
            else -> Instrument.UNKNOWN
        }
    }

    private val BANK_HINT = Regex("(?<!\\w)(?:HDFC|ICICI|SBI|Axis|Kotak|PNB|Canara|IDFC|IndusInd|RBL|HSBC|[A-Z][a-z]{2,15} Bank)(?!\\w)")

    // Merchant: the name in the place a name stands, not a sentence template.

    private val UPI_PATH = words("(?:upi|imps)/p2[am]/\\d{1,20}/([^/]{2,40})")
    private val INFO = words("\\binfo ?[:*-]{0,3} ?(?:neft[/ -](?:[a-z]{0,6}\\d{1,20}/)?|ach[ *]?(?:d- ?)?|nach-)?(.{2,40})")
    private val CREDITED_AFTER = words("; ?([^;.]{2,40}?) credited")
    private val BEFORE_KO = Regex("((?:[A-Z\\u0900-\\u097F][^ ,.]{0,20} ){1,3})(?:ko|को|par|me) ")
    private val BHEJA = words("\\bbheja (.{2,30}?) ne\\b")
    private val PREPOSITION = words("(?<![a-z])(trf to|at|to|towards|from|for|by|on|bei|par|with|لدى) (?:vpa )?(?=(.{2,48}))")
    private val OUT_ORDER = listOf("trf to", "at", "bei", "لدى", "to", "towards", "for", "on", "with")
    private val IN_ORDER = listOf("from", "by", "at", "towards", "for")
    private val STOP = words(
        " (?:on|ref|refno|upi|via|from|with|has|have|is|was|using|by|successful|not|avl|bal|ka|ko|se|thru|through|of|for|will|goes|mandate|to|in|at|into|credited|received)\\b|[,;:!?(|]|\\.(?= |$)| - |-\\d| \\d{1,2}[-/]\\d",
    )
    private val PREFIX = words("^(?:(?:neft|imps|upi|ach)(?: cr)?[-/ ]+|(?:mr|mrs|ms|shri|smt)\\.? |(?:salary|dividend|rent|bbps|nach)[-/]|(?:को|aapne) )")
    private val NOT_A_NAME = words(
        "^(?:a/?c|acct?|account|your|you|ur|(?-i:the|a|an)|this|our|block|dial|self|own|linked|net ?banking|avoid|report|stop|know|sms|call|details|more|bill payment|any)\\b|\\b(?:a/c|account|card|wallet|bank|balance)\\b|^\\d",
    )
    private val TAIL = words("(?: (?:salary|sal(?: [a-z]{3})?|sip|(?:loan )?emi))+$")
    private val BEFORE_LIMIT = Regex("\\d (?:IST )?([A-Z][A-Z&' .]{2,30}?) (?=Avl|AVL)")
    private val UPI_ID = Regex("(?<![\\w.-])([\\w.-]{2,30})@[a-z]{2,15}(?![\\w.])")
    private val ODD = Regex("[^\\p{L}\\p{M}\\p{N} &'@_.,;:!?(|*/-]")

    private fun merchant(text: String, way: Direction?): String? {
        fun first(regex: Regex) = regex.findAll(text).firstNotNullOfOrNull { name(it.groupValues[1]) }
        first(UPI_PATH)?.let { return it }
        first(INFO)?.let { return it }
        first(CREDITED_AFTER)?.let { return it }
        val found = PREPOSITION.findAll(text).toList()
        for (word in if (way == Direction.IN) IN_ORDER else OUT_ORDER) {
            found.forEach { m -> if (m.groupValues[1].equals(word, true)) name(m.groupValues[2])?.let { return it } }
        }
        return first(BEFORE_KO) ?: first(BHEJA) ?: first(BEFORE_LIMIT) ?: first(UPI_ID)
    }

    private fun name(raw: String): String? {
        var s = PREFIX.replace(raw.trim(), "")
        ODD.find(s)?.let { s = s.substring(0, it.range.first) }
        STOP.find(s)?.let { s = s.substring(0, it.range.first) }
        s = TAIL.replace(s.substringBefore('@').trim(' ', '-', '*', '/', '.', '\''), "")
        return s.takeIf { it.length in 2..40 && it.any(Char::isLetter) && !NOT_A_NAME.containsMatchIn(it) }
    }

    private val REFERENCE = words(
        "(?:(?:upi|imps)/p2[am]/|neft/|\\b(?:upi ref(?: ?no)?|imps ref(?: ?no)?|ref(?:erence)?(?: ?no)?|refno|upi|imps|utr|rrn|txn(?: ?id| ?no)?|cheque(?: no)?|chq(?: no)?|atm|umn)\\b|रेफ|संदर्भ)[ .:#/-]{0,3}([a-z0-9]{6,30})",
    )

    private fun reference(text: String) =
        REFERENCE.findAll(text).map { it.groupValues[1] }.firstOrNull { r -> r.count { it.isDigit() } >= 4 }

    // Dates

    private val MONTHS = "janfebmaraprmayjunjulaugsepoctnovdec"
    private val ISO_DATE = Regex("(?<!\\d)(20\\d\\d)-(\\d\\d)-(\\d\\d)(?!\\d)")
    private val NAMED_DATE = words("(?<!\\d)(\\d{1,2})[-/ .]?(jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]{0,6}(?:[-/ .,']{0,2}(20\\d\\d|\\d\\d)(?![\\d:]))?")
    private val NUMERIC_DATE = Regex("(?<![\\d./-])(\\d{1,2})([-/.])(\\d{1,2})\\2(20\\d\\d|\\d\\d)(?![\\d/])")
    private val SHORT_DATE = words("(?:\\bon |\\bby |\\bkal |\\bdue |\\()(\\d{1,2})/(\\d{1,2})(?![\\d/])")

    /** Every date in the text, in order. One without a year takes the year that puts it nearest [near]. */
    internal fun dates(text: String, near: LocalDate, country: String): List<LocalDate> {
        fun date(y: String, month: Int, day: Int): LocalDate? = runCatching {
            if (y.isNotEmpty()) LocalDate.of(y.toInt().let { if (it < 100) 2000 + it else it }, month, day)
            else (-1..1).map { LocalDate.of(near.year + it, month, day) }.minByOrNull { Math.abs(it.toEpochDay() - near.toEpochDay()) }
        }.getOrNull()
        val found = ArrayList<Pair<Int, LocalDate?>>()
        ISO_DATE.findAll(text).forEach { val (y, m, d) = it.destructured; found += it.range.first to date(y, m.toInt(), d.toInt()) }
        NAMED_DATE.findAll(text).forEach { val (d, m, y) = it.destructured; found += it.range.first to date(y, MONTHS.indexOf(m.lowercase()) / 3 + 1, d.toInt()) }
        NUMERIC_DATE.findAll(text).forEach {
            val (a, _, b, y) = it.destructured
            found += it.range.first to if (country == "US") date(y, a.toInt(), b.toInt()) else date(y, b.toInt(), a.toInt())
        }
        SHORT_DATE.findAll(text).forEach {
            val (a, b) = it.destructured
            found += it.range.first to if (country == "US") date("", a.toInt(), b.toInt()) else date("", b.toInt(), a.toInt())
        }
        return found.sortedBy { it.first }.mapNotNull { it.second }
    }

    private val TOMORROW = words("\\btomorrow\\b")
    private val TODAY = words("\\bdue today\\b")

    /** The latest date that is not long past: a statement gives its own date before the one to pay by. */
    private fun dueDay(text: String, dates: List<LocalDate>, received: LocalDate): Long? =
        dates.map { it.toEpochDay() }.filter { it >= received.toEpochDay() - 5 }.maxOrNull() ?: when {
            TOMORROW.containsMatchIn(text) -> received.toEpochDay() + 1
            TODAY.containsMatchIn(text) -> received.toEpochDay()
            else -> null
        }
}
