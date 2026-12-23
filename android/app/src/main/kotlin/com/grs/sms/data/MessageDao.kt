package com.grs.sms.data

import androidx.room.Dao
import androidx.room.Query

@Dao
interface MessageDao {
    @Query("SELECT COUNT(*) FROM message")
    fun count(): Int
}
