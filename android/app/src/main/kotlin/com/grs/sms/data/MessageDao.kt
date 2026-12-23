package com.grs.sms.data

import androidx.room.Dao
import androidx.room.Insert
import androidx.room.OnConflictStrategy
import androidx.room.Query
import androidx.room.Update

/** What a reconcile compares with Android's store. */
class IndexLight(val id: Long, val providerId: Long, val dateMs: Long, val incoming: Boolean, val read: Boolean, val state: Int)

class IndexStats(val count: Int, val maxId: Long, val newestMs: Long, val unread: Int)

class ReadTarget(val id: Long, val kind: Int, val providerId: Long)

class Body(val id: Long, val body: String) {
    override fun toString() = "Body"
}

/** `message` and `message_fts`. Only [Index] calls the writing ones. */
@Dao
interface MessageDao {
    @Query("SELECT COUNT(*) FROM message")
    fun count(): Int

    @Query("SELECT * FROM message WHERE id = :id")
    fun byId(id: Long): MessageEntity?

    @Query("SELECT * FROM message WHERE id IN (:ids) ORDER BY date_ms DESC, id DESC")
    fun byIds(ids: List<Long>): List<MessageEntity>

    @Query("SELECT * FROM message WHERE kind = :kind AND provider_id = :providerId")
    fun byProvider(kind: Int, providerId: Long): MessageEntity?

    @Query("SELECT * FROM message WHERE client_id = :clientId")
    fun byClientId(clientId: String): MessageEntity?

    @Insert
    fun insert(message: MessageEntity): Long

    @Update
    fun update(message: MessageEntity)

    @Query("DELETE FROM message WHERE id = :id")
    fun delete(id: Long)

    @Query("DELETE FROM send_part WHERE message_id = :id")
    fun deleteParts(id: Long)

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    fun putText(text: MessageText)

    @Query("DELETE FROM message_fts WHERE rowid = :id")
    fun deleteText(id: Long)

    @Query("SELECT body FROM message_fts WHERE rowid = :id")
    fun body(id: Long): String?

    @Query("SELECT rowid AS id, body FROM message_fts WHERE rowid IN (:ids)")
    fun bodies(ids: List<Long>): List<Body>

    @Query("SELECT * FROM message WHERE chat_id = :chatId ORDER BY date_ms DESC, id DESC LIMIT 1")
    fun last(chatId: Long): MessageEntity?

    @Query("SELECT * FROM message WHERE chat_id = :chatId AND category = :category ORDER BY date_ms DESC, id DESC LIMIT 1")
    fun last(chatId: Long, category: Int): MessageEntity?

    @Query("SELECT COUNT(*) FROM message WHERE chat_id = :chatId AND read = 0 AND incoming = 1")
    fun unread(chatId: Long): Int

    @Query("SELECT COUNT(*) FROM message WHERE chat_id = :chatId AND read = 0 AND category = :category AND incoming = 1")
    fun unread(chatId: Long, category: Int): Int

    @Query("SELECT category FROM message WHERE chat_id = :chatId AND incoming = 1 AND date_ms <= :atMs ORDER BY date_ms DESC, id DESC LIMIT 1")
    fun receivedCategory(chatId: Long, atMs: Long): Int?

    /** `category` 0 means any. */
    @Query("SELECT id, kind, provider_id AS providerId FROM message WHERE chat_id IN (:chatIds) AND read = 0 AND (:category = 0 OR category = :category)")
    fun unreadTargets(chatIds: List<Long>, category: Int): List<ReadTarget>

    @Query("SELECT id, kind, provider_id AS providerId FROM message WHERE chat_id = :chatId AND incoming = 1 AND (:category = 0 OR category = :category) ORDER BY date_ms DESC, id DESC LIMIT 1")
    fun newestReceived(chatId: Long, category: Int): ReadTarget?

    @Query("SELECT id, provider_id AS providerId, date_ms AS dateMs, incoming, read, state FROM message WHERE kind = :kind")
    fun lights(kind: Int): List<IndexLight>

    @Query(
        "SELECT COUNT(*) AS count, IFNULL(MAX(provider_id), 0) AS maxId, IFNULL(MAX(date_ms), 0) AS newestMs, " +
            "IFNULL(SUM(read = 0), 0) AS unread FROM message WHERE kind = :kind",
    )
    fun stats(kind: Int): IndexStats

    @Query(Sql.OLDER)
    fun older(chatId: Long, date: Long, id: Long, limit: Int): List<MessageEntity>

    /** Oldest first. */
    @Query(Sql.NEWER)
    fun newer(chatId: Long, date: Long, id: Long, limit: Int): List<MessageEntity>

    // ── deriving ──

    @Query("SELECT * FROM message WHERE derived = 0 ORDER BY date_ms DESC, id DESC LIMIT :limit")
    fun underived(limit: Int): List<MessageEntity>

    @Query("UPDATE message SET derived = 1 WHERE id IN (:ids)")
    fun markDerived(ids: List<Long>)

    @Query("UPDATE message SET derived = 0")
    fun deriveAgain()
}
