package com.grs.sms.data

import android.content.Context
import androidx.room.Database
import androidx.room.Room
import androidx.room.RoomDatabase
import androidx.room.migration.Migration
import androidx.sqlite.db.SupportSQLiteDatabase

@Database(
    entities = [
        ChatEntity::class, MessageEntity::class, MessageText::class, MessageAmountEntity::class, ChatSummaryEntity::class, SendPartEntity::class,
        UserStateEntity::class, SenderRuleEntity::class, SenderFlagEntity::class, SyncStateEntity::class,
        com.grs.sms.compose.ScheduledEntity::class,
        com.grs.sms.library.BinEntity::class, com.grs.sms.library.SearchEntity::class,
        com.grs.sms.rules.NotificationRuleEntity::class,
        com.grs.sms.parcels.ParcelEntity::class, com.grs.sms.parcels.ParcelTextEntity::class, com.grs.sms.parcels.ParcelOverrideEntity::class,
        com.grs.sms.money.MoneyTxnEntity::class, com.grs.sms.money.MoneyTripEntity::class, com.grs.sms.money.MoneyEditEntity::class, com.grs.sms.money.MoneySetEntity::class,
    ],
    version = 4,
)
abstract class Db : RoomDatabase() {
    abstract fun messages(): MessageDao
    abstract fun chats(): ChatDao
    abstract fun state(): StateDao
    abstract fun rules(): com.grs.sms.rules.RulesDao
    abstract fun safety(): com.grs.sms.safety.SafetyDao
    abstract fun scheduled(): com.grs.sms.compose.ScheduledDao
    abstract fun library(): com.grs.sms.library.LibraryDao
    abstract fun money(): com.grs.sms.money.MoneyDao

    abstract fun parcels(): com.grs.sms.parcels.ParcelsDao

    companion object {
        const val NAME = "messages.db"

        /** `money_txn.totalDue`. From here on a bump keeps the data: the user's stars, pins and rules live here. */
        private val MIGRATION_3_4 = object : Migration(3, 4) {
            override fun migrate(db: SupportSQLiteDatabase) = db.execSQL("ALTER TABLE `money_txn` ADD COLUMN `totalDue` INTEGER")
        }

        fun open(context: Context): Db = Room.databaseBuilder(context, Db::class.java, NAME)
            .setJournalMode(JournalMode.WRITE_AHEAD_LOGGING)
            .addMigrations(MIGRATION_3_4)
            // Versions before the first release are rebuilt. A later one with no migration must fail in a test, not wipe.
            .fallbackToDestructiveMigrationFrom(true, 1, 2)
            .build()
    }
}
