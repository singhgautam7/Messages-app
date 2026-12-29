/** Public types of the money engine (05 sections 3, 5, 6; 06). Amounts are minor units, days are epoch days. */
package com.grs.sms.money

import com.grs.sms.Category

/** One message as [MoneyReader] and [TripReader] need it. [category], [isOtp] and [scam] come from sorting. */
class MoneyText(
    val address: String,
    val body: String,
    val timeMs: Long,
    /** Upper case ISO country of the receiving SIM, or empty. */
    val country: String,
    val category: Category,
    val isOtp: Boolean = false,
    val scam: Boolean = false,
    /** Time zone id that turns [timeMs] into a day. */
    val zone: String = java.util.TimeZone.getDefault().id,
) {
    override fun toString() = "MoneyText"
}

/** Stored. */
enum class Direction(val id: Int) { OUT(1), IN(2) }

/** Stored. What the message reports. */
enum class Status(val id: Int) {
    POSTED(1), FAILED(2), REVERSED(3), REFUND(4), UPCOMING(5), STATEMENT(6), BILL_DUE(7), CARD_BILL_RECEIVED(8),
    CARD_BILL_DEBIT(9), OWN_TRANSFER(10), BALANCE(11),
    /** Looks like money but cannot be read: the "Not understood" list. */
    NOT_UNDERSTOOD(12),
    /** A mandate set up, a lien, an EMI conversion: no money moved. */
    NOTICE(13),
    /** A biller's own "payment received"; closes its bill, never counts. */
    RECEIPT(14),
}

/** Stored. */
enum class Instrument(val id: Int) { UNKNOWN(0), ACCOUNT(1), CREDIT_CARD(2), DEBIT_CARD(3), CARD(4), WALLET(5) }

/** Stored. Why a row is or is not in the totals. */
enum class Reason(val id: Int) {
    COUNTED(0), FAILED(1), UPCOMING(2), STATEMENT(3), BALANCE_ONLY(4), SECOND_ALERT(5), OWN_TRANSFER(6), CARD_BILL(7),
    NOT_UNDERSTOOD(8), UNKNOWN_CURRENCY(9), EXCLUDED(10), NOT_TRANSACTION(11), HIDDEN(12), FAILED_REVERSAL(13), NOTICE(14),
}

/** Everything read from one message. A field that could not be read is null. */
class MoneyFacts(
    val amount: Long?,
    /** ISO 4217, or null when the message does not say. */
    val currency: String?,
    val direction: Direction?,
    val status: Status,
    val instrument: Instrument,
    /** Last 3 or 4 digits of the account or card acted on. */
    val ending: String?,
    /** Every account ending the text mentions, for pairing own transfers. */
    val mentions: List<String>,
    /** From the sender header table only. */
    val bank: String?,
    /** A bank named in the text: a suggestion for "Set bank", never applied alone. */
    val bankHint: String?,
    val merchant: String?,
    /** Transaction date. */
    val day: Long,
    val dueDay: Long?,
    val reference: String?,
    /** Stated balance. An available limit is never here. */
    val balance: Long?,
    val limit: Long?,
    val minDue: Long?,
    /** What a card says is owed in all, on a statement or beside a payment, spend or refund. */
    val totalDue: Long?,
    /** The text speaks of a failed payment (a reversal of it moves nothing). */
    val saysFailed: Boolean,
    /** Hashes of the text, with and without its digits, to tell duplicate alerts apart. */
    val print: Int,
    val shape: Int,
) {
    /** Why this message alone is or is not counted; [Ledger] adds what pairing and edits decide. */
    val reason: Reason
        get() = reasonOf(status).let { if (it == Reason.COUNTED && currency == null) Reason.UNKNOWN_CURRENCY else it }

    override fun toString() = "MoneyFacts"
}

internal fun reasonOf(status: Status) = when (status) {
    Status.POSTED, Status.REVERSED, Status.REFUND -> Reason.COUNTED
    Status.FAILED -> Reason.FAILED
    Status.UPCOMING, Status.BILL_DUE -> Reason.UPCOMING
    Status.STATEMENT -> Reason.STATEMENT
    Status.CARD_BILL_RECEIVED, Status.CARD_BILL_DEBIT -> Reason.CARD_BILL
    Status.OWN_TRANSFER -> Reason.OWN_TRANSFER
    Status.BALANCE -> Reason.BALANCE_ONLY
    Status.NOT_UNDERSTOOD -> Reason.NOT_UNDERSTOOD
    Status.NOTICE, Status.RECEIPT -> Reason.NOTICE
}

/** Stored. */
enum class TripKind(val id: Int) { TRAIN(1), FLIGHT(2), BUS(3) }

/** A booked journey. [minute] is minutes after midnight, null when the text gives no time. */
class Trip(val kind: TripKind, val day: Long, val minute: Int?, val title: String) {
    override fun toString() = "Trip"
}

/** What the user changed on one transaction; null means "as read". */
class Edit(
    val amount: Long? = null,
    val currency: String? = null,
    val direction: Direction? = null,
    val merchant: String? = null,
    val ending: String? = null,
    val day: Long? = null,
    val status: Status? = null,
    val excluded: Boolean = false,
    val notTransaction: Boolean = false,
    /** Ids this one must not be paired with. */
    val unlinked: Set<Long> = emptySet(),
) {
    override fun toString() = "Edit"
}

/** One stored transaction. [header] is the sender's header (Senders.header(..).name). */
class StoredTxn(
    val id: Long,
    val senderKey: String,
    val header: String,
    val timeMs: Long,
    val facts: MoneyFacts,
    val edit: Edit = Edit(),
) {
    override fun toString() = "StoredTxn"
}

/** An account or card: institution (or header when unknown) and ending (null: "Account not stated"). */
data class AccountKey(val bank: String, val ending: String?) {
    override fun toString() = "AccountKey"
}

/** The user's account fixes (06 section 6). */
class AccountSettings(
    val bankOfHeader: Map<String, String> = emptyMap(),
    val merged: Map<AccountKey, AccountKey> = emptyMap(),
    val hidden: Set<AccountKey> = emptySet(),
    val instruments: Map<AccountKey, Instrument> = emptyMap(),
) {
    override fun toString() = "AccountSettings"
}

/** Stored. How two transactions are linked. */
enum class LinkKind(val id: Int) { SECOND_ALERT(1), TRANSFER(2), CARD_BILL(3), REVERSAL(4), REFUND(5) }

class Link(val otherId: Long, val kind: LinkKind) {
    override fun toString() = "Link"
}

/** A transaction with edits and pairing applied. */
class Row(
    val id: Long,
    val senderKey: String,
    val timeMs: Long,
    val account: AccountKey,
    val instrument: Instrument,
    val amount: Long?,
    val currency: String?,
    val direction: Direction?,
    val merchant: String?,
    val day: Long,
    val status: Status,
    val reason: Reason,
    /** Stated balance, its own or lent by its second alert. */
    val balance: Long?,
    val limit: Long?,
    val links: List<Link>,
    val possibleDuplicate: Boolean,
    val edited: Boolean,
    val facts: MoneyFacts,
) {
    val counted get() = reason == Reason.COUNTED
    override fun toString() = "Row"
}

/** "From bank SMS" for one currency. */
class Totals(val currency: String, val out: Long, val inn: Long, val count: Int) {
    override fun toString() = "Totals"
}

/** A balance or limit as stated on [day]. */
class Stated(val amount: Long, val currency: String?, val day: Long) {
    override fun toString() = "Stated"
}

class Account(
    val key: AccountKey,
    val instrument: Instrument,
    val totals: List<Totals>,
    val balance: Stated?,
    val limit: Stated?,
    val rows: List<Row>,
) {
    override fun toString() = "Account"
}

/** Stored. Which heading a bank row sits under (06 section 2). */
enum class GroupKind(val id: Int) { BANK(1), WALLET(2), UNKNOWN(3) }

class BankGroup(val name: String, val kind: GroupKind, val totals: List<Totals>, val accounts: List<Account>, val latestMs: Long) {
    override fun toString() = "BankGroup"
}

/** Money that moved without an SMS: positive left the account, negative arrived. Never a transaction, never in a total. */
class Gap(val account: AccountKey, val fromId: Long, val toId: Long, val amount: Long, val currency: String?) {
    override fun toString() = "Gap"
}

/** Stored. */
enum class DueState(val id: Int) { OPEN(1), PAID(2), UNSEEN(3), DISMISSED(4) }

/** An upcoming debit, card statement or bill. [id] is its first reminder. */
class Due(
    val id: Long,
    val payee: String,
    val amount: Long,
    val currency: String?,
    val minDue: Long?,
    val dueDay: Long,
    val account: AccountKey?,
    val state: DueState,
    val paidById: Long?,
    /** Paid towards a card statement so far. */
    val paid: Long,
) {
    override fun toString() = "Due"
}
