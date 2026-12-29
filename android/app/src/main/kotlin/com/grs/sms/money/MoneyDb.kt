package com.grs.sms.money

import androidx.room.ColumnInfo
import androidx.room.Dao
import androidx.room.Entity
import androidx.room.Insert
import androidx.room.OnConflictStrategy
import androidx.room.PrimaryKey
import androidx.room.Query

/** What [MoneyReader] read from one message. It can always be read again. */
@Entity(tableName = "money_txn", indices = [androidx.room.Index("fingerprint")])
data class MoneyTxnEntity(
    @PrimaryKey @ColumnInfo(name = "message_id") val messageId: Long,
    val fingerprint: Long,
    @ColumnInfo(name = "sender_key") val senderKey: String,
    val sender: String,
    val header: String,
    @ColumnInfo(name = "time_ms") val timeMs: Long,
    val subId: Int,
    /** "UPI". */
    val means: String?,
    val amount: Long?,
    val currency: String?,
    val direction: Int?,
    val status: Int,
    val instrument: Int,
    val ending: String?,
    val mentions: String,
    val bank: String?,
    val bankHint: String?,
    val merchant: String?,
    val day: Long,
    val dueDay: Long?,
    val reference: String?,
    val balance: Long?,
    val cardLimit: Long?,
    val minDue: Long?,
    val totalDue: Long?,
    val saysFailed: Boolean,
    val print: Int,
    val shape: Int,
) {
    val facts
        get() = MoneyFacts(
            amount, currency, direction?.let { d -> Direction.entries.first { it.id == d } }, Status.entries.first { it.id == status },
            Instrument.entries.first { it.id == instrument }, ending, if (mentions.isEmpty()) emptyList() else mentions.split(','), bank,
            bankHint, merchant, day, dueDay, reference, balance, cardLimit, minDue, totalDue, saysFailed, print, shape,
        )

    override fun toString() = "MoneyTxnEntity"
}

@Entity(tableName = "money_trip")
data class MoneyTripEntity(
    @PrimaryKey @ColumnInfo(name = "message_id") val messageId: Long,
    val fingerprint: Long,
    val kind: Int,
    val day: Long,
    val minute: Int?,
    val title: String,
) {
    override fun toString() = "MoneyTripEntity"
}

/** What the user changed on one transaction, by message fingerprint. Null: as read. */
@Entity(tableName = "money_edit")
data class MoneyEditEntity(
    @PrimaryKey val fingerprint: Long,
    val amount: Long? = null,
    val currency: String? = null,
    val direction: Int? = null,
    val merchant: String? = null,
    val ending: String? = null,
    val day: Long? = null,
    val status: Int? = null,
    val excluded: Boolean = false,
    val notTransaction: Boolean = false,
    /** Fingerprints not to pair with, comma separated. */
    val unlinked: String = "",
    val changedAt: Long = 0,
) {
    override fun toString() = "MoneyEditEntity"
}

/** Every other decision: account fixes, merchant renames, due marks, switches. [v] null removes it. */
@Entity(tableName = "money_set", primaryKeys = ["type", "k"])
data class MoneySetEntity(val type: Int, val k: String, val v: String) {
    override fun toString() = "MoneySetEntity"

    companion object {
        const val BANK = 1; const val MERGE = 2; const val HIDDEN = 3; const val KIND = 4; const val NAME = 5
        const val MERCHANT = 6; const val DUE_STATE = 7; const val DUE_EDIT = 8; const val REMINDED = 9; const val GROUP = 10
    }
}

@Dao
interface MoneyDao {
    @Insert(onConflict = OnConflictStrategy.REPLACE)
    fun put(txn: MoneyTxnEntity)

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    fun put(trip: MoneyTripEntity)

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    fun put(edit: MoneyEditEntity)

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    fun put(set: MoneySetEntity)

    /** This message, and a gone one that was the same message. */
    @Query("DELETE FROM money_txn WHERE message_id = :id OR (fingerprint = :print AND message_id NOT IN (SELECT id FROM message))")
    fun forget(id: Long, print: Long): Int

    @Query("DELETE FROM money_trip WHERE message_id = :id OR (fingerprint = :print AND message_id NOT IN (SELECT id FROM message))")
    fun forgetTrip(id: Long, print: Long): Int

    /** A message in the Recycle bin keeps its transaction. */
    @Query(
        "DELETE FROM money_txn WHERE message_id NOT IN (SELECT id FROM message) " +
            "AND NOT EXISTS (SELECT 1 FROM bin b WHERE b.sender_key = money_txn.sender_key AND b.date_ms = money_txn.time_ms)",
    )
    fun prune(): Int

    @Query("DELETE FROM money_trip WHERE message_id NOT IN (SELECT id FROM message)")
    fun pruneTrips(): Int

    /** Without blocked chats. */
    @Query(
        "SELECT t.* FROM money_txn t LEFT JOIN message m ON m.id = t.message_id LEFT JOIN chat c ON c.id = m.chat_id " +
            "WHERE c.place IS NULL OR c.place != 2",
    )
    fun txns(): List<MoneyTxnEntity>

    @Query("SELECT * FROM money_txn WHERE message_id = :id")
    fun txn(id: Long): MoneyTxnEntity?

    /** Changes when a chat is blocked or a message goes to the bin, without anything being derived. */
    @Query(
        "SELECT (SELECT IFNULL(SUM(id), 0) + COUNT(*) * 1000003 FROM chat WHERE place = 2) * 31 + " +
            "(SELECT COUNT(*) FROM money_txn WHERE message_id NOT IN (SELECT id FROM message))",
    )
    fun stamp(): Long

    @Query("SELECT * FROM money_trip")
    fun trips(): List<MoneyTripEntity>

    @Query("SELECT * FROM money_edit")
    fun edits(): List<MoneyEditEntity>

    @Query("SELECT * FROM money_edit WHERE fingerprint = :print")
    fun edit(print: Long): MoneyEditEntity?

    @Query("DELETE FROM money_edit WHERE fingerprint = :print")
    fun deleteEdit(print: Long)

    @Query("SELECT * FROM money_set")
    fun sets(): List<MoneySetEntity>

    @Query("SELECT * FROM money_set WHERE type = :type AND k = :k")
    fun set(type: Int, k: String): MoneySetEntity?

    @Query("DELETE FROM money_set WHERE type = :type AND k = :k")
    fun unset(type: Int, k: String)

    @Query("SELECT COUNT(*) FROM message WHERE derived = 0")
    fun unread(): Int

    @Query("SELECT COUNT(*) FROM message")
    fun messages(): Int

    @Query("SELECT id, preview FROM bin WHERE sender_key = :senderKey AND date_ms = :dateMs LIMIT 1")
    fun binned(senderKey: String, dateMs: Long): MoneyBinned?
}

data class MoneyBinned(val id: Long, val preview: String) {
    override fun toString() = "MoneyBinned"
}
