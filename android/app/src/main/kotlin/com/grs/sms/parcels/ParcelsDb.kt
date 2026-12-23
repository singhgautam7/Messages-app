package com.grs.sms.parcels

import androidx.room.ColumnInfo
import androidx.room.Dao
import androidx.room.Delete
import androidx.room.Entity
import androidx.room.Index
import androidx.room.Insert
import androidx.room.OnConflictStrategy
import androidx.room.PrimaryKey
import androidx.room.Query
import androidx.room.Update

/** The matcher's last answer for one parcel. It can always be worked out again. */
@Entity(tableName = "parcel", indices = [Index("state", "closed_ms", "id")])
data class ParcelEntity(
    @PrimaryKey(autoGenerate = true) val id: Long = 0,
    /** `CardState.ordinal`. */
    val state: Int,
    /** `ParcelStatus.id`. */
    val status: Int,
    @ColumnInfo(name = "status_ms") val statusMs: Long,
    @ColumnInfo(name = "last_ms") val lastMs: Long,
    @ColumnInfo(name = "closed_ms") val closedMs: Long,
    val food: Boolean,
    @ColumnInfo(name = "return_pickup") val returnPickup: Boolean,
    @ColumnInfo(name = "linked_by") val linkedBy: Int,
    val tracking: String?,
    @ColumnInfo(name = "order_no") val order: String?,
    val shop: String?,
    val courier: String?,
    val item: String?,
    @ColumnInfo(name = "expected_day") val expectedDay: Long?,
    @ColumnInfo(name = "cash_minor") val cashMinor: Long?,
    val currency: String?,
    val code: String?,
    /** `status:atMs:id,id` per step, joined by `|`. */
    val steps: String,
    /** Parcel ids to ask "Same parcel?" about, joined by commas. */
    val maybe: String,
    /** When the state changes by itself. */
    @ColumnInfo(name = "next_ms") val nextMs: Long?,
    /** "Did this arrive?" was sent. */
    val asked: Boolean = false,
) {
    override fun toString() = "ParcelEntity"
}

/** A text the matcher reads. [parcelId] 0: in no parcel. */
@Entity(tableName = "parcel_text", indices = [Index("parcel_id")])
data class ParcelTextEntity(
    @PrimaryKey @ColumnInfo(name = "message_id") val messageId: Long,
    val address: String,
    val country: String,
    @ColumnInfo(name = "is_contact") val isContact: Boolean,
    @ColumnInfo(name = "parcel_id") val parcelId: Long = 0,
    /** The matcher has had it. */
    val seen: Boolean = false,
) {
    override fun toString() = "ParcelTextEntity"
}

/** What the user decided, by message fingerprint, so it survives a restore. */
@Entity(tableName = "parcel_override", indices = [Index("kind", "print", "other", unique = true)])
data class ParcelOverrideEntity(
    @PrimaryKey(autoGenerate = true) val id: Long = 0,
    val kind: Int,
    val print: Long,
    val other: Long = 0,
    @ColumnInfo(name = "at_ms") val atMs: Long,
) {
    companion object {
        const val SEPARATE = 0; const val SAME = 1; const val DELIVERED = 2; const val CLOSED = 3
        const val NOT_YET = 4; const val REOPENED = 5; const val MUTED = 6
    }
}

/** A text as read for the matcher. */
class ParcelInput(
    @ColumnInfo(name = "message_id") val messageId: Long,
    val address: String,
    val country: String,
    @ColumnInfo(name = "is_contact") val isContact: Boolean,
    @ColumnInfo(name = "parcel_id") val parcelId: Long,
    val seen: Boolean,
    @ColumnInfo(name = "date_ms") val dateMs: Long,
    @ColumnInfo(name = "sent_ms") val sentMs: Long,
    val category: Int,
    val fingerprint: Long,
    @ColumnInfo(name = "chat_id") val chatId: Long,
    val body: String,
) {
    val atMs get() = if (sentMs > 0) sentMs else dateMs
    override fun toString() = "ParcelInput"
}

private const val INPUT = "SELECT t.message_id, t.address, t.country, t.is_contact, t.parcel_id, t.seen, " +
    "m.date_ms, m.sent_ms, m.category, m.fingerprint, m.chat_id, f.body FROM parcel_text t " +
    "JOIN message m ON m.id = t.message_id JOIN message_fts f ON f.rowid = t.message_id "

@Dao
interface ParcelsDao {
    @Insert(onConflict = OnConflictStrategy.REPLACE) fun put(texts: List<ParcelTextEntity>)
    @Query("DELETE FROM parcel_text WHERE message_id IN (:ids)") fun drop(ids: List<Long>)
    @Query("DELETE FROM parcel_text WHERE message_id NOT IN (SELECT id FROM message)") fun pruneTexts()

    /** Everything, or all but the texts of parcels quiet since before [cutoff]. */
    @Query(INPUT + "LEFT JOIN parcel p ON p.id = t.parcel_id WHERE p.id IS NULL OR p.last_ms >= :cutoff")
    fun inputs(cutoff: Long): List<ParcelInput>

    @Query("SELECT COUNT(*) FROM parcel_text t JOIN message m ON m.id = t.message_id WHERE t.seen = 0 AND m.date_ms < :cutoff")
    fun unseenBefore(cutoff: Long): Int

    @Query(INPUT + "WHERE t.parcel_id = :parcelId ORDER BY m.date_ms, m.id")
    fun textsOf(parcelId: Long): List<ParcelInput>

    @Query("UPDATE parcel_text SET parcel_id = :parcelId, seen = 1 WHERE message_id IN (:ids)")
    fun assign(ids: List<Long>, parcelId: Long)

    @Query("SELECT parcel_id FROM parcel_text WHERE message_id = :messageId")
    fun parcelOf(messageId: Long): Long?

    @Insert fun insert(parcel: ParcelEntity): Long
    @Update fun update(parcel: ParcelEntity)
    @Delete fun delete(parcels: List<ParcelEntity>)

    @Query("SELECT * FROM parcel") fun all(): List<ParcelEntity>
    @Query("SELECT * FROM parcel WHERE id = :id") fun byId(id: Long): ParcelEntity?
    @Query("SELECT * FROM parcel WHERE state IN (0, 1) ORDER BY status_ms DESC, id DESC") fun open(): List<ParcelEntity>

    @Query(
        "SELECT * FROM parcel WHERE state IN (2, 3) AND (closed_ms < :ms OR (closed_ms = :ms AND id < :id)) " +
            "ORDER BY closed_ms DESC, id DESC LIMIT :limit",
    )
    fun closed(ms: Long, id: Long, limit: Int): List<ParcelEntity>

    @Query("SELECT MIN(next_ms) FROM parcel") fun next(): Long?

    @Insert(onConflict = OnConflictStrategy.IGNORE) fun add(row: ParcelOverrideEntity): Long
    @Query("SELECT * FROM parcel_override") fun overrides(): List<ParcelOverrideEntity>
    @Delete fun remove(rows: List<ParcelOverrideEntity>)
}
