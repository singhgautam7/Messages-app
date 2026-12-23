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
}
