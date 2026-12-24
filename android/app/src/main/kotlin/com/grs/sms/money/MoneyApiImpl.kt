package com.grs.sms.money

import android.content.Context
import android.content.Intent
import android.net.Uri
import com.grs.sms.channel.money.MoneyAccount
import com.grs.sms.channel.money.MoneyApi
import com.grs.sms.channel.money.MoneyBank
import com.grs.sms.channel.money.MoneyDetail
import com.grs.sms.channel.money.MoneyDue
import com.grs.sms.channel.money.MoneyEdit
import com.grs.sms.channel.money.MoneyFilter
import com.grs.sms.channel.money.MoneyHidden
import com.grs.sms.channel.money.MoneyHome
import com.grs.sms.channel.money.MoneyKind
import com.grs.sms.channel.money.MoneyLabel
import com.grs.sms.channel.money.MoneyLink
import com.grs.sms.channel.money.MoneyPage
import com.grs.sms.channel.money.MoneyReason
import com.grs.sms.channel.money.MoneyRename
import com.grs.sms.channel.money.MoneyRow
import com.grs.sms.channel.money.MoneyStated
import com.grs.sms.channel.money.MoneyStatus
import com.grs.sms.channel.money.MoneyTotals
import com.grs.sms.channel.money.MoneyUnread
import com.grs.sms.data.Db
import com.grs.sms.data.Importer
import com.grs.sms.data.MessageEntity
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import com.grs.sms.money.MoneySetEntity as SetType

private const val KUBER = "com.grs.kuber"
private const val PAGE = 60
private const val PREFIX = 120

/** Statuses that are a line in an account: upcoming and balance-only texts are not. */
private val LISTED = setOf(
    Status.POSTED, Status.FAILED, Status.REVERSED, Status.REFUND, Status.CARD_BILL_RECEIVED, Status.CARD_BILL_DEBIT, Status.OWN_TRANSFER,
)
private val UNLISTED = setOf(Reason.HIDDEN, Reason.NOT_TRANSACTION, Reason.NOT_UNDERSTOOD, Reason.SECOND_ALERT, Reason.NOTICE)

/** The money screens' commands over [MoneyStore]. */
class MoneyApiImpl(
    private val context: Context,
    private val store: MoneyStore,
    private val db: Db,
    private val changed: suspend () -> Unit,
    private val io: CoroutineDispatcher = Dispatchers.IO,
) : MoneyApi {
    private suspend fun <T> read(block: () -> T): T = withContext(io) { block() }
    private suspend fun <T> write(block: () -> T): T = withContext(io) { block() }.also { changed() }

    private fun messages(ids: Collection<Long>): Map<Long, MessageEntity> =
        ids.toList().chunked(500).flatMap { db.messages().byIds(it) }.associateBy { it.id }

    private fun totals(of: List<Totals>) = of.map { MoneyTotals(it.currency, it.out, it.inn) }

    private fun listed(r: Row) = r.status in LISTED && r.reason !in UNLISTED

    private fun row(snap: Snap, r: Row, message: MessageEntity?, monthTotals: List<MoneyTotals> = emptyList(), gap: Long? = null) = MoneyRow(
        r.id, r.merchant, snap.txns[r.id]?.means, r.amount, r.currency, r.direction == Direction.IN, r.timeMs, r.day, r.account.ending,
        MoneyStatus.ofRaw(r.status.id - 1)!!, MoneyReason.ofRaw(r.reason.id)!!, r.edited, r.possibleDuplicate, message == null,
        Ledger.month(r.day).toLong(), monthTotals, gap,
    )

    private fun rowsOf(snap: Snap, rows: List<Row>): List<MoneyRow> {
        val messages = messages(rows.map { it.id })
        return rows.map { row(snap, it, messages[it.id]) }
    }

    private fun account(snap: Snap, a: Account, name: String): MoneyAccount {
        val own = snap.rows.filter { it.account == a.key && it.reason !in UNLISTED - Reason.SECOND_ALERT }
        fun stated(value: Stated?, pick: (Row) -> Long?): MoneyStated? {
            val source = own.filter { pick(it) != null }.maxByOrNull { it.timeMs } ?: return null
            val message = db.messages().byId(source.id) ?: return null
            return value?.let { MoneyStated(it.amount, it.currency, source.timeMs, message.chatId, source.id) }
        }
        val key = accountKey(a.key.bank, a.key.ending)
        return MoneyAccount(
            name, a.key.ending, MoneyKind.ofRaw(a.instrument.id)!!, snap.sets[SetType.NAME to key], totals(a.totals),
            stated(Ledger.balance(own, snap.today, a.instrument)) { it.balance }, stated(a.limit) { it.limit },
            snap.settings.merged.filterValues { it == a.key }.keys.map { it.ending ?: it.bank },
        )
    }

    private fun bankOf(snap: Snap, g: BankGroup): MoneyBank {
        val unknown = g.kind == GroupKind.UNKNOWN
        val hint = if (!unknown) null else g.accounts.asSequence().flatMap { it.rows.asSequence() }.firstNotNullOfOrNull { it.facts.bankHint }
        return MoneyBank(
            g.name, g.kind.id.toLong(), g.accounts.map { account(snap, it, g.name) }, totals(g.totals),
            g.name.takeIf { unknown }, hint,
        )
    }

    private fun groups(snap: Snap, month: Int) = Ledger.banks(snap.rows, snap.today, month, snap.settings)

    private fun monthNow(snap: Snap) = Ledger.month(snap.today)

    override suspend fun home(month: Long): MoneyHome = read {
        val state = db.state()
        val dao = db.money()
        val unread = dao.unread()
        val importing = state.value(Importer.DONE) != 1L
        val reading = when {
            importing -> state.value("import.total")?.let { total -> (state.value("import.count") ?: 0) to total }
            unread > 300 -> (dao.messages() - unread).toLong() to dao.messages().toLong()
            else -> null
        }
        // "So far": read again while history is coming in.
        if (reading != null) store.changed()
        val snap = store.snap()
        val chosen = if (month == 0L) monthNow(snap) else month.toInt()
        val months = (snap.rows.filter { it.reason !in UNLISTED }.map { Ledger.month(it.day) } + monthNow(snap)).distinct().sortedDescending()
        MoneyHome(
            store.flag(SetType.GROUP, "") == "1",
            chosen.toLong(),
            months.map { it.toLong() },
            totals(Ledger.totals(snap.rows, chosen)),
            dues(snap, snap.dues.filter { it.state == DueState.OPEN && it.dueDay >= snap.today - 5 }.take(3)),
            groups(snap, chosen).map { bankOf(snap, it) },
            snap.rows.count { it.reason == Reason.NOT_UNDERSTOOD }.toLong(),
            snap.settings.hidden.size.toLong(),
            snap.rows.isEmpty(),
            reading?.first,
            reading?.second,
        )
    }

    override suspend fun setGroupByBank(on: Boolean) = read { store.put(SetType.GROUP, "", if (on) "1" else "0") }

    override suspend fun bank(name: String, month: Long): MoneyBank? = read {
        val snap = store.snap()
        groups(snap, if (month == 0L) monthNow(snap) else month.toInt()).firstOrNull { it.name == name }?.let { bankOf(snap, it) }
    }

    override suspend fun rows(bank: String, ending: String?, oneAccount: Boolean, filter: MoneyFilter, cursor: String?): MoneyPage = read {
        val snap = store.snap()
        // ponytail: the account's rows are filtered again for every page; keep them by account if pages ever lag.
        val all = snap.rows.asReversed().filter { it.account.bank == bank && (!oneAccount || it.account.ending == ending) && listed(it) }
        val byMonth = all.groupBy { Ledger.month(it.day) }
        val shown = all.filter { filter == MoneyFilter.ALL || it.direction == if (filter == MoneyFilter.INN) Direction.IN else Direction.OUT }
        // The cursor is the last row's time and id.
        val after = cursor?.split(':')?.let { it[0].toLong() to it[1].toLong() }
        val start = if (after == null) 0 else shown.indexOfFirst { it.timeMs < after.first || (it.timeMs == after.first && it.id < after.second) }
            .let { if (it < 0) shown.size else it }
        val page = shown.subList(start, minOf(shown.size, start + PAGE))
        val messages = messages(page.map { it.id })
        val months = HashMap<Int, List<MoneyTotals>>()
        val rows = page.mapIndexed { i, r ->
            val month = Ledger.month(r.day)
            val before = shown.getOrNull(start + i - 1)
            val head = if (before != null && Ledger.month(before.day) == month) emptyList()
            else months.getOrPut(month) { totals(Ledger.totals(byMonth.getValue(month))) }
            row(snap, r, messages[r.id], head, snap.gaps[r.id]?.amount?.takeIf { filter == MoneyFilter.ALL && oneAccount })
        }
        val last = page.lastOrNull()
        MoneyPage(rows, last?.takeIf { start + page.size < shown.size }?.let { "${it.timeMs}:${it.id}" })
    }

    private fun linkText(kind: LinkKind, other: Row): String {
        val where = other.account.ending?.let { "XX$it" }
        val amount = other.amount?.let { MoneyLines.amount(it, other.currency) }.orEmpty()
        return when (kind) {
            LinkKind.SECOND_ALERT -> "Another alert for this payment"
            LinkKind.TRANSFER -> listOfNotNull("The other side, in", other.account.bank, where).joinToString(" ")
            LinkKind.CARD_BILL ->
                if (other.status == Status.CARD_BILL_RECEIVED) listOfNotNull("Payment received on card", where).joinToString(" ")
                else listOfNotNull("Paid from", other.account.bank, where).joinToString(" ")
            LinkKind.REVERSAL -> if (other.status == Status.REVERSED) "Reversal of $amount" else "The payment it reverses, $amount"
            LinkKind.REFUND -> if (other.status == Status.REFUND) "Refund of $amount" else "The purchase it refunds, $amount"
        }
    }

    override suspend fun details(id: Long): MoneyDetail? = read {
        val snap = store.snap()
        val r = snap.byId[id] ?: return@read null
        val txn = snap.txns.getValue(id)
        val unlinked = snap.edits[txn.fingerprint]?.unlinked.orEmpty().split(',').mapNotNull { it.toLongOrNull() }
        // Unlinked from this side or from the other one.
        val apart = snap.txns.values.filter {
            it.fingerprint in unlinked || snap.edits[it.fingerprint]?.unlinked?.split(',')?.contains(txn.fingerprint.toString()) == true
        }.mapNotNull { snap.byId[it.messageId] }
        val others = r.links.mapNotNull { l -> snap.byId[l.otherId]?.let { Triple(l.kind, it, false) } } + apart.map { Triple(null, it, true) }
        val messages = messages(others.map { it.second.id } + id)
        val message = messages[id]
        val bin = if (message == null) db.money().binned(txn.senderKey, txn.timeMs) else null
        MoneyDetail(
            row(snap, r, message), r.account.bank, MoneyKind.ofRaw(r.instrument.id)!!, r.facts.reference, txn.sender,
            message?.let { com.grs.sms.Graph.slots()[it.subId]?.toLong() }, message?.chatId ?: 0, bin?.preview, bin?.id,
            others.map { (kind, other, apartNow) ->
                val text = if (kind == null) listOfNotNull("Unlinked:", other.merchant ?: other.account.bank).joinToString(" ") else linkText(kind, other)
                MoneyLink(other.id, (kind?.id ?: 0).toLong(), apartNow, text, messages[other.id]?.chatId ?: 0, other.id)
            },
        )
    }

    override suspend fun label(messageId: Long): MoneyLabel? = read {
        val snap = store.snap()
        val r = snap.byId[messageId]?.takeIf { it.status in LISTED && it.reason != Reason.NOT_TRANSACTION && it.direction != null }
        r?.amount?.let {
            MoneyLabel(r.id, it, r.currency, r.direction == Direction.IN, r.merchant, r.account.ending, MoneyStatus.ofRaw(r.status.id - 1)!!)
        }
    }

    /** Off on a row the engine left out (a card bill, a transfer, a failed one): it counts, and is paired with nothing. */
    override suspend fun setExcluded(id: Long, on: Boolean) = write {
        val row = store.snap().byId[id]
        if (on || row == null || row.reason == Reason.EXCLUDED) store.editRow(id) { it.copy(excluded = on) }
        else {
            val snap = store.snap()
            val apart = row.links.mapNotNull { snap.fingerprint(it.otherId)?.toString() }.joinToString(",")
            store.editRow(id) { it.copy(status = Status.POSTED.id, unlinked = listOf(it.unlinked, apart).filter(String::isNotEmpty).joinToString(",")) }
        }
    }

    override suspend fun setNotTransaction(id: Long, on: Boolean) = write { store.editRow(id) { it.copy(notTransaction = on) } }

    override suspend fun setUnlinked(id: Long, other: Long, on: Boolean) = write { store.setUnlinked(id, other, on) }

    override suspend fun edit(id: Long, edit: MoneyEdit) = write {
        val name = edit.merchant?.trim()?.take(PREFIX)?.ifEmpty { null }
        val read = db.money().txn(id)?.merchant
        val everywhere = if (edit.renameAll && name != null && read != null) read to name else null
        val amount = edit.amount?.takeIf { it > 0 }
        store.editRow(id, everywhere) { e ->
            e.copy(
                amount = amount ?: e.amount,
                currency = edit.currency ?: e.currency,
                direction = edit.incoming?.let { if (it) Direction.IN.id else Direction.OUT.id } ?: e.direction,
                merchant = if (everywhere != null) null else name ?: e.merchant,
                ending = edit.ending ?: e.ending,
                day = edit.day ?: e.day,
                status = edit.status?.let { it.raw + 1 } ?: e.status,
            )
        }
    }

    override suspend fun moveRows(ids: List<Long>, ending: String) = write {
        store.editRows(ids) { _, e -> e.copy(ending = ending) }
        Unit
    }

    override suspend fun undoEdits(id: Long) = write {
        store.editRow(id) { MoneyEditEntity(it.fingerprint, excluded = it.excluded, notTransaction = it.notTransaction, unlinked = it.unlinked) }
    }

    override suspend fun undo() = write { store.undo() }

    override suspend fun mergeAccounts(bank: String, ending: String?, intoEnding: String?) = write { store.merge(bank, ending, intoEnding) }

    override suspend fun unmergeAccounts(bank: String, ending: String?) = write { store.unmerge(bank, ending) }

    override suspend fun hideAccount(bank: String, ending: String?, on: Boolean) =
        write { store.put(SetType.HIDDEN, accountKey(bank, ending), "1".takeIf { on }) }

    override suspend fun renameAccount(bank: String, ending: String?, name: String) =
        write { store.put(SetType.NAME, accountKey(bank, ending), name.trim().take(PREFIX).ifEmpty { null }) }

    override suspend fun setAccountKind(bank: String, ending: String?, kind: MoneyKind) =
        write { store.put(SetType.KIND, accountKey(bank, ending), kind.raw.toString()) }

    override suspend fun removeRename(from: String) = write { store.put(SetType.MERCHANT, from, null) }

    override suspend fun setBank(header: String, bank: String) = write { store.put(SetType.BANK, header, bank.trim().take(PREFIX).ifEmpty { null }) }

    override suspend fun bankNames(): List<String> = read {
        val snap = store.snap()
        (snap.txns.values.mapNotNull { it.bank } + snap.txns.values.mapNotNull { it.bankHint } + snap.settings.bankOfHeader.values).distinct().sorted()
    }

    override suspend fun hidden(): MoneyHidden = read {
        val snap = store.snap()
        fun of(keep: (Row) -> Boolean) = rowsOf(snap, snap.rows.asReversed().filter(keep))
        MoneyHidden(
            of { it.reason == Reason.EXCLUDED },
            of { it.reason == Reason.NOT_TRANSACTION },
            of { it.edited && it.reason != Reason.EXCLUDED && it.reason != Reason.NOT_TRANSACTION },
            snap.settings.hidden.map {
                MoneyAccount(it.bank, it.ending, MoneyKind.UNKNOWN, snap.sets[SetType.NAME to accountKey(it.bank, it.ending)], emptyList(), null, null, emptyList())
            },
            snap.sets.filterKeys { it.first == SetType.MERCHANT }.map { MoneyRename(it.key.second, it.value) },
        )
    }

    private fun dues(snap: Snap, dues: List<Due>): List<MoneyDue> {
        val messages = messages(dues.map { it.id })
        return dues.map { d ->
            val r = snap.byId.getValue(d.id)
            MoneyDue(
                d.id, d.payee, snap.txns[d.id]?.means == "Autopay", r.status == Status.STATEMENT, d.account?.ending, d.amount, d.currency,
                d.minDue, d.dueDay, d.state.id.toLong(), d.paidById?.let { snap.byId[it]?.day }, d.paid, messages[d.id]?.chatId ?: 0, d.id,
                snap.txns[d.id]?.sender.orEmpty(),
            )
        }
    }

    override suspend fun upcoming(): List<MoneyDue> = read { store.snap().let { dues(it, it.dues) } }

    override suspend fun markDue(id: Long, state: Long?) = write {
        db.money().txn(id)?.let { store.put(SetType.DUE_STATE, it.fingerprint.toString(), state?.toString()) }
        Unit
    }

    override suspend fun editDue(id: Long, amount: Long, dueDay: Long) = write {
        val txn = db.money().txn(id)
        if (txn == null || amount <= 0) false
        else true.also { store.put(SetType.DUE_EDIT, txn.fingerprint.toString(), "$amount,$dueDay") }
    }

    override suspend fun notUnderstood(): List<MoneyUnread> = read {
        val snap = store.snap()
        val rows = snap.rows.asReversed().filter { it.reason == Reason.NOT_UNDERSTOOD }
        val messages = messages(rows.map { it.id })
        rows.mapNotNull { r ->
            val message = messages[r.id] ?: return@mapNotNull null
            MoneyUnread(
                r.id, snap.txns[r.id]?.sender.orEmpty(), db.messages().body(r.id).orEmpty(), r.timeMs, message.chatId, r.amount, r.currency,
                r.direction?.let { it == Direction.IN },
            )
        }
    }

    override fun kuberInstalled() = context.packageManager.getLaunchIntentForPackage(KUBER) != null

    override fun addToKuber(income: Boolean, amount: String, name: String): Boolean {
        val uri = Uri.parse("kuber://app/add-transaction").buildUpon()
            .appendQueryParameter("type", if (income) "income" else "expense")
            .appendQueryParameter("amount", amount)
            .appendQueryParameter("name", name)
            .build()
        val intent = Intent(Intent.ACTION_VIEW, uri).setPackage(KUBER).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        return runCatching { context.startActivity(intent) }.isSuccess
    }
}
