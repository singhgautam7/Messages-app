package com.grs.sms.money

import com.grs.sms.Category
import com.grs.sms.money.Status.*
import com.grs.sms.sorting.Banks
import com.grs.sms.sorting.Facts
import com.grs.sms.sorting.Idea
import com.grs.sms.sorting.Idea.*
import com.grs.sms.sorting.Idea.BALANCE
import com.grs.sms.sorting.Idea.FAILED
import com.grs.sms.sorting.Idea.REFUND
import com.grs.sms.sorting.Idea.STATEMENT
import com.grs.sms.sorting.Senders
import com.grs.sms.sorting.normalise
import com.grs.sms.sorting.words
import java.math.BigDecimal
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.util.Currency
import kotlin.math.abs

/**
 * Reads the money facts of one message (05 section 3). Every number is found once and given a role by its neighbours,
 * every word an idea by [MoneyWords]; the event is decided from those alone, and names are what is left standing in a slot.
 */
object MoneyReader {
    fun read(input: MoneyText): MoneyFacts? {
        if (input.isOtp || input.scam) return null
        // Bills come from any business that is not selling, a city's water board among them (05 section 5.5).
        if (input.category != Category.TRANSACTIONS && input.category !in setOf(Category.OTHERS, Category.GOVERNMENT, Category.BILLS)) return null
        if (input.category != Category.TRANSACTIONS && Senders.type(input.address) == Senders.Type.NUMBER) return null
        return Reading(input).facts()
    }

    internal fun decimals(currency: String?) =
        currency?.let { runCatching { Currency.getInstance(it).defaultFractionDigits }.getOrNull() } ?: 2
}

// ponytail: only the first 2000 characters are read, which bounds any text; an SMS alert is far shorter.
private const val MAX = 2000

private enum class Role { AMOUNT, BALANCE, LIMIT, MINIMUM, TOTAL, CHARGE, NONE }
private class Figure(val amount: Long, val currency: String?, val role: Role, val from: Int, val to: Int, val sign: Char)
private class Ending(val digits: String, val from: Int, val to: Int)

/** Anything already read is blanked in [left], so no number has two roles and no name runs across one. */
private const val BLANK = '¦'

private class Reading(private val input: MoneyText) {
    private val text = normalise(input.body.take(MAX).replace('\n', BLANK)).take(MAX).replace("¦ ", "¦").replace("¦", " ¦ ")
    private val received = Instant.ofEpochMilli(input.timeMs).atZone(ZoneId.of(input.zone)).toLocalDate()
    private val bank = Banks.nameOf(input.address, input.country)
    private val left = text.toCharArray()
    private val hits: List<Facts.Hit>
    /** Start of the sentence each character is in. */
    private val sentence = IntArray(text.length + 1)

    init {
        val ends = SENTENCE_END.findAll(text).map { it.range.first + 1 }.toList() + text.length
        var from = 0
        for (end in ends) { for (i in from until end) sentence[i] = from; from = end }
        sentence[text.length] = sentence[maxOf(0, text.length - 1)]
        val all = Facts.read(text, MoneyWords.root)
        for (h in all) if (ASIDE in h.ideas && left[h.from] != BLANK) {
            val end = ends.first { it > h.from }
            val comma = if (text.startsWith("avoid", h.to - 5, true)) text.indexOf(',', h.to).takeIf { it in 0 until end } else null
            blank(h.from, comma ?: end)
        }
        hits = all.filter { left[it.from] != BLANK }
    }

    private val dates = Dates.find(String(left), received, input.country).onEach { blank(it.from, it.to) }
    private val endings = endings().onEach { blank(it.from, it.to) }
    private val reference = reference()
    private val figures = figures().onEach { blank(it.from, it.to) }

    private fun blank(from: Int, to: Int) = left.fill(BLANK, from, to)
    private fun has(vararg ideas: Idea) = hits.any { h -> ideas.any { it in h.ideas } }
    private fun near(a: Int, b: Int) = sentence[a] == sentence[b]
    /** Hits of the sentence around [at]. */
    private fun around(at: Int, vararg ideas: Idea) = hits.filter { h -> near(h.from, at) && ideas.any { it in h.ideas } }
    private fun coming(at: Int) = around(at, WILL).isNotEmpty()

    fun facts(): MoneyFacts? {
        fun figure(role: Role) = figures.firstOrNull { it.role == role }
        // "Statement: balance 389.15, minimum 12.00": there it is what is owed.
        val owed = if (has(CARD) && has(STATEMENT, MINIMUM) && !has(OUT, IN, SEND)) figure(Role.TOTAL) ?: figure(Role.BALANCE) else null
        val balance = figure(Role.BALANCE)?.takeIf { it !== owed }
        val limit = figure(Role.LIMIT)
        val asked = has(STATEMENT, DUE, TOTAL, MINIMUM, BILL)
        // Money that did move, told before what is now owed: the amount is that one and the total is only stated.
        val moved = figure(Role.TOTAL)?.let { total -> figures.firstOrNull { it.role == Role.AMOUNT && it.from < total.from && done(it.from) } }
        val main = moved ?: owed ?: (if (asked) figure(Role.TOTAL) else null) ?:
            figures.firstOrNull { it.role == Role.AMOUNT && around(it.from, OUT, IN, SEND, MOVE, BACK, REFUND, FAILED, DUE).isNotEmpty() } ?: figure(Role.AMOUNT) ?: figure(Role.TOTAL) ?: figure(Role.CHARGE) ?:
            // A mandate has only its ceiling: "up to Rs 1,500".
            (if (has(SETUP)) figure(Role.NONE) else null)
        val direction = direction(main)
        var status = status(main, balance ?: limit, direction, moved != null)

        val dueDay = if (status == UPCOMING || status == Status.STATEMENT || status == BILL_DUE) dueDay() else null
        if (input.category != Category.TRANSACTIONS) {
            // Only bills, a card statement, a biller's receipt and a stated balance are money here (05 section 5.5).
            // A provident fund or toll tag says what it holds; money it mentions beside that is no entry of the reader's.
            // What is left on a prepaid number is not the reader's bank balance.
            val holds = dueDay == null && balance != null && !has(OUT) && input.category != Category.BILLS
            if (main == null && !holds) return null
            status = when {
                holds -> Status.BALANCE
                main == null -> return null
                dueDay != null -> if (status == Status.STATEMENT) Status.STATEMENT else if (coming(main.from) && AUTO.containsMatchIn(text)) UPCOMING else BILL_DUE
                input.category == Category.GOVERNMENT -> return null
                // A payment that did not go through, and a mandate switched on: nothing moved, still worth showing.
                status == Status.FAILED && has(MOVE) && input.category != Category.BILLS -> status
                status == NOTICE && has(SETUP) && AUTO.containsMatchIn(text) -> status
                has(MOVE, SEND, BILL) && (has(IN) || PAID_BY.containsMatchIn(text)) && !coming(main.from) -> RECEIPT
                input.category == Category.BILLS -> return null
                bank != null && direction != null -> NOT_UNDERSTOOD
                else -> return null
            }
        } else {
            // A biller, not a bank, writes that the payment came in: it left the reader.
            if (status == POSTED && direction == Direction.IN && bank == null && endings.isEmpty() && GOT_PAYMENT.containsMatchIn(text) && BILLER_NUMBER.containsMatchIn(text)) status = RECEIPT
            val moved = status == POSTED || status == REVERSED || status == Status.REFUND
            if (moved && (main == null || status == POSTED && (direction == null || strangeVerb(main)))) {
                if (main == null && direction == null) return null
                status = NOT_UNDERSTOOD
            }
            if (main == null && balance == null && limit == null && status != NOT_UNDERSTOOD) return null
        }

        val amount = main?.amount.takeIf { status != Status.BALANCE }
        val way = when (status) {
            RECEIPT -> Direction.OUT
            REVERSED, Status.REFUND, CARD_BILL_RECEIVED -> Direction.IN
            Status.BALANCE, NOTICE -> null
            Status.STATEMENT, BILL_DUE, UPCOMING, CARD_BILL_DEBIT, Status.FAILED -> Direction.OUT
            else -> direction
        }
        // "The debit on 26 Nov has been reversed": that day is the debit's, not the day the money came back.
        val back = if (status == REVERSED && has(OUT)) hits.firstOrNull { BACK in it.ideas }?.from ?: 0 else 0
        val done = dates.filter { it.from >= back }.mapNotNull { d -> d.day(false)?.toEpochDay()?.takeIf { d.spelled || dueDay == null } }.firstOrNull { it != dueDay && abs(it - received.toEpochDay()) <= 7 }
        val ending = ending(way)
        return MoneyFacts(
            amount = amount,
            // UPI is rupees, whatever the alert leaves out.
            currency = main?.currency ?: figures.firstNotNullOfOrNull { it.currency } ?: "INR".takeIf { input.country == "IN" && UPI.containsMatchIn(text) },
            direction = way,
            status = status,
            instrument = instrument(limit != null, balance != null, status, ending != null),
            ending = ending,
            mentions = endings.map { it.digits }.distinct(),
            bank = bank,
            bankHint = BANK_HINT.find(text)?.value,
            merchant = if (status == Status.BALANCE || status == NOT_UNDERSTOOD || status == Status.STATEMENT || status == OWN_TRANSFER) null else merchant(way, status),
            day = done ?: received.toEpochDay(),
            dueDay = dueDay,
            reference = reference,
            balance = balance?.amount,
            limit = limit?.amount,
            minDue = figure(Role.MINIMUM)?.amount,
            totalDue = (figure(Role.TOTAL) ?: owed)?.amount,
            saysFailed = has(FAILED),
            print = text.hashCode(),
            shape = text.filterNot { it.isDigit() }.hashCode(),
        )
    }

    // The event: who did what to whose account, and is it done

    /**
     * The figure at [at] was spent, received or given back already. A statement announced before it keeps its total.
     * ponytail: English verb forms only, and the movement must be told before the total; else it reads as the statement.
     */
    private fun done(at: Int) = !coming(at) && around(at, NOT).isEmpty() && hits.none { STATEMENT in it.ideas && it.from < at } &&
        around(at, OUT, IN, SEND, BACK, REFUND).any { BACK in it.ideas || REFUND in it.ideas || PARTICIPLE.containsMatchIn(text.substring(it.from, it.to)) }

    private fun status(main: Figure?, stated: Figure?, direction: Direction?, moved: Boolean): Status {
        val card = has(CARD) && !(has(DEBIT_CARD) && !has(CREDIT_CARD))
        val at = main?.from ?: 0
        val verbs = around(at, OUT, IN, SEND)
        val back = hits.any { (BACK in it.ideas || REFUND in it.ideas) && !coming(it.from) }
        val failed = hits.any { h -> FAILED in h.ideas && !(EDGE in h.ideas && has(SETUP)) && !(CHARGE in ideasAround(h.from) && around(h.from, OUT).any { it.from < h.from }) } ||
            main != null && around(at, NOT).any { n -> verbs.isEmpty() || verbs.any { denies(n, it) } }
        // "Autopay: Rs 199 to Spotify on 15/12": no verb, and the day is still to come.
        val ahead = verbs.isEmpty() && !has(BILL) && dates.any { d -> d.day(true).let { it != null && it > received } } && has(MOVE)
        val paysCard = direction == Direction.OUT && paysCard()
        return when {
            back && has(REFUND) && (main != null || stated == null) -> Status.REFUND
            // A shop that gives money back refunds it; a bank reverses it.
            back && before(GIVER)?.let { !isBank(it) } == true -> Status.REFUND
            back && (!failed || hits.any { BACK in it.ideas && !coming(it.from) }) -> REVERSED
            failed -> Status.FAILED
            main == null && stated != null && !has(TOTAL) -> Status.BALANCE
            has(BACK, REFUND) -> NOTICE
            has(LOAN) || !moved && has(SETUP) && (has(MOVE, LIMIT) || !has(OUT, SEND)) && verbs.none { OUT in it.ideas && !coming(it.from) } && !(has(DUE) && has(BILL)) -> NOTICE
            card && has(IN) && has(MOVE, SEND, BILL) && !has(OUT, WILL) && (moved || !has(DUE, TOTAL)) -> CARD_BILL_RECEIVED
            card && !moved && !coming(at) && !paysCard && (has(TOTAL, MINIMUM) || has(DUE, STATEMENT, BILL) && !has(OUT)) -> Status.STATEMENT
            coming(at) && has(OUT, MOVE, SEND) || ahead -> UPCOMING
            coming(at) && has(IN) -> NOTICE
            paysCard -> CARD_BILL_DEBIT
            !has(DUE) && ownTransfer(at, direction) -> OWN_TRANSFER
            verbs.any { OUT in it.ideas || IN in it.ideas || SEND in it.ideas } && (moved || around(at, DUE, TOTAL).isEmpty()) -> POSTED
            has(DUE, TOTAL) || has(WILL) || has(BILL) && dates.any { (it.day(true) ?: received) > received } ->
                if (has(BILL) && bank == null && endings.isEmpty()) BILL_DUE else UPCOMING
            else -> POSTED
        }
    }

    /** "was turned aside": something was done to the money that no list knows, and no known verb says more. */
    private fun strangeVerb(main: Figure): Boolean {
        val known = hits.filter { near(it.from, main.from) }
        val done = PASSIVE.findAll(text).filter { near(it.range.first, main.from) }.map { it.groups[1]!! }.filter { it.value.lowercase() !in SETTLED }.toList()
        return done.any { d -> known.none { it.from <= d.range.last && it.to > d.range.first } } &&
            known.none { h -> (OUT in h.ideas || IN in h.ideas || SEND in h.ideas) && PARTICIPLE.containsMatchIn(text.substring(h.from, h.to)) }
    }

    /** "not debited", "debit nahi hua". Not "debited for not keeping the balance" or "debited, wasn't you?". */
    private fun denies(no: Facts.Hit, verb: Facts.Hit): Boolean {
        val gap = if (no.from < verb.from) text.substring(minOf(no.to, verb.from), verb.from) else text.substring(minOf(verb.to, no.from), no.from)
        return gap.none { it in ",;?(" } && gap.split(' ').count { it.isNotBlank() } <= if (no.from < verb.from) 3 else 1
    }

    private fun ideasAround(at: Int) = hits.filter { near(it.from, at) }.flatMapTo(HashSet()) { it.ideas }

    /** An account pays a card: "debited from A/c X towards Credit Card Y", "SBI Card Y payment". */
    private fun paysCard() = has(ACCOUNT, SEND) && hits.any { h ->
        CARD in h.ideas && DEBIT_CARD !in h.ideas && run {
            val lead = text.substring(maxOf(sentence[h.from], h.from - 40), h.from)
            val rest = text.substring(h.to, minOf(text.length, h.to + 30))
            val to = TOWARDS.findAll(lead).lastOrNull()
            (to != null && !FROM_WORD.containsMatchIn(lead.substring(to.range.last + 1)) && (CREDIT_CARD in h.ideas || CARD_BILL.containsMatchIn(rest))) || CREDIT_CARD in h.ideas && CARD_BILL.containsMatchIn(rest)
        } && hits.none { CHARGE in it.ideas && near(it.from, h.from) }
    }

    private fun ownTransfer(at: Int, direction: Direction?): Boolean = around(at, OWN).isNotEmpty() ||
        (if (direction == Direction.IN) FROM_MINE else TO_MINE).containsMatchIn(String(left)) ||
        has(WALLET) && has(IN) && (endings.isNotEmpty() || FROM_BANK.containsMatchIn(text)) ||
        // Between the reader's own kinds of account, or into a deposit of theirs.
        BETWEEN_OWN.containsMatchIn(text) || OUT_OF_DEPOSIT.containsMatchIn(text) || direction == Direction.OUT && INTO_DEPOSIT.containsMatchIn(text)

    private fun direction(main: Figure?): Direction? {
        // Which side of the move the reader's own account stands on. It holds for verbs nobody listed, and settles two that disagree.
        val from = FROM_ME.containsMatchIn(text)
        // "Avl bal in a/c X" says where the balance is, not where the money went.
        val into = INTO_MINE.findAll(text).any { m -> hits.none { BALANCE in it.ideas && it.from < m.range.first && m.range.first - it.to < 12 } }
        if (OUT_OF_DEPOSIT.containsMatchIn(text)) return Direction.IN
        val side = if (from == into) null else if (from) Direction.OUT else Direction.IN
        val verbs = hits.filter { OUT in it.ideas || IN in it.ideas || SEND in it.ideas }
        val beside = verbs.filter { main != null && near(it.from, main.from) }.ifEmpty { verbs }
        if (side != null && beside.any { OUT in it.ideas } && beside.any { IN in it.ideas && OUT !in it.ideas }) return side
        beside.firstOrNull()?.ideas?.let {
            return if (OUT in it) Direction.OUT else if (IN in it) Direction.IN else side ?: if (!from && TO_ME.containsMatchIn(text)) Direction.IN else Direction.OUT
        }
        return when {
            main?.sign == '-' -> Direction.OUT
            main?.sign == '+' -> Direction.IN
            side != null -> side
            has(MOVE, CHARGE) || from || UPI.containsMatchIn(text) || AT.containsMatchIn(text) || has(CARD) && has(LIMIT) -> Direction.OUT
            else -> null
        }
    }

    // Days

    /** The date a cue points at; else the latest one, since a statement gives its own date before the one to pay by. */
    private fun dueDay(): Long? {
        val today = received.toEpochDay()
        var from = 0
        val coming = dates.mapNotNull { d ->
            val cue = text.substring(maxOf(from, sentence[d.from], d.from - 40), d.from)
            val after = text.substring(d.to, minOf(text.length, d.to + 12))
            from = d.to
            d.day(true)?.let { Triple(it.toEpochDay(), DUE_CUE.containsMatchIn(cue) || DUE_AFTER.containsMatchIn(after), d.spelled) }
        }.filter { it.first >= today - 5 }
        return (coming.firstOrNull { it.second && it.third } ?: coming.filter { it.third }.maxByOrNull { it.first } ?: coming.firstOrNull { it.second } ?: coming.firstOrNull())?.first
    }

    // Accounts

    private fun endings(): List<Ending> {
        val now = String(left)
        val masked = Facts.MASKED.findAll(now).filter { !Facts.OTHER_NUMBER.containsMatchIn(now.substring(maxOf(0, it.range.first - 24), it.range.first)) }
        val found = (Facts.ENDING.findAll(now) + masked + LABELLED_ENDING.findAll(now)).sortedBy { it.range.first }.toList()
        // "#552" numbers a shop's branch where the message names the account some other way.
        return found.filter { m -> m.value[0] != '#' || found.all { it.value[0] == '#' } }.mapNotNull { m ->
            val digits = m.value.takeLastWhile { it.isDigit() }
            val next = text.getOrNull(m.range.last + 1)
            if (digits.length < 2 || next != null && (next in 'a'..'z' || next in 'A'..'Z' || next == '*')) null
            else (m.range.last + 1 - digits.length).let { at -> Ending(digits.takeLast(4), at - text.substring(0, at).takeLastWhile { it in "xX*•·#…" }.length, m.range.last + 1) }
        }.distinctBy { it.to }
    }

    /** The account acted on: not a loan or payee, and not the one on the far side of the move. */
    private fun ending(way: Direction?): String? {
        fun lead(e: Ending) = text.substring(maxOf(sentence[e.from], e.from - 36), e.from)
        val mine = endings.filter { !NOT_ACTED.containsMatchIn(lead(it)) }.ifEmpty { endings }
        val far = if (way == Direction.IN) FROM_WORD else TOWARDS
        val near = mine.filter { e -> far.findAll(lead(e)).lastOrNull().let { it == null || way != Direction.IN && NEAR_SIDE.containsMatchIn(lead(e).substring(it.range.last + 1)) } }
        return ((if (way == Direction.IN) near.firstOrNull { YOURS.containsMatchIn(lead(it)) } else null) ?: near.firstOrNull() ?: mine.firstOrNull())?.digits
    }

    private fun instrument(limit: Boolean, balance: Boolean, status: Status, ending: Boolean): Instrument {
        val account = has(ACCOUNT)
        return when {
            status == CARD_BILL_DEBIT -> Instrument.ACCOUNT
            has(CREDIT_CARD) -> Instrument.CREDIT_CARD
            // A fee for a debit card is taken from the account.
            has(DEBIT_CARD) && !account -> Instrument.DEBIT_CARD
            has(WALLET) -> Instrument.WALLET
            has(CARD) && !account -> if (limit || status == Status.STATEMENT) Instrument.CREDIT_CARD else if (balance) Instrument.DEBIT_CARD else Instrument.CARD
            account || ending -> Instrument.ACCOUNT
            else -> Instrument.UNKNOWN
        }
    }

    private fun reference(): String? {
        val now = String(left)
        for (pattern in listOf(REFERENCE, RAIL_NUMBER, ORDER_NUMBER, BARE_REFERENCE)) for (m in pattern.findAll(now)) {
            val g = m.groups.drop(1).firstNotNullOf { it }
            val digits = g.value.count { it.isDigit() }
            // Too short to tell two payments apart, but no name either.
            if (digits > 0) blank(g.range.first, g.range.last + 1)
            if (digits >= 4) return g.value
        }
        return null
    }

    // Figures

    private fun figures(): List<Figure> {
        val now = String(left)
        val out = ArrayList<Figure>()
        for (m in NUMBER.findAll(now)) {
            val number = m.value.trimEnd('.', ',')
            val start = m.range.first
            val end = start + number.length
            val prefix = MARK_BEFORE.find(now.substring(maxOf(0, start - 10), start))
            val after = now.substring(end, minOf(now.length, end + 20))
            val scale = SCALE.find(after)
            // A mark with its own figure behind it belongs to that one: "*5120 Rs:1000".
            val rest = after.substring(scale?.range?.last?.plus(1) ?: 0)
            val suffix = if (prefix == null) MARK_AFTER.find(rest)?.takeIf { !OWN_FIGURE.containsMatchIn(rest.substring(it.range.last + 1)) } else null
            val mark = prefix?.groupValues?.get(1) ?: suffix?.value?.trim()
            val from = if (prefix != null) start - minOf(10, start) + prefix.range.first else start
            val to = end + (scale?.value?.length ?: 0) + (suffix?.value?.length ?: 0)
            val before = hits.lastOrNull { it.to <= from && near(it.from, from) && it.from >= (out.lastOrNull()?.to ?: 0) }
            if (mark == null) {
                val alone = (start == 0 || !now[start - 1].isLetterOrDigit() && now[start - 1] !in "/-:#") && (end >= now.length || !now[end].isLetterOrDigit() && now[end] !in "/-:%*")
                val cued = before != null && before.ideas.any { it in CUES } && BARE_LINK.matches(now.substring(before.to, start)) ||
                    hits.any { it.from == end + 1 && it.ideas.any { i -> i == OUT || i == IN || i == FAILED || i == SEND } }
                if (!alone || UNIT.containsMatchIn(after) || !(cued && number.length <= 9 || DECIMAL_AMOUNT.matches(number))) continue
            }
            val currency = mark?.let { code(it, input.country) }
            val amount = minor(number, currency, scale?.groupValues?.get(1)) ?: continue
            val role = role(from, to, out.lastOrNull()?.to ?: 0).let { if (amount == 0L && it == Role.AMOUNT) Role.NONE else it }
            out += Figure(amount, currency, role, from, to, now.getOrElse(from - 1) { ' ' })
        }
        return out
    }

    /** The label is the nearest one before the figure in its sentence, unless a verb came between; else one right behind it. */
    private fun role(from: Int, to: Int, last: Int): Role {
        fun label(h: Facts.Hit) = LABELS.firstOrNull { it.first in h.ideas }?.second
        val before = hits.lastOrNull { h -> h.from >= last && h.to <= from && near(h.from, from) && (label(h) != null || h.ideas.any { it == OUT || it == IN || it == SEND || it == MOVE } && !text.startsWith("after ", h.from - 6, true)) }
        before?.let(::label)?.let { return it }
        val behind = hits.firstOrNull { it.from >= to }
        if (before == null || behind != null && behind.from - to <= 1) behind?.let(::label)?.let { role ->
            if (BEHIND.matches(text.substring(to, behind.from)) && !FIGURE_NEXT.containsMatchIn(String(left, behind.to, minOf(14, left.size - behind.to)))) return role
        }
        return Role.AMOUNT
    }

    // The other party: what stands in the place a name stands

    private fun merchant(way: Direction?, status: Status): String? {
        val now = String(left)
        fun after(pattern: Regex) = pattern.findAll(now).firstNotNullOfOrNull { forward(it.range.last + 1) }
        val slots = if (way == Direction.IN) IN_SLOTS else OUT_SLOTS
        if (status == BILL_DUE || status == RECEIPT) return biller(now) ?: before(HAS) ?: before(WHOSE) ?: before(ORDER_WORD) ?: before(IN_AFTER) ?: after(BRACKETS)
        path()?.let { return it }
        after(LABEL)?.let { return it }
        if (way != Direction.IN) before(CREDITED)?.let { return it }
        if (way == Direction.IN) before(HAS)?.let { return it }
        for (slot in slots) after(slot)?.let { return it }
        before(if (way == Direction.IN) IN_AFTER else OUT_AFTER)?.let { return it }
        before(WHOSE)?.let { return it }
        UPI_ID.find(now)?.let { m -> name(listOf(m.groupValues[1])) }?.let { return it }
        for (m in BRACKETS.findAll(now)) forward(m.range.last + 1)?.let { return it }
        before(ORDER_WORD)?.let { return it }
        if (status == Status.REFUND) biller(now)?.let { return it }
        if (status == UPCOMING || status == NOTICE || status == Status.FAILED) (before(WILL_TAKE) ?: after(FROM_SLOT) ?: biller(now) ?: after(COLON))?.takeIf { !isBank(it) }?.let { return it }
        val money = figures.firstOrNull { it.role == Role.AMOUNT } ?: return null
        val stop = figures.firstOrNull { it.role == Role.BALANCE && it.from > money.to }?.from ?: now.length
        return CAPITALS.findAll(now.substring(0, stop), money.to).firstNotNullOfOrNull { m ->
            forward(m.range.first)?.takeIf { it.length >= 4 && !isBank(it) }
        }
    }

    /** Who sent it, where that is not a bank: "- Meesho" at the end or "Tata Power:" at the start. */
    private fun biller(now: String) =
        (HEADED.find(now) ?: SIGNED.find(now))?.let { m -> name(m.groupValues[1].split(' ')) }?.takeIf { !isBank(it) }

    /** "HDFC" and "Axis Bank Card" are banks; "SBI Mutual Fund" and "HDFC Life" are somebody to pay. */
    private fun isBank(name: String) = name == bank || A_BANK.containsMatchIn(name) || BANKISH.replace(name, "").let { rest -> rest.length < name.length && rest.split(' ').all { it.isEmpty() || it.lowercase() in BANK_WORDS } }

    /** "UPI/P2M/123/NAME", "Info: ACH D- NAME", "NEFT Cr-NAME-SALARY": the first part that is a name. */
    private fun path(): String? {
        val now = String(left)
        for (m in RAIL.findAll(now)) {
            var at = m.range.last + 1
            val end = minOf(now.length, at + 80)
            while (at < end) {
                forward(at)?.takeIf { !isBank(it) }?.let { return it }
                val next = now.indexOfAny(charArrayOf('/', '-', ':', '*'), at)
                if (next < 0 || next >= end || now.substring(at, next).contains(". ")) break
                at = next + 1
            }
        }
        return null
    }

    private fun before(pattern: Regex) = pattern.findAll(String(left)).firstNotNullOfOrNull { backward(it.range.first) }

    private fun forward(start: Int): String? {
        val parts = ArrayList<String>()
        var i = start
        while (i < left.size && parts.size < 6) {
            while (i < left.size && left[i] == ' ') i++
            var j = i
            while (j < left.size && left[j] != ' ') j++
            if (i == j) break
            val token = String(left, i, j - i)
            val core = token.takeWhile { it.isLetterOrDigit() || Character.getType(it) in MARKS || it in "&'’.@_-" }
            val low = core.trimEnd('.').lowercase()
            if (core != "&" && core.none { it.isLetterOrDigit() } || low in STOP) break
            if (low in PREFIX && parts.isEmpty() && core.length == token.length) { i = j; continue }
            val hit = hits.firstOrNull { it.to > i && it.from < i + core.length }
            // "Home Credit", "Dr Rao": here the word is part of a name.
            if (hit != null && !(core[0].isUpperCase() && if (parts.isEmpty()) core == token && low == "dr" && left.getOrElse(j + 1) { BLANK }.isLetter() else low == "credit" && parts.last()[0].isUpperCase())) {
                if (hit.from > i) parts += core.substring(0, hit.from - i)
                if (parts.isNotEmpty() && (ACCOUNT in hit.ideas || CARD in hit.ideas || WALLET in hit.ideas) && isBank(parts.joinToString(" "))) return null
                break
            }
            if ('@' in core) { parts += core.substringBefore('@'); break }
            parts += core
            // A full stop ends a name, unless it follows an initial or "St" at its start.
            if (core.length < token.length || core.endsWith('-') || core.endsWith('.') && (core.length > 3 || parts.size > 1)) break
            i = j
        }
        return name(parts)
    }

    private fun backward(end: Int): String? {
        val parts = ArrayList<String>()
        var j = end
        while (j > 0 && parts.size < 4) {
            while (j > 0 && left[j - 1] == ' ') j--
            var i = j
            while (i > 0 && left[i - 1] != ' ') i--
            if (i == j) break
            val token = String(left, i, j - i)
            if (token.any { it == BLANK } || token.last() in ".,;:!?)|" || token.lowercase() in STOP || token.lowercase() in MINE || token.none { it.isLetterOrDigit() } || hits.any { it.from < j && it.to > i }) break
            parts.add(0, token.trimStart('('))
            j = i
        }
        return name(parts)
    }

    private fun name(parts: List<String>): String? {
        // "SALARY-NIMBUS", "SIP-88120": a dash also joins what the entry is to whose it is.
        val words = parts.map { part ->
            if ('-' !in part) part.trim('.', '_', '\'', '"') else part.split('-').dropWhile { it.lowercase() in GENERIC || it.lowercase() in PREFIX }.dropLastWhile { it.lowercase() in GENERIC || it.count(Char::isDigit) > 3 }
                .joinToString("-").trim('.', '-', '_', '\'', '"')
        }.filter { it.isNotEmpty() }.toMutableList()
        while (words.isNotEmpty() && words[0].lowercase() in PREFIX) words.removeAt(0)
        while (words.isNotEmpty() && words.last().lowercase() in GENERIC) words.removeAt(words.size - 1)
        if (words.all { it.lowercase() in PLACES }) return null
        val s = words.joinToString(" ")
        val first = words.firstOrNull() ?: return null
        return s.takeIf { it.length in 2..40 && !PLATE.matches(it) && first.any(Char::isLetter) && first !in NOT_FIRST && first.lowercase() !in MINE }
    }

    private companion object {
        val SENTENCE_END = words("(?<!\\b(?:rs|no|a/c|ac|acct|avl|bal|ref|dr|cr|mr|mrs|ms|st|dt|amt|min|int|txn|trxn))\\.(?= |$)|(?<=[\\d)])\\.(?=\\p{L})|[!?](?= |$)|[।|;]")
        val MARKS = setOf(Character.NON_SPACING_MARK.toInt(), Character.COMBINING_SPACING_MARK.toInt())

        const val MARK = "rs\\.?|inr|rupees?|aed|dhs?\\.?|sgd|usd|gbp|eur|aud|sar|qar|kwd|omr|bhd|chf|cad|hkd|nzd|myr|rm|cny|rmb|jpy|s\\$|a\\$|[₹£€$¥]|रु\\.?|रू\\.?"
        val NUMBER = Regex("(?<!\\d)(?<!\\d[.,])\\d[\\d.,]{0,16}")
        val MARK_BEFORE = words("(?<![a-z])($MARK) ?[:.]? ?-? ?$")
        val MARK_AFTER = words("^ ?(?:(euros?|eur|aed|sgd|usd|gbp|rs|inr|rupees?|rupaye?|rupay|rupaiye|dirhams?|dollars?|pounds?|ringgit|درهم|ريال|دينار|रुपये|रुपए|रुपया|रु)(?![a-z])|(/-)|([€£₹元]))")
        val SCALE = words("^ ?(lakhs?|lacs?|crores?|k|लाख|करोड़)(?![\\p{L}\\p{M}])")
        val OWN_FIGURE = Regex("^[.: ]{0,3}\\d")
        val DECIMAL_AMOUNT = Regex("\\d{1,3}(?:,\\d{2,3}){1,4}\\.\\d{2}|\\d{1,7}\\.\\d{2}")
        val UNIT = words("^ ?(?:%|st\\b|nd\\b|rd\\b|th\\b|days?\\b|din\\b|hours?\\b|hrs\\b|baje\\b|months?\\b|am\\b|pm\\b|times\\b|x\\b)")
        val BARE_LINK = words("[ :.=-]{0,3}(?:(?:by|for|with|of|is|se) )?")
        val CUES = setOf(PRICE, OUT, IN, SEND, BALANCE, LIMIT, MINIMUM, TOTAL, DUE)
        val LABELS = listOf(MINIMUM to Role.MINIMUM, LIMIT to Role.LIMIT, TOTAL to Role.TOTAL, EDGE to Role.NONE, BALANCE to Role.BALANCE, CHARGE to Role.CHARGE)
        val BEHIND = words("[ .:-]{0,3}(?:(?:is|now|has|ab) )?(?:your )?")
        val FIGURE_NEXT = words("^[ .:-]{0,3}(?:is |now |ab )?(?:$MARK)? ?[:.]? ?\\d")

        val LABELLED_ENDING = words("(?:endziffern? ?|(?<![a-z])(?:sb|ca|cc|od) ?(?:no\\.? ?)?|(?<![a-z])(?:a/c|acct?|account|card)\\b[^\\d¦.;]{0,20}(?:ending|no\\.?|number)[^\\d¦.;]{0,12}|(?<![a-z\\d])(?:a/c |acct? |enq |bal )?\\d{3,4}/)\\d{3,6}(?![\\d/-])")
        val NOT_ACTED = words("(?:loan|payee|beneficiary|deposit)\\b.{0,12}$")
        val TOWARDS = words("(?<![a-z])(?:to|towards|for)(?= )")
        val FROM_WORD = words("(?<![a-z])from(?= )")
        /** "debited to your account": the older banks' "to" is the account itself. */
        val NEAR_SIDE = words("^ (?:your|ur|my) (?!own)")
        val YOURS = words("\\b(?:your|ur) (?:\\S{1,12} ){0,4}\\S{0,8}$")
        val TO_MINE = words("(?<!debited )(?<!debit )(?<!charged )\\bto (?:your|my) (?!.{0,20}(?:loan|card|wallet))(?:[a-z&]{1,15} ){0,3}(?:a/?c|acct?|account)\\b")
        val FROM_MINE = words("\\bfrom (?:your|my) (?:[a-z&]{1,15} ){0,3}(?:a/?c|acct?|account)\\b")
        val FROM_BANK = words("\\bfrom .{0,30}(?:bank|a/c|account|card)\\b|(?:bank|a/c|account|card) se\\b")
        val OUT_OF_DEPOSIT = words("\\bfrom (?:your |my )?(?:(?:term|fixed|recurring) deposit|fd|rd)\\b")
        val FROM_ME = words("\\b(?:from|using) (?:your|ur|my)\\b|\\b(?:from|out of|using|with) (?:(?!(?:to|in|into|for|has|is)\\b)\\S{1,15} ){0,3}?(?:a/c|ac\\b|acct?|account|wallet|card)|(?:khat[ae]|account|a/c|wallet|card)\\b.{0,20}? se\\b|(?:खात[ेा]|कार्ड|वॉलेट) .{0,20}से")
        val TO_ME = words("\\b(?:sent|paid|transferred|bheje?) (?:to )?you\\b|\\byou(?: ha|.)ve been (?:paid|sent)|\\byou (?:were|got) (?:paid|sent)|\\bsent by\\b|\\breached (?:your|ur)\\b|\\baapko\\b|आपको|\\b(?:in|into|to) (?:your|ur)\\b|(?:account|a/c|wallet)\\b.{0,20}? (?:me|mein)\\b")
        val INTO_MINE = words("\\b(?:in|into|to (?:your|ur)) (?:(?!(?:from|for|with|by|at)\\b)\\S{1,12} ){0,4}?(?:a/c|acct?\\b|account|wallet)|(?:account|a/c|wallet)\\b.{0,20}? (?:me|mein)\\b|खात[ेा] .{0,20}में")
        val PLATE = Regex("[A-Z]{2}\\d{1,2}[A-Z]{1,3}\\d{4}")
        val AT = words("\\bat\\b")
        val UPI = words("\\bupi\\b")
        val CARD_BILL = words("(?:payment|bill|dues|बिल)")

        val DUE_CUE = words("(?:\\bdue\\b|\\bby\\b|\\bbefore\\b|\\btill\\b|\\buntil\\b|last date|\\bpay\\b|payable|\\bwill\\b|goes out|auto-?pay|देय|अंतिम|नियत|scheduled)[^;]{0,30}$")
        val DUE_AFTER = words("^ (?:tak|se pehle|ko|तक|से पहले|को)(?![\\p{L}\\p{M}])")

        const val NO = "(?:\\.? ?(?:no|number|num|id|नंबर|संख्या|सं)(?![a-z]))?[ .:#/-]{0,3}(?:is )?"
        const val CODE = "([a-z0-9]{6,30}(?:-\\d[a-z0-9]{1,12}){0,3})(?![a-z0-9])"
        val REFERENCE = words("(?<![\\p{L}\\d])(?:(?:upi|imps|neft|rtgs|txn|bank) ?ref|ref(?:erence|no)?|utr|rrn|txn|trxn|transaction|cheque|chq|check|upi txn|si hub|रेफ|संदर्भ|यूटीआर)$NO${CODE.replace("{6,30}", "{4,30}")}")
        val RAIL_NUMBER = words("(?<![\\p{L}\\d])(?:upi|imps|neft|rtgs|atm|umn)(?:/[a-z0-9]{1,5}){0,2}[ .:#/-]{1,3}$CODE")
        val ORDER_NUMBER = words("(?<![\\p{L}\\d])(?:order|pnr|return|invoice|booking|receipt|mandate|bill|bp|rr|policy|consumer|loan|folio)$NO([a-z0-9-]{6,30})(?![a-z0-9])")
        val BARE_REFERENCE = Regex("(?<![\\w+@.-])(\\d{12})(?![\\w@])|(?<![A-Za-z0-9])([A-Z]{2,5}\\d{5,20})(?![A-Za-z0-9])")

        val RAIL = words("(?<![\\p{L}])(?:upi|imps|neft|rtgs|ach|nach|ecs|bbps|pos|info)(?: (?:cr|dr|d|c))? ?(?=[-/:*])|\\b(?:info|ecs|pos|p2[am]) ")
        fun slot(word: String) = words("(?<![\\p{L}\\p{M}])(?:$word) ")
        val OUT_SLOTS = listOf("payee|beneficiary", "at|bei|لدى", "$BLANK in", "to", "towards", "for", "->|→", "with|merchant", "on|of", "by").map(::slot)
        val IN_SLOTS = listOf("from|von", "by", "merchant", "at", "towards", "for").map(::slot)
        val OUT_AFTER = words("(?<= )(?:ko|pe|par|ke liye|mein|me|को|पर|में|के लिए|हेतु)(?![\\p{L}\\p{M}])")
        val IN_AFTER = words("(?<= )(?:ne|ki taraf se|ki or se|se|ने|की ओर से|से|has refunded)(?![\\p{L}\\p{M}])")
        val CREDITED = words("(?<=\\p{L}) credited")
        val ORDER_WORD = words("(?<= )(?:order|return|purchase|bill|invoice|premium|(?:\\w+ )?tax|fees?|auto-?pay|mandate|subscription|membership|recharge|renewal|refund)\\b")
        val UPI_ID = Regex("(?<![\\w.-])([\\w.-]{2,30})@[a-z]{2,15}(?!\\w|\\.\\w)")
        /** "MakeMyTrip has refunded": who acts, where it is not the reader's money that "has been" something. */
        val HAS = words("(?<=\\p{L}) (?:ha(?:s|ve) (?!been|you)|refunded)")
        val WILL_TAKE = words("(?<=\\p{L}) (?:renews|(?:will|may|can) (?!be)[a-z]+)\\b")
        val FROM_SLOT = slot("from")
        val GIVER = words("(?<= )(?:ne|ने)(?![\\p{L}\\p{M}])")
        /** "MGNREGA ke Rs 1,764": whose money it is. */
        val WHOSE = words("(?<= )(?:ke|ka|ki|के|का|की) ?(?=$BLANK)")
        val AUTO = words("\\bauto|\\bdirect debit")
        val PAID_BY = words("(?<!\\bbe )\\bpaid (?:by|via|using|through)\\b")
        val GOT_PAYMENT = words("\\bpayment\\b.{0,40}?\\breceived\\b|\\breceived (?:your |the |a )?payment\\b")
        val BILLER_NUMBER = words("\\b(?:receipt|consumer|account id|customer id|policy)\\b")
        private const val KIND = "(?:checking|savings|current|salary)\\b"
        val BETWEEN_OWN = words("\\bfrom (?:your |my )?$KIND.{0,30}?\\bto (?:your |my )?$KIND")
        val INTO_DEPOSIT = words("\\b(?:fd|rd|(?:fixed|recurring) deposit)\\b.{0,60}?\\b(?:created|opened|booked)\\b")
        val PASSIVE = words("\\b(?:was|were|is|are|been|got) (?:now |just |also )?([a-z]{2,12}(?:ed|en|wn|nt|ne|ld)|put|set|cut|kept)\\b")
        val PARTICIPLE = words("(?:ed|en|wn|nt|id|dr|cr)$")
        val LABEL = words("(?<![\\p{L}])(?:payee|merchant|beneficiary|biller|store|payer|sender|remitter|paid to|sent to|received from|to|from|at|by|name) ?[:=] ?(?=\\p{L})")
        val COLON = words("(?<=\\p{L}): ")
        val BRACKETS = words("\\((?:upi[ :-]{1,3})?")
        val SIGNED = Regex("[-–] ?([A-Z][\\w&]{1,14}(?: (?:of )?[A-Z][\\w&]{1,14}){0,2})\\.?$")
        val HEADED = Regex("^([\\p{Lu}\\p{Lo}][\\p{L}\\p{M}\\d&.'-]{1,14}(?: [\\p{Lu}\\p{Lo}][\\p{L}\\p{M}\\d&.'-]{1,14}){0,2}) ?(?::(?!\\d)|$BLANK)")
        val CAPITALS = Regex("(?<![\\p{L}\\d-])[A-Z][A-Z&'.]{1,20}(?![a-z])")
        val BANKISH = Regex("(?<!\\w)(?:HDFC|ICICI|SBI|Axis|AXIS|Kotak|KOTAK|PNB|Canara|IDFC|IndusInd|RBL|HSBC)(?!\\w)")
        val A_BANK = words("\\b(?:bank|bk|sfb)\\b")
        val BANK_HINT = Regex("(?<!\\w)(?:HDFC|ICICI|SBI|Axis|Kotak|PNB|Canara|IDFC|IndusInd|RBL|HSBC|[A-Z][a-z]{2,15} Bank)(?!\\w)")

        private fun set(words: String) = words.split(' ').toSet()
        val STOP = set("keep thanks successfully on ref refno upi imps neft rtgs via from with has have is was using by successful gets not ka ko ki ke se ne pe par me mein thru through of for will do or goes to in at into as against dated over did does ho hua hue hai hain gaya gaye wala be are been and because due utr rrn txn id को के का की में से पर ने है हैं हुआ हुए गया गए द्वारा mit am van op")
        val PREFIX = set("vpa beneficiary payee mr mrs ms m/s shri smt merchant p2a p2m upi imps neft rtgs ach nach ecs bbps pos info")
        val GENERIC = set("salary sal sip emi emis loan bill bills payment instalment installment order orders subscription mandate autopay auto recharge rent dividend interest charges fees fee sms services service number no amount amt usage monthly annual cash withdrawal redemption purchase payee beneficiary customer reminder alert update dear reason next previous cheque postpaid piped credit mode loc user more details security safety any all date time order. qtr ist hrs dec december jan january feb february mar march apr april may jun june jul july aug august sep september oct october nov november branch clg txn ref inr rs a/c")
        val BANK_WORDS = set("bank bk sfb card cards credit debit ltd a/c ac net banking upi alert alerts india")
        val PLACES = set("atm bank cash water gas electricity broadband internet")
        /** Said of a payment that went through. */
        val SETTLED = set("completed processed approved authorised authorized confirmed done settled accepted given initiated linked required needed updated reflected attached")
        val MINE = set("we your you ur my our this aapke aapka aapki aapko aapne apke self own linked it")
        val NOT_FIRST = set("the a an")
    }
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

/** "1,38,001.00", "2.480,00", "54,95": the last separator is the decimal point if one or two digits follow it. */
private fun minor(number: String, currency: String?, scale: String?): Long? {
    val places = MoneyReader.decimals(currency)
    val at = number.indexOfLast { it == '.' || it == ',' }
    val after = if (at < 0) 0 else number.length - at - 1
    val point = at >= 0 && (after in 1..2 || (places == 3 && after == 3 && number[at] == '.'))
    val whole = (if (point) number.substring(0, at) else number).filter { it.isDigit() }
    if (whole.length > 12) return null
    val value = BigDecimal(if (point) "$whole.${number.substring(at + 1)}" else whole)
    val more = when (scale?.lowercase()?.first()) { null -> 0; 'k' -> 3; 'l', 'ल' -> 5; else -> 7 }
    return value.movePointRight(places + more).toLong()
}
