package com.grs.sms.compose

import androidx.room.ColumnInfo
import androidx.room.Dao
import androidx.room.Entity
import androidx.room.Insert
import androidx.room.PrimaryKey
import androidx.room.Query

/** PARKED: its chat was deleted; it comes back with the chat. PENDING waits for its time. SENDING is claimed and is never sent again by itself. */
object ScheduledState { const val PENDING = 0; const val SENDING = 1; const val FAILED = 2; const val MISSED = 3; const val DELETED = 4; const val PARKED = 5 }

/** A text to send later. Kept here, not in Android's store, until it goes. */
@Entity(tableName = "scheduled", indices = [androidx.room.Index("state", "at_ms"), androidx.room.Index("chat_id")])
data class ScheduledEntity(
    @PrimaryKey(autoGenerate = true) val id: Long = 0,
    @ColumnInfo(name = "chat_id") val chatId: Long,
    val text: String,
    /** UTC, with the zone it was chosen in. */
    @ColumnInfo(name = "at_ms") val atMs: Long,
    val zone: String,
    @ColumnInfo(name = "sub_id") val subId: Int,
    val state: Int = ScheduledState.PENDING,
    /** Row of the error catalogue. 0: none. */
    val error: Int = 0,
    @ColumnInfo(name = "created_at") val createdAt: Long,
) {
    /** The same for every try, so the sender makes one message. */
    val clientId get() = "sched-$id-$createdAt"
    override fun toString() = "ScheduledEntity"
}

class ScheduledNext(val chatId: Long, val atMs: Long)

@Dao
interface ScheduledDao {
    @Insert
    fun insert(row: ScheduledEntity): Long

    @Query("SELECT * FROM scheduled WHERE id = :id")
    fun byId(id: Long): ScheduledEntity?

    /** [chatId] 0 is every chat. */
    @Query("SELECT * FROM scheduled WHERE state NOT IN (4, 5) AND (:chatId = 0 OR chat_id = :chatId) ORDER BY at_ms, id")
    fun list(chatId: Long): List<ScheduledEntity>

    @Query("SELECT * FROM scheduled WHERE state = :state ORDER BY at_ms, id")
    fun inState(state: Int): List<ScheduledEntity>

    @Query("SELECT MIN(at_ms) FROM scheduled WHERE state = 0")
    fun nextAt(): Long?

    /** The earliest waiting one of each of these chats. */
    @Query("SELECT chat_id AS chatId, MIN(at_ms) AS atMs FROM scheduled WHERE state = 0 AND chat_id IN (:chatIds) GROUP BY chat_id")
    fun nextPerChat(chatIds: List<Long>): List<ScheduledNext>

    /** Those of a chat with no message left, to [state]: PARKED, DELETED when there is no Undo, or MISSED for the user to decide. */
    @Query(
        "UPDATE scheduled SET state = :state WHERE chat_id IN (:chatIds) AND state IN (0, 2, 3) " +
            "AND NOT EXISTS (SELECT 1 FROM message m WHERE m.chat_id = scheduled.chat_id)",
    )
    fun park(chatIds: List<Long>, state: Int = 5)

    /** The chat is back. One that is overdue by now waits for the user. */
    @Query("UPDATE scheduled SET state = CASE WHEN at_ms <= :now THEN 3 ELSE 0 END WHERE state = 5 AND chat_id IN (:chatIds)")
    fun unpark(chatIds: List<Long>, now: Long)

    /** The claim: 1 for the one caller that may send it. */
    @Query("UPDATE scheduled SET state = 1 WHERE id = :id AND state IN (0, 2, 3)")
    fun claim(id: Long): Int

    @Query("UPDATE scheduled SET state = :state, error = :error WHERE id = :id")
    fun mark(id: Long, state: Int, error: Int = 0)

    /** A row being sent can't be changed. */
    @Query("UPDATE scheduled SET text = :text, at_ms = :atMs, zone = :zone, sub_id = :subId, state = 0, error = 0 WHERE id = :id AND state != 1")
    fun edit(id: Long, text: String, atMs: Long, zone: String, subId: Int): Int

    @Query("DELETE FROM scheduled WHERE id = :id")
    fun delete(id: Long)

    /** Also a parked one whose chat is no longer in the bin: nothing can bring it back. */
    @Query(
        "DELETE FROM scheduled WHERE state = 4 OR (state = 5 AND chat_id NOT IN " +
            "(SELECT c.id FROM chat c JOIN bin b ON b.sender_key = c.sender_key))",
    )
    fun purge()
}
