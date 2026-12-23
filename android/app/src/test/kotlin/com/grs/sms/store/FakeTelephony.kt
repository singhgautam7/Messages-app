package com.grs.sms.store

import android.content.ContentProvider
import android.content.ContentValues
import android.content.Context
import android.content.pm.ProviderInfo
import android.database.Cursor
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteException
import android.net.Uri
import android.os.ParcelFileDescriptor
import java.io.File
import org.robolectric.shadows.ShadowContentResolver

/** Android's SMS and MMS store, over a real SQLite so selections and sort orders behave. */
class FakeTelephony : ContentProvider() {
    var fail: RuntimeException? = null
    var nullCursor = false
    var refuseSubId = false
    var onQuery: () -> Unit = {}
    val files = HashMap<Long, File>()

    lateinit var db: SQLiteDatabase

    /** What Android's MMS tables also have, for tests that write picture messages. */
    fun addSendColumns() {
        for (column in listOf("tr_id TEXT", "m_cls TEXT", "v INTEGER", "ct_t TEXT")) db.execSQL("ALTER TABLE mms ADD $column")
        for (column in listOf("seq INTEGER", "cid TEXT", "chset INTEGER")) db.execSQL("ALTER TABLE part ADD $column")
        db.execSQL("ALTER TABLE addr ADD charset INTEGER")
    }

    override fun onCreate(): Boolean {
        db = SQLiteDatabase.create(null)
        // As Android: no AUTOINCREMENT, so the id of the newest row is used again.
        db.execSQL(
            "CREATE TABLE sms (_id INTEGER PRIMARY KEY, address TEXT, body TEXT, date INTEGER, date_sent INTEGER DEFAULT 0, " +
                "type INTEGER DEFAULT 1, read INTEGER DEFAULT 0, seen INTEGER, sub_id INTEGER DEFAULT -1, error_code INTEGER, thread_id INTEGER)",
        )
        db.execSQL(
            "CREATE TABLE mms (_id INTEGER PRIMARY KEY, date INTEGER, date_sent INTEGER DEFAULT 0, msg_box INTEGER, read INTEGER, seen INTEGER, " +
                "sub_id INTEGER DEFAULT -1, m_type INTEGER, sub TEXT, sub_cs INTEGER, m_size INTEGER, exp INTEGER, thread_id INTEGER)",
        )
        db.execSQL("CREATE TABLE addr (msg_id INTEGER, address TEXT, type INTEGER)")
        db.execSQL("CREATE TABLE part (_id INTEGER PRIMARY KEY, mid INTEGER, ct TEXT, text TEXT, cl TEXT, name TEXT)")
        return true
    }

    fun sms(address: String, body: String, date: Long, type: Int = 1, read: Boolean = false, id: Long? = null): Long = db.insertOrThrow(
        "sms", null,
        ContentValues().apply {
            id?.let { put("_id", it) }
            put("address", address); put("body", body); put("date", date); put("type", type)
            put("read", if (read) 1 else 0); put("thread_id", address.hashCode())
        },
    )

    fun mms(from: String, to: List<String>, text: String?, seconds: Long, image: File? = null, box: Int = 1, mType: Int = 132): Long {
        val id = db.insertOrThrow(
            "mms", null,
            ContentValues().apply {
                put("date", seconds); put("msg_box", box); put("read", 0); put("m_type", mType); put("thread_id", -(from.hashCode().toLong()))
            },
        )
        (listOf(from to 137) + to.map { it to 151 }).forEach { (address, type) ->
            db.execSQL("INSERT INTO addr VALUES ($id, ?, $type)", arrayOf(address))
        }
        text?.let { db.execSQL("INSERT INTO part (mid, ct, text) VALUES ($id, 'text/plain', ?)", arrayOf(it)) }
        image?.let {
            val part = db.insertOrThrow("part", null, ContentValues().apply { put("mid", id); put("ct", "image/png"); put("cl", "a.png") })
            files[part] = it
        }
        return id
    }

    fun delete(table: String, id: Long) = db.delete(table, "_id = $id", null)

    private fun target(uri: Uri): Pair<String, String?> {
        val path = uri.pathSegments
        if (uri.authority == "sms") return "sms" to path.lastOrNull()?.toLongOrNull()?.let { "_id = $it" }
        return when {
            path.firstOrNull() == "part" -> "part" to path.getOrNull(1)?.let { "_id = $it" }
            path.getOrNull(1) == "addr" -> "addr" to "msg_id = ${path[0]}"
            else -> "mms" to path.firstOrNull()?.let { "_id = $it" }
        }
    }

    private fun where(first: String?, second: String?) =
        listOfNotNull(first, second).joinToString(" AND ") { "($it)" }.ifEmpty { null }

    override fun query(uri: Uri, projection: Array<String>?, selection: String?, args: Array<String>?, sort: String?): Cursor? {
        onQuery()
        fail?.let { throw it }
        if (nullCursor) return null
        val (table, own) = target(uri)
        return db.query(table, projection, where(own, selection), args, null, null, sort)
    }

    override fun insert(uri: Uri, values: ContentValues?): Uri? {
        fail?.let { throw it }
        if (uri.authority == "mms") return insertMms(uri, ContentValues(values))
        if (refuseSubId && values!!.containsKey("sub_id")) return null
        val id = db.insert("sms", null, ContentValues(values).apply { put("thread_id", getAsString("address").hashCode()) })
        return if (id < 0) null else Uri.parse("content://sms/$id")
    }

    private fun insertMms(uri: Uri, values: ContentValues): Uri {
        val path = uri.pathSegments
        return when (path.getOrNull(1)) {
            "addr" -> uri.also { db.insertOrThrow("addr", null, values.apply { put("msg_id", path[0].toLong()) }) }
            "part" -> {
                val id = db.insertOrThrow("part", null, values.apply { put("mid", path[0].toLong()) })
                files[id] = File.createTempFile("part", null)
                Uri.parse("content://mms/part/$id")
            }
            else -> Uri.parse("content://mms/${db.insertOrThrow("mms", null, values)}")
        }
    }

    override fun update(uri: Uri, values: ContentValues?, selection: String?, args: Array<String>?): Int {
        fail?.let { throw it }
        val (table, own) = target(uri)
        return db.update(table, values!!.apply { if (table == "mms") remove("error_code") }, where(own, selection), args)
    }

    override fun delete(uri: Uri, selection: String?, args: Array<String>?): Int {
        fail?.let { throw it }
        val (table, own) = target(uri)
        return db.delete(table, where(own, selection), args)
    }

    override fun openFile(uri: Uri, mode: String): ParcelFileDescriptor =
        ParcelFileDescriptor.open(files[uri.lastPathSegment!!.toLong()] ?: throw SQLiteException(), ParcelFileDescriptor.parseMode(mode))

    override fun getType(uri: Uri): String? = null

    companion object {
        fun install(context: Context): FakeTelephony {
            val provider = FakeTelephony()
            provider.attachInfo(context, ProviderInfo().apply { authority = "sms;mms" })
            ShadowContentResolver.registerProviderInternal("sms", provider)
            ShadowContentResolver.registerProviderInternal("mms", provider)
            return provider
        }
    }
}
