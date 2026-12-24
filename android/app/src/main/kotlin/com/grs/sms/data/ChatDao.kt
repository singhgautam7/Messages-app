package com.grs.sms.data

import androidx.room.Dao
import androidx.room.Insert
import androidx.room.OnConflictStrategy
import androidx.room.Query
import androidx.room.Update

/** The page queries, kept here so a test can ask SQLite how it runs them. */
object Sql {
    private const val LIST =
        "SELECT c.id AS chatId, c.sender_key AS senderKey, c.address, c.type, c.contact_name AS contactName, " +
            "c.photo_uri AS photoUri, c.pinned, c.muted_until AS mutedUntil, c.draft, c.draft_at AS draftAt, IFNULL(s.preview, '') AS preview, s.unread, " +
            "s.last_date AS lastDate, m.id AS messageId, m.state, m.error, m.send_at AS sendAt, m.sub_id AS subId, " +
            "m.author, m.scam, m.is_otp AS isOtp, m.category "

    /** CROSS JOIN fixes the order SQLite walks the tables in. */
    const val PINNED = LIST +
        "FROM chat c CROSS JOIN chat_summary s ON s.chat_id = c.id AND s.category = :category " +
        "CROSS JOIN message m ON m.id = s.last_message_id " +
        "WHERE c.place = 0 AND c.pinned = 1 AND (:unreadOnly = 0 OR s.unread > 0) " +
        "ORDER BY s.last_date DESC, s.chat_id DESC"

    const val PAGE = LIST +
        "FROM chat_summary s CROSS JOIN chat c ON c.id = s.chat_id CROSS JOIN message m ON m.id = s.last_message_id " +
        "WHERE s.category = :category AND s.last_date <= :date AND (s.last_date < :date OR s.chat_id < :chatId) " +
        "AND c.place = 0 AND c.pinned = 0 AND c.draft IS NULL AND (:unreadOnly = 0 OR s.unread > 0) " +
        "ORDER BY s.last_date DESC, s.chat_id DESC LIMIT :limit"

    /**
     * What [PAGE] leaves out: chats with a draft sit at the time of the draft.
     * ponytail: walks the chat table. An index on `draft` would need a new schema version.
     */
    const val DRAFTED = LIST +
        "FROM chat c CROSS JOIN chat_summary s ON s.chat_id = c.id AND s.category = :category " +
        "CROSS JOIN message m ON m.id = s.last_message_id " +
        "WHERE c.draft IS NOT NULL AND c.place = 0 AND c.pinned = 0 AND (:unreadOnly = 0 OR s.unread > 0)"

    /** Every draft, also of a chat that has no message yet. */
    const val DRAFTS = LIST +
        "FROM chat c LEFT JOIN chat_summary s ON s.chat_id = c.id AND s.category = 0 " +
        "LEFT JOIN message m ON m.id = s.last_message_id WHERE c.draft IS NOT NULL ORDER BY c.draft_at DESC, c.id DESC"

    /** Archived or blocked chats, newest first. */
    const val LISTED = LIST +
        "FROM chat c CROSS JOIN chat_summary s ON s.chat_id = c.id AND s.category = 0 " +
        "CROSS JOIN message m ON m.id = s.last_message_id " +
        "WHERE c.place = :place AND s.last_date <= :date AND (s.last_date < :date OR s.chat_id < :chatId) " +
        "ORDER BY s.last_date DESC, s.chat_id DESC LIMIT :limit"

    const val COUNTS =
        "SELECT s.category, COUNT(*) AS total, SUM(s.unread > 0) AS unread " +
            "FROM chat_summary s CROSS JOIN chat c ON c.id = s.chat_id " +
            "WHERE s.category IN (0,1,2,3,4,5,6,7,8) AND c.place = 0 GROUP BY s.category"

    const val OLDER =
        "SELECT * FROM message WHERE chat_id = :chatId AND date_ms <= :date AND (date_ms < :date OR id < :id) " +
            "ORDER BY date_ms DESC, id DESC LIMIT :limit"

    const val NEWER =
        "SELECT * FROM message WHERE chat_id = :chatId AND date_ms >= :date AND (date_ms > :date OR id > :id) " +
            "ORDER BY date_ms, id LIMIT :limit"
}

/** One line of a chat list, before it is dressed for the UI. */
class ListRow(
    val chatId: Long, val senderKey: String, val address: String, val type: Int, val contactName: String?,
    val photoUri: String?, val pinned: Boolean, val mutedUntil: Long, val draft: String?, val draftAt: Long, val preview: String,
    val unread: Int, val lastDate: Long, val messageId: Long, val state: Int, val error: Int, val sendAt: Long,
    val subId: Int, val author: String?, val scam: Boolean, val isOtp: Boolean, val category: Int,
) {
    /** Where it sits in the list. */
    val shownAt get() = if (draft == null) lastDate else maxOf(lastDate, draftAt)

    override fun toString() = "ListRow"
}

class CategoryCount(val category: Int, val total: Int, val unread: Int)

/** `chat` and `chat_summary`. Only [Index] calls the writing ones. */
@Dao
interface ChatDao {
    @Query("SELECT * FROM chat WHERE id = :id")
    fun byId(id: Long): ChatEntity?

    @Query("SELECT * FROM chat WHERE sender_key = :key")
    fun byKey(key: String): ChatEntity?

    @Query("SELECT * FROM chat")
    fun all(): List<ChatEntity>

    @Insert
    fun insert(chat: ChatEntity): Long

    @Update
    fun update(chat: ChatEntity)

    @Query("SELECT last_date FROM chat_summary WHERE chat_id = :chatId AND category = 0")
    fun lastDate(chatId: Long): Long?

    @Query("SELECT * FROM chat_summary ORDER BY chat_id, category")
    fun summaries(): List<ChatSummaryEntity>

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    fun putSummary(summary: ChatSummaryEntity)

    @Query("DELETE FROM chat_summary WHERE chat_id = :chatId AND category = :category")
    fun deleteSummary(chatId: Long, category: Int)

    @Query(Sql.PINNED)
    fun pinned(category: Int, unreadOnly: Boolean): List<ListRow>

    @Query(Sql.PAGE)
    fun page(category: Int, unreadOnly: Boolean, date: Long, chatId: Long, limit: Int): List<ListRow>

    @Query(Sql.DRAFTED)
    fun drafted(category: Int, unreadOnly: Boolean): List<ListRow>

    @Query(Sql.DRAFTS)
    fun drafts(): List<ListRow>

    @Query("SELECT COUNT(*) FROM chat WHERE draft IS NOT NULL")
    fun draftCount(): Int

    @Query(Sql.LISTED)
    fun listed(place: Int, date: Long, chatId: Long, limit: Int): List<ListRow>

    /** [like] is a LIKE pattern with `\` as its escape. */
    @Query(
        "SELECT c.* FROM chat c CROSS JOIN chat_summary s ON s.chat_id = c.id AND s.category = 0 " +
            "WHERE c.contact_name LIKE :like ESCAPE '\\' OR c.address LIKE :like ESCAPE '\\' " +
            "ORDER BY s.last_date DESC LIMIT :limit",
    )
    fun matching(like: String, limit: Int): List<ChatEntity>

    @Query("SELECT COUNT(*) FROM chat c CROSS JOIN chat_summary s ON s.chat_id = c.id AND s.category = 0 WHERE c.place = :place")
    fun inPlace(place: Int): Int

    @Query(Sql.COUNTS)
    fun counts(): List<CategoryCount>
}
