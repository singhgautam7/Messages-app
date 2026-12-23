package com.grs.sms.data

import android.content.Context
import androidx.room.Database
import androidx.room.Room
import androidx.room.RoomDatabase

@Database(
    entities = [
        ChatEntity::class, MessageEntity::class, MessageText::class, ChatSummaryEntity::class, SendPartEntity::class,
        UserStateEntity::class, SenderRuleEntity::class, SenderFlagEntity::class, SyncStateEntity::class,
    ],
    version = 1,
)
abstract class Db : RoomDatabase() {
    abstract fun messages(): MessageDao
    abstract fun chats(): ChatDao
    abstract fun state(): StateDao

    companion object {
        const val NAME = "messages.db"

        fun open(context: Context): Db = Room.databaseBuilder(context, Db::class.java, NAME)
            .setJournalMode(JournalMode.WRITE_AHEAD_LOGGING)
            // ponytail: no migrations until the first release, the index is rebuilt instead. Real ones from version 1.0 on.
            .fallbackToDestructiveMigration(true)
            .build()
    }
}
