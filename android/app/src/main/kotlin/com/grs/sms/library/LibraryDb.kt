package com.grs.sms.library

import androidx.room.ColumnInfo
import androidx.room.Dao
import androidx.room.Entity
import androidx.room.Index
import androidx.room.Insert
import androidx.room.OnConflictStrategy
import androidx.room.PrimaryKey
import androidx.room.Query
import androidx.room.Update

/**
 * One deleted message, whole. [row] is its row of Android's store, its addresses and its parts as JSON;
 * the files of its parts are in `files/bin/<id>`.
 */
@Entity(tableName = "bin", indices = [Index("deleted_at", "id"), Index("batch")])
data class BinEntity(
    @PrimaryKey(autoGenerate = true) val id: Long = 0,
    /** Everything deleted by one action, for Undo. */
    val batch: Long,
    val kind: Int,
    val row: String,
    @ColumnInfo(name = "sender_key") val senderKey: String,
    val title: String,
    val type: Int,
    @ColumnInfo(name = "photo_uri") val photoUri: String?,
    @ColumnInfo(name = "is_contact") val isContact: Boolean,
    val preview: String,
    @ColumnInfo(name = "is_otp") val isOtp: Boolean,
    @ColumnInfo(name = "date_ms") val dateMs: Long,
    @ColumnInfo(name = "deleted_at") val deletedAt: Long,
) {
    override fun toString() = "BinEntity"
}

@Entity(tableName = "search_history")
data class SearchEntity(@PrimaryKey val query: String, val at: Long) {
    override fun toString() = "SearchEntity"
}

@Dao
interface LibraryDao {
    @Insert
    fun insert(item: BinEntity): Long

    @Update
    fun update(item: BinEntity)

    @Query("SELECT * FROM bin WHERE deleted_at <= :date AND (deleted_at < :date OR id < :id) ORDER BY deleted_at DESC, id DESC LIMIT :limit")
    fun bin(date: Long, id: Long, limit: Int): List<BinEntity>

    @Query("SELECT * FROM bin WHERE id IN (:ids) ORDER BY date_ms, id")
    fun byIds(ids: List<Long>): List<BinEntity>

    @Query("SELECT id FROM bin WHERE batch = :batch")
    fun batch(batch: Long): List<Long>

    @Query("SELECT id FROM bin")
    fun ids(): List<Long>

    @Query("SELECT id FROM bin WHERE deleted_at < :before")
    fun expired(before: Long): List<Long>

    @Query("SELECT MIN(deleted_at) FROM bin")
    fun oldest(): Long?

    @Query("SELECT COUNT(*) FROM bin")
    fun count(): Int

    @Query("DELETE FROM bin WHERE id IN (:ids)")
    fun delete(ids: List<Long>)

    @Query("SELECT `query` FROM search_history ORDER BY at DESC")
    fun searches(): List<String>

    @Query("SELECT * FROM search_history")
    fun searchRows(): List<SearchEntity>

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    fun put(search: SearchEntity)

    @Query("DELETE FROM search_history WHERE `query` = :query")
    fun removeSearch(query: String)

    @Query("DELETE FROM search_history")
    fun clearSearches()

    /** The last [keep] stay. */
    @Query("DELETE FROM search_history WHERE `query` NOT IN (SELECT `query` FROM search_history ORDER BY at DESC LIMIT :keep)")
    fun trimSearches(keep: Int)
}
