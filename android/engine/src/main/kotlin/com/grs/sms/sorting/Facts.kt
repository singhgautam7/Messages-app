package com.grs.sms.sorting

import com.grs.sms.sorting.Idea.*

/** One message read once: its figures by pattern, its words by idea. The rules look only at these. */
internal class Facts(val text: String, address: String, country: String) {
    class Hit(val ideas: List<Idea>, val from: Int, val to: Int)

    val isPerson = address.isNotEmpty() && Senders.type(address) == Senders.Type.NUMBER

    val hits: List<Hit> = read(text, Lexicon.root)
    private val seen = java.util.EnumSet.noneOf(Idea::class.java).apply {
        hits.forEach { addAll(it.ideas) }
        if (isPerson) read(text, Lexicon.scamRoot).forEach { addAll(it.ideas) }
    }

    fun has(idea: Idea) = idea in seen
    fun any(vararg ideas: Idea) = ideas.any { it in seen }
    private fun first(vararg ideas: Idea) = hits.firstOrNull { h -> ideas.any { it in h.ideas } }?.from ?: Int.MAX_VALUE
    private fun count(vararg ideas: Idea) = ideas.count { it in seen }

    val sender = Senders.kind(address, country)

    private val money by lazy { any(DONE, MOVE, FAILED, BALANCE, DUE) }
    val amount by lazy {
        AMOUNT.containsMatchIn(text) || (any(DONE, MOVE, FAILED, BALANCE) && BARE_AMOUNT.containsMatchIn(text)) ||
            // "ATM WDL 5000": a plain number right behind the verb, once an account is named too.
            (ending && hits.any { (DONE in it.ideas || MOVE in it.ideas) && BARE_NEXT.matchesAt(text, it.to) })
    }

    /** The reader's own account or card, by its last digits. A policy or consumer number may be masked too. */
    val ending by lazy {
        ENDING.containsMatchIn(text) || MASKED.findAll(text).any { m ->
            !OTHER_NUMBER.containsMatchIn(text.substring(maxOf(0, m.range.first - 24), m.range.first)) &&
                (any(ACCOUNT, RAIL, DONE, MOVE, BALANCE) || bankNamed || sender == Senders.Kind.BANK)
        }
    }
    private val bankNamed by lazy { BANK_NAME.containsMatchIn(text) }
    val link by lazy { LINK.containsMatchIn(text) }
    val phone by lazy { PHONE.containsMatchIn(text) }

    /** Words that only a seller uses. */
    val sells by lazy { has(OFFER) || pitch || DISCOUNT.containsMatchIn(text) || PROMO_CODE.containsMatchIn(text) }

    val offer by lazy {
        // Words like "free" or "now" are everywhere. Together they sell, unless the text reports on something.
        val hints = count(CALL_TO_ACTION, PRICE, PERK, HURRY, SMALL_PRINT)
        sells ||
            (has(PERK) && has(CALL_TO_ACTION) && !any(STATE, BILL, DUE, DONE, PARCEL)) ||
            hints >= if (any(STATE, BILL, DUE, DONE, VISIT, PARCEL)) 3 else 2
    }

    /** Money that has not moved, worded as if it had, or a loan for sale. */
    private val pitch by lazy {
        PITCH.containsMatchIn(text) || (text.contains("emi", true) && CONVERT.containsMatchIn(text) && !(ending && (any(STATE, ORDERED) || LEFT_ON_CARD.containsMatchIn(text)))) || (has(LOAN) && any(CALL_TO_ACTION, PRICE, PERK, OFFER) && !has(DUE) && !(ending && has(DONE)))
    }

    /** Amount, and whose money it is. An account ending needs no verb; anything weaker does. */
    val transaction by lazy {
        when {
            !amount || pitch -> false
            ending -> has(DONE) || (!offer && (any(MOVE, FAILED, BALANCE, DUE) || !(has(CALL_TO_ACTION) && link)))
            !money -> false
            sender == Senders.Kind.BANK -> !offer || has(DONE)
            offer || any(BILL, VISIT, PARCEL, RIDER) -> false
            else -> OWN.containsMatchIn(text) || (any(RAIL, ACCOUNT) || bankNamed) && any(DONE, FAILED, MOVE) && !has(GOODS)
        }
    }

    /** Something of the reader's that moves, and is not a passenger, a visitor or money. */
    val delivery by lazy {
        val courier = sender == Senders.Kind.COURIER
        val moving = any(DELIVER, SHIP, MOTION, DEPOT)
        val thing = any(PARCEL, GOODS)
        when {
            // Before the refund line: a cancelled order usually speaks of its refund too.
            has(GOODS) && has(CANCELLED) && !any(VISIT, BILL) && !offer -> true
            has(VISIT) && !any(DELIVER, SHIP) -> false
            // "Refund for your returned item" is about money; "we picked up your return, refund follows" is not.
            has(REFUND) && first(REFUND) < first(DELIVER, SHIP, MOTION, DEPOT) -> false
            offer && !(moving && (TRACKING.containsMatchIn(text) || YOURS.containsMatchIn(text))) -> false
            // A "package" is also a holiday or a tariff.
            has(RIDER) || (has(PARCEL) && !has(BILL)) -> true
            thing -> moving || has(ORDERED)
            courier -> moving || has(ORDERED)
            else -> (has(DELIVER) && (any(MOTION, DEPOT, SHIP, ACCOUNT, FAILED) || TRACKING.containsMatchIn(text))) ||
                (has(SHIP) && !any(BILL, DONE, REFUND, PERK)) || (has(MOTION) && has(DEPOT))
        }
    }

    internal companion object {
        private const val CURRENCY = "(?<![a-z])(?:rs\\.?:?|inr|aed|dhs?\\.?|sgd|usd|gbp|eur|aud|sar|qar|kwd|omr|bhd|chf|cad|hkd|nzd|myr|rm|cny|rmb|jpy)|[₹£€$¥]|रु\\.?"
        private val AMOUNT = words(
            "(?:$CURRENCY) ?:?\\d|\\d ?(?:(?:eur|euros?|aed|dirhams?|dollars?|pounds?|sgd|usd|gbp|rs|inr|rupees?|rupaye?|rupay|lakhs?|ringgit)\\b|/-|[€£₹元]|块|درهم|ريال|دينار|रुपय|रुपए|रु)|" +
                "(?:debited|credited|deducted) (?:by|for|with) \\d",
        )
        private val BARE_AMOUNT = Regex("(?<![\\d.,/:-])\\d{1,3}(?:,\\d{2,3}){0,4}\\.\\d{2}(?![\\d.:/-])|(?<![\\d.,/:-])\\d{4,7}\\.\\d{2}(?![\\d.:/-])")
        private val BARE_NEXT = Regex(" (?:\\d{1,3}(?:,\\d{2,3}){1,3}|\\d{2,7})(?![\\w/:-]|[.,]\\d)")

        val MASKED = words("(?:(?<![a-z])(?:x{1,12}|n{2,6})|[*•·#…]{1,12}|\\.{2,6}) ?-?\\d{3,6}(?!\\d)|(?<![a-z\\d])x{2,12}\\d{2}(?!\\w)")
        val ENDING = words(
            "(?:\\bending(?: in| with| on)?|\\bends(?: in| with)|\\bendet auf|\\bendend auf|\\bendung|eindigend op|(?<![a-z])(?:sb|cc)|\\bberakhir|尾号为?|尾號|المنتهي\\p{L}{0,2}(?: ب\\p{L}{0,4})?|" +
                "(?:(?<![a-z])(?:a/?c|acct?|account|card|konto|karte|checking|savings|khat[ae]|khaat[ae]|kad|akaun|rekening)|खात[ाे]|कार्ड)(?: ?(?:no|number|नंबर)\\b\\.?)?)" +
                " ?[(:#ـ-]? ?(?:\\d{2,4}/)?(?:x|\\*){0,12} ?\\d{3,6}(?![\\d/-])",
        )
        /** Labels of numbers that are not an account. */
        val OTHER_NUMBER = words("(?:policy|consumer|customer|ca|bp|rr|meter|vehicle|mobile|phone|subscriber|connection|pnr|order|ref|flat|folio)\\b[^\\d]{0,12}$")
        private val BANK_NAME = Regex("(?<!\\w)(?!Your|The|Our|Any|Dear|My)[A-Z][A-Za-z]{1,15} (?:Bank|BANK)\\b|बैंक|银行")
        private val OWN = words("\\b(?:your|ur|aapke?|aapka|apke) (?:[a-z&]{1,20} ){0,3}?(?:account|acct?|a/c|card|wallet|khat[ae]|khaate)\\b|\\bwallet\\b|\\bpay balance\\b|आपके (?:\\S{1,20} ){0,3}?(?:खाते|कार्ड)|حسابك|بطاقتك|您.{0,6}(?:账户|卡)")

        private val DISCOUNT = words(
            "(?<!\\d)\\d{1,3} ?% ?(?:\\S{1,8} )?(?:off\\b|instant|discount|cashback|chhoot|की छूट|छूट|تخفيض|rabatt)|-\\d{1,2} ?%|(?:$CURRENCY) ?[\\d,]{1,9} ?off\\b|" +
                "\\b(?:flat|extra) (?:rs\\.? ?|[₹£$€] ?)?\\d|\\b(?:buy|book) \\d .{0,20}?\\bget\\b|\\b\\d for (?:\\d|the price)|\\b\\d{1,2}x (?:reward|point)|\\d(?:/-)?(?: ?/ ?(?:month|mo|year|yr|day))?\\*|\\*on |" +
                "\\b(?:get|earn|win|save|avail|spend)\\b.{0,30}?(?:(?:$CURRENCY) ?\\d|\\d ?%|cashback|points)|" +
                "\\b(?:from|starting|only|just|sirf|at) (?:at )?(?:rs\\.? ?|[₹£$€] ?)\\d[\\d,]{0,8}(?:/-)?(?:!|\\*| (?:mein|me|only|onwards))|\\bstart(?:s|ing)?(?: at| from)? ?@? ?(?:$CURRENCY) ?\\d|(?:$CURRENCY) ?[\\d,]{1,9} (?:mein|me|में)\\b|limit of (?:rs|₹|inr)|\\bemi\\b.{0,20}?\\bat \\d",
        )
        // Capitals matter: "code EATWELL" is a promo code, "code shortly" is not.
        private val PROMO_CODE = Regex("(?i:code|promo|coupon):? (?=[A-Z0-9]{0,12}?[A-Z]{3})[A-Z0-9]{3,}\\b")
        private val PITCH = words(
            "pre-?approved|limit unlocked|ready to be (?:credited|disbursed)|(?:credited|debited)(?:\\*|\\?| limit)|\\*on |" +
                "\\b(?:apply|get|instant|avail)\\b.{0,40}?\\bloan\\b|\\bloan\\b.{0,40}?\\b(?:offer|apply|eligible|approved)\\b|\\b(?:increase|raise|enhance)\\b.{0,20}?\\blimit\\b|approved for you|\\bwill be disbursed",
        )

        /** What is left after a spend: an account being reported on, with an offer to convert behind it. */
        private val LEFT_ON_CARD = words("\\b(?:available|avail\\.?|avl\\.?|avbl\\.?) (?:credit )?(?:limit|lmt)\\b")

        /** An offer, unless it reports the reader's own request as done. */
        private val CONVERT = words("\\b(?:convert|turn|split|change)\\b.{0,60}?\\bemis?\\b")

        /** With a scheme, with a path, or a bare domain. Found from its last dot, which keeps the search linear. */
        private val LINK = words(
            "https?://|\\bwww\\.|(?<=[a-z0-9-])\\.(?:[a-z]{2,24}/|(?:com|in|net|org|co|info|xyz|top|site|online|shop|link|app|live|club|io|ly|uk|de|ae|sg|my|us|example|test)\\b)",
        )
        private val PHONE = Regex("(?:\\+\\d|(?<!\\d)\\d[ -]?\\d)(?:[ -]?\\d){7,13}(?!\\d)")

        private val TRACKING = words(
            "\\b(?:awb|tracking|order|consignment|shipment|docket|parcel|package|article|item)(?: (?:id|no\\.?|number))? ?[#:(]? ?(?=[a-z-]{0,10}+\\d)[a-z0-9-]{4}|(?<![a-z0-9])[a-z]{1,4}\\d{7,}",
        )
        private val YOURS = words("(?:\\b(?:your|ur|aapka|aapki|apka|ihre?)\\b|आपका).{0,40}?(?:order|parcel|package|pkg|shipment|item|paket|ऑर्डर|पार्सल)")

        fun read(text: String, root: Lexicon.Node): List<Hit> {
            val hits = ArrayList<Hit>()
            var i = 0
            while (i < text.length) {
                val start = text[i]
                val joined = Lexicon.isJoined(start)
                if (!joined && !Lexicon.isLetter(start) || !joined && i > 0 && Lexicon.isLetter(text[i - 1]) && !Lexicon.isJoined(text[i - 1])) {
                    i++
                    continue
                }
                var node = root
                var at = i
                var end = -1
                var ideas: List<Idea>? = null
                fun found(more: List<Idea>, to: Int) {
                    ideas = if (to == end) ideas.orEmpty() + more else more
                    end = to
                }
                while (at < text.length) {
                    if (Lexicon.isLetter(text[at])) {
                        node = node.next[text[at].lowercaseChar()] ?: break
                        at++
                    } else {
                        // Spaces and punctuation join the words of a phrase; digits and the end of a sentence do not.
                        node = node.next[' '] ?: break
                        val gap = at
                        while (at < text.length && !Lexicon.isLetter(text[at]) && !text[at].isDigit()) at++
                        if (at == text.length || text[at].isDigit() || SENTENCE_END.containsMatchIn(text.substring(gap, at))) break
                    }
                    node.stem?.let { found(it, if (joined) at else wordEnd(text, at)) }
                    if (at == text.length || !Lexicon.isLetter(text[at])) node.word?.let { found(it, at) }
                }
                if (ideas == null) {
                    i++
                    continue
                }
                if (ideas!!.isNotEmpty()) hits += Hit(ideas!!, i, end)
                i = maxOf(end, i + 1)
            }
            return hits
        }

        private val SENTENCE_END = Regex("[.!?] |[|।]")

        private fun wordEnd(text: String, from: Int): Int {
            var i = from
            while (i < text.length && Lexicon.isLetter(text[i])) i++
            return i
        }
    }
}
