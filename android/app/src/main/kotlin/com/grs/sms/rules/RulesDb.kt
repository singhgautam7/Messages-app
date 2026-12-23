package com.grs.sms.rules

import androidx.room.Dao
import androidx.room.Entity
import androidx.room.Insert
import androidx.room.OnConflictStrategy
import androidx.room.PrimaryKey
import androidx.room.Query

/** A rule's conditions and answer are one JSON column: nothing asks the database about them. */
@Entity(tableName = "notification_rule")
data class NotificationRuleEntity(
    @PrimaryKey(autoGenerate = true) val id: Long = 0,
    val position: Int,
    val json: String,
) {
    override fun toString() = "NotificationRuleEntity"
}

@Dao
interface RulesDao {
    @Query("SELECT * FROM notification_rule ORDER BY position, id")
    fun all(): List<NotificationRuleEntity>

    @Query("SELECT * FROM notification_rule WHERE id = :id")
    fun byId(id: Long): NotificationRuleEntity?

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    fun put(rule: NotificationRuleEntity): Long

    @Query("UPDATE notification_rule SET position = :position WHERE id = :id")
    fun move(id: Long, position: Int)

    @Query("DELETE FROM notification_rule WHERE id = :id")
    fun delete(id: Long)
}
