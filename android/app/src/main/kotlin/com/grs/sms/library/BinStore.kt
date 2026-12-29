package com.grs.sms.library

import android.content.ContentValues
import android.content.Context
import android.net.Uri
import android.provider.Telephony
import com.grs.sms.data.Kind
import java.io.File
import org.json.JSONArray
import org.json.JSONObject

/**
 * One message of Android's store, every column that can be written back, with the files of an MMS.
 * Only the bin uses this: everything else reads the store through `SmsStore`.
 */
class BinStore(private val context: Context) {
    private val resolver get() = context.contentResolver

    /** Null when there is no such row. Throws when it, or one of its files, can't be read: then nothing is deleted. */
    fun read(kind: Int, id: Long, files: File): JSONObject? {
        val row = rows(uri(kind, id), if (kind == Kind.MMS) MMS else SMS).firstOrNull() ?: return null
        val out = JSONObject().put("id", id).put("row", row)
        if (kind != Kind.MMS) return out
        out.put("addr", JSONArray(rows(Uri.parse("content://mms/$id/addr"), ADDR)))
        val parts = JSONArray()
        query(PARTS, "mid = $id") { c ->
            while (c.moveToNext()) {
                val part = values(c, PART)
                val partId = c.getLong(c.getColumnIndexOrThrow("_id"))
                val mime = part.optString("ct")
                if (mime != "text/plain" && mime != "application/smil") {
                    files.mkdirs()
                    val file = File(files, "$partId")
                    checkNotNull(resolver.openInputStream(Uri.withAppendedPath(PARTS, "$partId"))).use { from ->
                        file.outputStream().use { from.copyTo(it) }
                    }
                    part.put(FILE, file.name)
                }
                parts.put(part)
            }
        }
        return out.put("parts", parts)
    }

    /** The id of the new row. Throws when it can't be written whole, leaving nothing behind. */
    fun write(kind: Int, saved: JSONObject, files: File): Long {
        kept(kind, saved)?.let { return it }
        val row = saved.getJSONObject("row").toValues()
        val box = if (kind == Kind.MMS) "msg_box" else "type"
        // Nothing that comes back may be sent by itself: what was waiting is now failed.
        if (row.getAsInteger(box) in WAITING) row.put(box, Telephony.Sms.MESSAGE_TYPE_FAILED)
        if (kind == Kind.MMS) thread(saved)?.let { row.put("thread_id", it) }
        val id = checkNotNull(insert(if (kind == Kind.MMS) Uri.parse("content://mms") else Telephony.Sms.CONTENT_URI, row)) { "not saved" }
            .lastPathSegment!!.toLong()
        if (kind != Kind.MMS) return id
        try {
            val addresses = saved.getJSONArray("addr")
            for (i in 0 until addresses.length()) {
                checkNotNull(resolver.insert(Uri.parse("content://mms/$id/addr"), addresses.getJSONObject(i).toValues()))
            }
            val parts = saved.getJSONArray("parts")
            for (i in 0 until parts.length()) {
                val part = parts.getJSONObject(i)
                val file = part.optString(FILE).takeIf { it.isNotEmpty() }
                val uri = checkNotNull(resolver.insert(Uri.parse("content://mms/$id/part"), part.toValues()))
                if (file != null) checkNotNull(resolver.openOutputStream(uri)).use { to -> File(files, file).inputStream().use { it.copyTo(to) } }
            }
        } catch (e: Exception) {
            runCatching { resolver.delete(uri(Kind.MMS, id), null, null) }
            throw e
        }
        return id
    }

    /** The row it was copied from, when that is still there: the app was stopped between the copy and the delete. */
    private fun kept(kind: Int, saved: JSONObject): Long? {
        val id = saved.optLong("id").takeIf { it > 0 } ?: return null
        val old = saved.getJSONObject("row")
        val row = rows(uri(kind, id), if (kind == Kind.MMS) MMS else SMS).firstOrNull() ?: return null
        return id.takeIf { SAME.all { old.opt(it) == row.opt(it) } }
    }

    /** A SIM that is gone is refused by some phones, so it is tried once without. */
    private fun insert(uri: Uri, values: ContentValues): Uri? = runCatching { resolver.insert(uri, values) }.getOrNull()
        ?: run { values.remove("sub_id"); resolver.insert(uri, values) }

    private fun thread(saved: JSONObject): Long? = runCatching {
        val addresses = saved.getJSONArray("addr")
        val incoming = saved.getJSONObject("row").optInt("msg_box") == 1
        val wanted = (0 until addresses.length()).map { addresses.getJSONObject(it) }
            .filter { if (incoming) it.optInt("type") == 137 else it.optInt("type") != 137 }
            .map { it.optString("address") }.toSet()
        Telephony.Threads.getOrCreateThreadId(context, wanted)
    }.getOrNull()

    private fun uri(kind: Int, id: Long) = Uri.parse(if (kind == Kind.MMS) "content://mms/$id" else "content://sms/$id")

    private fun rows(uri: Uri, columns: Set<String>): List<JSONObject> =
        query(uri, null) { c -> buildList { while (c.moveToNext()) add(values(c, columns)) } }

    private fun <T> query(uri: Uri, selection: String?, block: (android.database.Cursor) -> T): T =
        checkNotNull(resolver.query(uri, null, selection, null, null)) { "no cursor" }.use(block)

    private fun values(c: android.database.Cursor, columns: Set<String>): JSONObject {
        val out = JSONObject()
        for (i in 0 until c.columnCount) {
            val name = c.getColumnName(i)
            if (name !in columns || c.isNull(i)) continue
            if (c.getType(i) == android.database.Cursor.FIELD_TYPE_INTEGER) out.put(name, c.getLong(i)) else out.put(name, c.getString(i))
        }
        return out
    }

    private fun JSONObject.toValues() = ContentValues().also { values ->
        for (key in keys()) {
            if (key == FILE) continue
            val v = get(key)
            if (v is Number) values.put(key, v.toLong()) else values.put(key, v.toString())
        }
    }

    private companion object {
        const val FILE = "_file"
        val PARTS: Uri = Uri.parse("content://mms/part")

        /** What tells one message from another that got its id. */
        val SAME = listOf("date", "address", "body", "m_id", "tr_id")

        /** Outbox and queued. */
        val WAITING = listOf(4, 6)
        val SMS = setOf(
            "address", "body", "date", "date_sent", "type", "read", "seen", "sub_id", "subject", "protocol",
            "service_center", "status", "reply_path_present", "locked", "error_code",
        )
        val MMS = setOf(
            "date", "date_sent", "msg_box", "read", "seen", "sub_id", "m_type", "sub", "sub_cs", "m_size", "exp", "m_id",
            "ct_l", "tr_id", "ct_t", "m_cls", "v", "pri", "rr", "d_rpt", "st",
        )
        val ADDR = setOf("address", "type", "charset")
        val PART = setOf("seq", "ct", "name", "chset", "cd", "fn", "cid", "cl", "ctt_s", "ctt_t", "text")
    }
}
