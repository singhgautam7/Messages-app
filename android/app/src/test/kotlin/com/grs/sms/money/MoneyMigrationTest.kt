package com.grs.sms.money

import android.content.Context
import android.database.sqlite.SQLiteDatabase
import androidx.test.core.app.ApplicationProvider
import com.grs.sms.data.Db
import java.io.File
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.runBlocking
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class MoneyMigrationTest {
    private val context = ApplicationProvider.getApplicationContext<Context>()

    /** The version 3 database, made from the schema Room exported for it. */
    private fun version3() {
        val schema = JSONObject(File("schemas/com.grs.sms.data.Db/3.json").readText()).getJSONObject("database")
        val file = context.getDatabasePath(Db.NAME).apply { parentFile!!.mkdirs() }
        SQLiteDatabase.openOrCreateDatabase(file, null).use { db ->
            val entities = schema.getJSONArray("entities")
            for (i in 0 until entities.length()) {
                val e = entities.getJSONObject(i)
                fun run(sql: String) = db.execSQL(sql.replace("${'$'}{TABLE_NAME}", e.getString("tableName")))
                run(e.getString("createSql"))
                e.optJSONArray("indices")?.let { all -> for (j in 0 until all.length()) run(all.getJSONObject(j).getString("createSql")) }
                e.optJSONArray("contentSyncTriggers")?.let { all -> for (j in 0 until all.length()) run(all.getString(j)) }
            }
            val setup = schema.getJSONArray("setupQueries")
            for (i in 0 until setup.length()) db.execSQL(setup.getString(i))
            db.execSQL("INSERT INTO money_set (type, k, v) VALUES (5, 'Northway Bank|4821', 'Everyday')")
            db.execSQL(
                "INSERT INTO money_txn (message_id, fingerprint, sender_key, sender, header, time_ms, subId, status, instrument, mentions, " +
                    "day, saysFailed, print, shape) VALUES (1, 2, 'K', 'VM-X', 'X', 3, 1, 1, 1, '', 4, 0, 5, 6)",
            )
            db.version = 3
        }
    }

    @Test
    fun theUsersDecisionsSurviveVersion4() {
        version3()
        val db = Db.open(context)
        try {
            runBlocking(Dispatchers.IO) {
                assertEquals("Everyday", db.money().set(MoneySetEntity.NAME, "Northway Bank|4821")?.v)
                assertNull(db.money().txn(1)!!.totalDue)
            }
        } finally {
            db.close()
        }
    }
}
