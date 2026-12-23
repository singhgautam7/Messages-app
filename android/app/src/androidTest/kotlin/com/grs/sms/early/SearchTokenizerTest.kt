package com.grs.sms.early

import android.database.sqlite.SQLiteDatabase
import android.os.Build
import android.util.Log
import org.junit.Assert.assertEquals
import org.junit.Test

/** Early test 3: does this phone's SQLite find Hindi words, card endings and amounts the way search needs? */
class SearchTokenizerTest {
    private val marks = (0x0900..0x0903).plus(0x093A..0x094F).plus(0x0951..0x0957).plus(0x0962..0x0963)
        .joinToString("") { String(Character.toChars(it)) }

    private fun SQLiteDatabase.hits(q: String) =
        rawQuery("SELECT docid FROM t WHERE t MATCH ?", arrayOf(q)).use { it.count }

    @Test
    fun findsWhatSearchNeeds() = SQLiteDatabase.create(null).use { db ->
        val version = db.rawQuery("SELECT sqlite_version()", null).use { it.moveToFirst(); it.getString(0) }
        Log.i("Early", "sqlite=$version api=${Build.VERSION.SDK_INT}")
        db.execSQL("CREATE VIRTUAL TABLE t USING fts4(body, extra, tokenize=unicode61 \"tokenchars=$marks\")")
        db.execSQL("INSERT INTO t VALUES(?, ?)", arrayOf("Rs.1,250.00 debited from A/c XX4821", "4821 1250"))
        db.execSQL("INSERT INTO t VALUES(?, ?)", arrayOf("आपका बिजली बिल बकाया है, आज भुगतान करें", ""))
        assertEquals("card ending", 1, db.hits("4821"))
        assertEquals("amount", 1, db.hits("1250"))
        assertEquals("prefix", 1, db.hits("debi*"))
        assertEquals("Hindi word", 1, db.hits("भुगतान"))
        assertEquals("Hindi word", 1, db.hits("बिजली"))
        assertEquals("Hindi prefix", 1, db.hits("भुग*"))
        assertEquals("half a Hindi word is no match", 0, db.hits("भ"))
    }
}
