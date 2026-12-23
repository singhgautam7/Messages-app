package com.grs.sms.safety

import androidx.room.Dao
import androidx.room.Query
import com.grs.sms.data.ChatEntity
import com.grs.sms.data.MessageEntity
import com.grs.sms.data.UserStateEntity

/** Reads over the index for what the user decided. No tables of its own. */
@Dao
interface SafetyDao {
    @Query("SELECT * FROM user_state WHERE starred = 1 OR category IS NOT NULL")
    fun userStates(): List<UserStateEntity>

    @Query("SELECT * FROM chat WHERE pinned = 1 OR place = 1 OR muted_until != 0 OR sim_lock IS NOT NULL OR draft IS NOT NULL")
    fun decidedChats(): List<ChatEntity>

    @Query("SELECT * FROM message WHERE fingerprint IN (:fingerprints)")
    fun messages(fingerprints: List<Long>): List<MessageEntity>

    @Query("UPDATE chat SET place = 2 WHERE place != 2 AND sender_key IN (SELECT sender_key FROM sender_flag WHERE blocked = 1)")
    fun block(): Int
}
