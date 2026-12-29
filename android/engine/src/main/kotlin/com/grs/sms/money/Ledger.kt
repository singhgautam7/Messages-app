package com.grs.sms.money

import java.time.LocalDate
import kotlin.math.abs

/**
 * Pairing, totals, accounts, balances and Upcoming over stored transactions (05 sections 5 and 6, 06).
 * Pure, and sorted first, so the order the messages arrived in changes nothing.
 * ponytail: pairing compares each row with those of the same amount; fine for some tens of thousands of rows.
 */
object Ledger {
    private const val MINUTE = 60_000L
    private const val DAY = 24 * 60 * MINUTE

    private class Work(val t: StoredTxn, val bank: String, val ending: String?, var currency: String?) {
        val f = t.facts
        val e = t.edit
        val amount = e.amount ?: f.amount
        var direction = e.direction ?: f.direction
        val merchant = e.merchant ?: f.merchant
        val status = e.status ?: f.status
        val day = e.day ?: f.day
        var reason = reasonOf(status)
        var balance = f.balance
        var limit = f.limit
        var reference = f.reference
        var lentMerchant = merchant
        val links = ArrayList<Link>()
        var possible = false
        val moved get() = status == Status.POSTED || status == Status.REVERSED || status == Status.REFUND
        fun linked(kind: LinkKind) = links.any { it.kind == kind }
    }

    /** Every transaction with edits and pairing applied, oldest first. */
    fun rows(txns: List<StoredTxn>, settings: AccountSettings = AccountSettings()): List<Row> {
        val all = txns.sortedWith(compareBy({ it.timeMs }, { it.senderKey }, { it.facts.print }, { it.id })).map { t ->
            val bank = settings.bankOfHeader[t.header] ?: t.facts.bank ?: t.header
            val key = AccountKey(bank, t.edit.ending ?: t.facts.ending).let { settings.merged[it] ?: it }
            Work(t, key.bank, key.ending, t.edit.currency ?: t.facts.currency)
        }
        // A message without a currency takes the one its account states elsewhere.
        val stated = all.filter { it.currency != null }.groupBy { it.t.senderKey to it.ending }
        all.filter { it.currency == null }.forEach { w ->
            w.currency = stated[w.t.senderKey to w.ending]?.map { it.currency }?.distinct()?.singleOrNull()
        }
        val byAmount = all.filter { it.amount != null }.groupBy { it.amount }
        duplicates(byAmount)
        transfers(byAmount)
        cardBills(byAmount)
        reversals(all, byAmount)
        refunds(all)
        return all.map { w ->
            val account = AccountKey(w.bank, w.ending)
            val reason = when {
                w.e.notTransaction -> Reason.NOT_TRANSACTION
                w.e.excluded -> Reason.EXCLUDED
                account in settings.hidden -> Reason.HIDDEN
                w.reason == Reason.COUNTED && (w.amount == null || w.direction == null) -> Reason.NOT_UNDERSTOOD
                w.reason == Reason.COUNTED && w.currency == null -> Reason.UNKNOWN_CURRENCY
                else -> w.reason
            }
            Row(
                w.t.id, w.t.senderKey, w.t.timeMs, account, settings.instruments[account] ?: w.f.instrument, w.amount, w.currency,
                w.direction, w.lentMerchant, w.day, w.status, reason, w.balance, w.limit, w.links, w.possible,
                w.e.run { amount != null || currency != null || direction != null || merchant != null || ending != null || day != null || status != null }, w.f,
            )
        }
    }

    private fun endingsFit(a: String?, b: String?) = a == null || b == null || a.endsWith(b) || b.endsWith(a)
    private fun sameAccount(a: Work, b: Work) = a.bank == b.bank && endingsFit(a.ending, b.ending) && a.currency == b.currency
    private fun free(a: Work, b: Work) = a !== b && b.t.id !in a.e.unlinked && a.t.id !in b.e.unlinked
    private fun sameName(a: String?, b: String?) = a != null && a.equals(b, ignoreCase = true)

    private fun link(a: Work, b: Work, kind: LinkKind) {
        a.links += Link(b.t.id, kind)
        b.links += Link(a.t.id, kind)
    }

    private fun duplicates(groups: Map<Long?, List<Work>>) = groups.values.forEach { group ->
        group.forEachIndexed { i, b ->
            for (j in i - 1 downTo 0) {
                val a = group[j]
                val apart = b.t.timeMs - a.t.timeMs
                if (apart > DAY) break
                if (a.reason == Reason.SECOND_ALERT || !free(a, b) || !sameAccount(a, b) || a.direction != b.direction || a.status != b.status) continue
                val both = a.reference != null && b.reference != null
                if (both && a.reference != b.reference) continue
                val close = apart <= 2 * MINUTE
                val identical = a.f.print == b.f.print && a.t.senderKey == b.t.senderKey
                val second = when {
                    identical -> close && (b.reference != null || b.balance != null)
                    both -> true
                    else -> close && a.f.shape != b.f.shape && (a.merchant == null || b.merchant == null || sameName(a.merchant, b.merchant))
                }
                if (!second) {
                    if (identical && close) b.possible = true
                    continue
                }
                b.reason = Reason.SECOND_ALERT
                a.balance = a.balance ?: b.balance
                a.limit = a.limit ?: b.limit
                a.lentMerchant = a.lentMerchant ?: b.merchant
                a.reference = a.reference ?: b.reference
                link(a, b, LinkKind.SECOND_ALERT)
                break
            }
        }
    }

    private fun transfers(groups: Map<Long?, List<Work>>) = groups.values.forEach { group ->
        // Said in words first, then a shared reference between two accounts.
        for (explicit in listOf(true, false)) group.forEach { a ->
            if (a.linked(LinkKind.TRANSFER) || a.reason != if (explicit) Reason.OWN_TRANSFER else Reason.COUNTED) return@forEach
            val other = group.filter { b ->
                free(a, b) && !b.linked(LinkKind.TRANSFER) && b.reason != Reason.SECOND_ALERT && b.currency == a.currency &&
                    a.direction != null && b.direction != null && a.direction != b.direction &&
                    (a.bank != b.bank || !endingsFit(a.ending, b.ending)) &&
                    abs(a.t.timeMs - b.t.timeMs) <= if (explicit) 10 * MINUTE else DAY
            }.filter { b ->
                val shared = a.reference != null && a.reference == b.reference
                shared || (explicit && a.ending != null && b.f.mentions.any { endingsFit(it, a.ending) })
            }.minByOrNull { abs(a.t.timeMs - it.t.timeMs) } ?: return@forEach
            a.reason = Reason.OWN_TRANSFER
            other.reason = Reason.OWN_TRANSFER
            link(a, other, LinkKind.TRANSFER)
        }
    }

    private fun cardBills(groups: Map<Long?, List<Work>>) = groups.values.forEach { group ->
        group.filter { it.status == Status.CARD_BILL_RECEIVED }.forEach { received ->
            fun near(b: Work) = free(received, b) && !b.linked(LinkKind.CARD_BILL) && b.currency == received.currency &&
                abs(b.t.timeMs - received.t.timeMs) <= 3 * DAY
            // Card wording first; else a plain account debit, as paid through a bill payment app.
            val debit = group.filter { near(it) && it.status == Status.CARD_BILL_DEBIT && it.reason != Reason.SECOND_ALERT }
                .ifEmpty { group.filter { near(it) && it.reason == Reason.COUNTED && it.direction == Direction.OUT && it.f.instrument == Instrument.ACCOUNT } }
                .minByOrNull { abs(it.t.timeMs - received.t.timeMs) } ?: return@forEach
            debit.reason = Reason.CARD_BILL
            link(debit, received, LinkKind.CARD_BILL)
        }
    }

    private fun reversals(all: List<Work>, groups: Map<Long?, List<Work>>) = all.forEach { r ->
        if (r.status != Status.REVERSED || r.reason != Reason.COUNTED) return@forEach
        val before = groups[r.amount].orEmpty().filter { b ->
            free(r, b) && !b.linked(LinkKind.REVERSAL) && b.reason != Reason.SECOND_ALERT && b.status != Status.REVERSED &&
                b.currency == r.currency && r.t.timeMs - b.t.timeMs in -2 * MINUTE..30 * DAY
        }
        fun byReference(b: Work) = r.reference != null && r.reference == b.reference
        fun alike(b: Work) = r.t.timeMs - b.t.timeMs <= 7 * DAY && sameAccount(r, b) && (r.merchant == null || sameName(r.merchant, b.merchant))
        val debits = before.filter { it.status == Status.POSTED && it.direction == Direction.OUT }
        val debit = debits.lastOrNull(::byReference) ?: debits.lastOrNull(::alike)
        val failed = before.filter { it.status == Status.FAILED }.let { f ->
            f.lastOrNull(::byReference) ?: f.lastOrNull { r.f.saysFailed && sameAccount(r, it) }
        }
        if (failed != null && (debit == null || byReference(failed) && !byReference(debit))) {
            r.reason = Reason.FAILED_REVERSAL
            link(r, failed, LinkKind.REVERSAL)
        } else if (debit != null) link(r, debit, LinkKind.REVERSAL)
    }

    private fun refunds(all: List<Work>) = all.forEach { r ->
        if (r.status != Status.REFUND || r.reason != Reason.COUNTED || r.merchant == null) return@forEach
        val bought = all.lastOrNull { b ->
            free(r, b) && b.status == Status.POSTED && b.direction == Direction.OUT && b.reason == Reason.COUNTED &&
                b.currency == r.currency && r.t.timeMs - b.t.timeMs in 0..45 * DAY && sameName(r.merchant, b.merchant)
        } ?: return@forEach
        link(r, bought, LinkKind.REFUND)
    }

    /** yyyymm of an epoch day. */
    fun month(day: Long): Int = LocalDate.ofEpochDay(day).let { it.year * 100 + it.monthValue }

    /** "From bank SMS": per currency, never mixed, the busiest first. [month] is yyyymm, null for all rows. */
    fun totals(rows: List<Row>, month: Int? = null): List<Totals> =
        rows.filter { it.counted && (month == null || month(it.day) == month) }.groupBy { it.currency!! }.map { (currency, of) ->
            val (out, inn) = of.partition { it.direction == Direction.OUT }
            Totals(currency, out.sumOf { it.amount!! }, inn.sumOf { it.amount!! }, of.size)
        }.sortedWith(compareByDescending<Totals> { it.count }.thenBy { it.currency })

    /** Banks, their accounts and rows (06 sections 2 to 4), newest first. Hidden accounts are left out. */
    fun banks(rows: List<Row>, today: Long, month: Int? = null, settings: AccountSettings = AccountSettings()): List<BankGroup> {
        val shown = rows.filter {
            it.reason !in setOf(Reason.HIDDEN, Reason.NOT_TRANSACTION, Reason.NOT_UNDERSTOOD, Reason.SECOND_ALERT, Reason.NOTICE)
        }
        return shown.groupBy { it.account.bank }.map { (bank, of) ->
            val accounts = of.groupBy { it.account }.map { (key, list) ->
                val kind = settings.instruments[key] ?: list.map { it.instrument }.let { seen -> STRONGEST.firstOrNull { it in seen } ?: Instrument.UNKNOWN }
                val listed = list.filter { it.status != Status.UPCOMING && it.status != Status.STATEMENT && it.status != Status.BILL_DUE && it.status != Status.BALANCE }
                Account(key, kind, totals(list, month), balance(list, today, kind), limit(list), listed.asReversed())
            }.sortedByDescending { a -> a.rows.firstOrNull()?.timeMs ?: 0 }
            val group = when {
                of.all { it.instrument == Instrument.WALLET } -> GroupKind.WALLET
                of.any { it.facts.bank == bank } || settings.bankOfHeader.containsValue(bank) -> GroupKind.BANK
                else -> GroupKind.UNKNOWN
            }
            BankGroup(bank, group, totals(of, month), accounts, of.maxOf { it.timeMs })
        }.filterNot { g ->
            // A company that only sent a bill is not a bank. Its due is under Upcoming.
            g.kind == GroupKind.UNKNOWN && g.accounts.all { it.rows.isEmpty() && it.balance == null && it.limit == null }
        }.sortedWith(compareByDescending<BankGroup> { it.latestMs }.thenBy { it.name })
    }

    private val STRONGEST = listOf(Instrument.CREDIT_CARD, Instrument.DEBIT_CARD, Instrument.WALLET, Instrument.ACCOUNT, Instrument.CARD)

    /** The newest balance a message of one account states, if it is at most 30 days old. A card with a limit has none. */
    fun balance(rows: List<Row>, today: Long, instrument: Instrument): Stated? =
        if (instrument == Instrument.CREDIT_CARD) null
        else rows.filter { it.balance != null }.maxByOrNull { it.timeMs }?.takeIf { today - it.day <= 30 }?.let { Stated(it.balance!!, it.currency, it.day) }

    private fun limit(rows: List<Row>) = rows.filter { it.limit != null }.maxByOrNull { it.timeMs }?.let { Stated(it.limit!!, it.currency, it.day) }

    /** Balance gaps of at least one unit between two consecutive stated balances of an account (kickoff section 6). */
    fun gaps(rows: List<Row>): List<Gap> {
        val ordered = rows.sortedWith(compareBy({ it.timeMs }, { it.facts.print }, { it.id }))
        return ordered.filter { it.account.ending != null }.groupBy { it.account }.flatMap { (key, of) ->
            val unread = ordered.filter { it.reason == Reason.NOT_UNDERSTOOD && it.account.bank == key.bank && (it.account.ending == null || it.account.ending == key.ending) }
            val stating = of.indices.filter { of[it].balance != null && of[it].instrument != Instrument.CREDIT_CARD && of[it].reason != Reason.SECOND_ALERT }
            stating.zipWithNext().mapNotNull { (i, j) ->
                val a = of[i]
                val b = of[j]
                if (a.currency != b.currency || unread.any { it.timeMs in a.timeMs..b.timeMs }) return@mapNotNull null
                val moved = of.subList(i + 1, j + 1).filter { it.counted || it.reason == Reason.OWN_TRANSFER || it.reason == Reason.CARD_BILL }
                    .sumOf { r -> r.amount?.let { if (r.direction == Direction.IN) it else -it } ?: 0 }
                val gap = a.balance!! + moved - b.balance!!
                val unit = Math.pow(10.0, MoneyReader.decimals(a.currency).toDouble()).toLong()
                if (abs(gap) >= unit) Gap(key, a.id, b.id, gap, a.currency) else null
            }
        }
    }

    /**
     * Upcoming debits, statements and bills, soonest first (05 section 5.5). [marked] is the user's "paid" or "dismissed";
     * [fixed] are the dues whose amount and day the user typed, which nothing later revises.
     */
    fun upcoming(rows: List<Row>, today: Long, marked: Map<Long, DueState> = emptyMap(), fixed: Set<Long> = emptySet()): List<Due> {
        val used = HashSet<Long>()
        return rows.filter {
            (it.status == Status.UPCOMING || it.status == Status.STATEMENT || it.status == Status.BILL_DUE) &&
                it.facts.dueDay != null && it.amount != null && it.reason != Reason.NOT_TRANSACTION && it.reason != Reason.HIDDEN
        }.distinctBy { Triple(it.senderKey, it.amount, it.facts.dueDay) }.sortedBy { it.facts.dueDay }.map { item ->
            val due = item.facts.dueDay!!
            fun fits(r: Row) = r.id !in used && r.currency == item.currency && endingsFit(r.account.ending, item.account.ending)
            var paid = 0L
            var amount = item.amount!!
            var minDue = item.facts.minDue
            val by = if (item.status == Status.STATEMENT) {
                val payments = rows.filter {
                    it.status == Status.CARD_BILL_RECEIVED && it.reason != Reason.SECOND_ALERT && fits(it) && it.account.bank == item.account.bank &&
                        it.day in item.day..due + 5
                }
                // A later payment, spend or refund that states a lower total revises the statement; what was paid by then is in it.
                // A higher one has new spending in it, which is for the next statement.
                val revised = if (item.id in fixed || item.account.ending == null) null else rows.lastOrNull {
                    it.facts.totalDue.let { total -> total != null && total <= item.amount } && it.moved() && it.timeMs > item.timeMs && it.day in item.day..due + 5 &&
                        it.reason != Reason.NOT_TRANSACTION && it.currency == item.currency && it.account.bank == item.account.bank &&
                        it.account.ending != null && endingsFit(it.account.ending, item.account.ending)
                }
                if (revised != null) {
                    amount = revised.facts.totalDue!!
                    minDue = revised.facts.minDue
                }
                val after = if (revised == null) payments else payments.filter { it.timeMs > revised.timeMs }
                paid = after.sumOf { it.amount ?: 0 }
                used += payments.map { it.id }
                when {
                    revised != null && amount == 0L -> revised
                    // Paid as billed. A total stated with it is new spending.
                    payments.sumOf { it.amount ?: 0 } >= item.amount -> payments.lastOrNull()
                    else -> after.lastOrNull()?.takeIf { paid >= amount }
                }
            } else {
                rows.firstOrNull { r ->
                    val debit = r.counted && r.status == Status.POSTED && r.direction == Direction.OUT && r.day in due - 10..due + 5 &&
                        fits(r) && r.amount == item.amount &&
                        (item.merchant == null || r.merchant == null || related(item.merchant, r.merchant))
                    val receipt = item.status == Status.BILL_DUE && r.status == Status.RECEIPT && r.senderKey == item.senderKey &&
                        r.amount == item.amount && r.day in item.day..due + 5 && r.id !in used
                    debit || receipt
                }?.also { used += it.id }
            }
            val state = marked[item.id] ?: when {
                by != null -> DueState.PAID
                today > due + 5 -> DueState.UNSEEN
                else -> DueState.OPEN
            }
            Due(
                item.id, item.merchant ?: item.account.bank, amount, item.currency, minDue, due,
                item.account.takeIf { it.ending != null }, state, by?.id, paid,
            )
        }
    }

    private fun Row.moved() =
        status == Status.POSTED || status == Status.REVERSED || status == Status.REFUND || status == Status.CARD_BILL_RECEIVED

    private fun related(a: String, b: String) = a.contains(b, true) || b.contains(a, true)
}
