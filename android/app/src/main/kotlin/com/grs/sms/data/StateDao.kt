package com.grs.sms.data

import androidx.room.Dao
import androidx.room.Query
import androidx.room.Upsert

/** What the user decided, and the sync checkpoints. */
@Dao
interface StateDao {
    @Query("SELECT * FROM user_state WHERE fingerprint IN (:fingerprints)")
    fun userStates(fingerprints: List<Long>): List<UserStateEntity>

    @Upsert
    fun put(state: UserStateEntity)

    @Query("SELECT * FROM sender_rule")
    fun rules(): List<SenderRuleEntity>

    @Upsert
    fun put(rule: SenderRuleEntity)

    @Query("SELECT * FROM sender_flag")
    fun flags(): List<SenderFlagEntity>

    @Upsert
    fun put(flag: SenderFlagEntity)

    @Query("SELECT value FROM sync_state WHERE name = :name")
    fun value(name: String): Long?

    @Upsert
    fun put(value: SyncStateEntity)

    @Query("DELETE FROM sender_rule WHERE sender_key = :key")
    fun deleteRule(key: String)

    @Query("SELECT * FROM user_state")
    fun allUserStates(): List<UserStateEntity>

    // ── sending ──

    @Query("DELETE FROM sync_state WHERE name = :name")
    fun forget(name: String)

    @Query("SELECT * FROM send_part WHERE message_id = :messageId ORDER BY part")
    fun parts(messageId: Long): List<SendPartEntity>

    @Upsert
    fun put(part: SendPartEntity)

    @Query("SELECT COUNT(*) FROM message WHERE state = 1 AND substr(client_id, 1, length(:prefix)) = :prefix")
    fun queued(prefix: String): Int

    /** QUEUED and SENDING, see [SendState]. */
    @Query("SELECT * FROM message WHERE state IN (1, 2) ORDER BY date_ms, id")
    fun unsettled(): List<MessageEntity>
}
