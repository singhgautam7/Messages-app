package com.grs.sms.store

import android.app.role.RoleManager
import android.content.ContentValues
import android.content.Context
import android.database.Cursor
import android.net.Uri
import android.provider.Telephony
import android.provider.Telephony.Sms
import android.telephony.SubscriptionManager
import com.grs.sms.data.Kind
import com.grs.sms.data.MmsState
import com.grs.sms.mms.Pdu
import com.grs.sms.mms.pdu.PduHeaders

/** One received text, all its parts joined. Never put this in a log: it has no toString on purpose. */
class IncomingSms(val address: String, val body: String, val sentAt: Long, val receivedAt: Long, val subId: Int) {
    override fun toString() = "IncomingSms"
}

enum class StoreError { NO_ROLE, DENIED, FAILED }

/** What a call to Android's store gave back. */
sealed interface Stored<out T> {
    class Ok<T>(val value: T) : Stored<T> {
        override fun toString() = "Ok"
    }
    class Failed(val error: StoreError) : Stored<Nothing> {
        override fun toString() = "Failed $error"
    }

    fun orNull(): T? = (this as? Ok)?.value
}

/** One row of Android's store, SMS or MMS. Dates are milliseconds for both. */
data class StoreRow(
    val kind: Int,
    val id: Long,
    val address: String,
    val body: String,
    val dateMs: Long,
    val sentMs: Long = 0,
    /** `Telephony.Sms.MESSAGE_TYPE_*`; MMS boxes use the same numbers. */
    val box: Int = Sms.MESSAGE_TYPE_INBOX,
    val read: Boolean = false,
    val subId: Int = -1,
    /** Everybody in a group, else empty. */
    val members: List<String> = emptyList(),
    /** Who wrote it, in a group. */
    val author: String? = null,
    val mmsState: Int = MmsState.NONE,
    val mmsBytes: Long = 0,
    val mmsExpires: Long = 0,
    /** Types and sizes of the parts, so two picture messages don't look alike. */
    val partsKey: String = "",
) {
    val incoming get() = box == Sms.MESSAGE_TYPE_INBOX
    override fun toString() = "StoreRow"
}

/** The few columns a reconcile needs. */
class LightRow(val id: Long, val dateMs: Long, val box: Int, val read: Boolean, val threadId: Long)

class StoreStats(val count: Int, val maxId: Long, val newestMs: Long, val unread: Int)

/** A picture message as announced by the carrier, and whether it has been fetched. */
class MmsNotice(val contentLocation: String, val transactionId: String, val expiryMs: Long, val downloaded: Boolean) {
    override fun toString() = "MmsNotice"
}

class StorePart(val partId: Long, val mime: String, val name: String?, val bytes: Long) {
    override fun toString() = "StorePart"
}

fun holdsSmsRole(context: Context): Boolean = runCatching {
    context.getSystemService(RoleManager::class.java).isRoleHeld(RoleManager.ROLE_SMS) ||
        Sms.getDefaultSmsPackage(context) == context.packageName
}.getOrDefault(false)

private fun ownNumbers(context: Context): List<String> = runCatching {
    @Suppress("DEPRECATION", "MissingPermission")
    context.getSystemService(SubscriptionManager::class.java).activeSubscriptionInfoList
        .orEmpty().mapNotNull { it.number }
}.getOrDefault(emptyList())

/** Android's message store. It is the only home of message content. */
class SmsStore(
    private val context: Context,
    private val held: () -> Boolean = { holdsSmsRole(context) },
    private val own: () -> List<String> = { ownNumbers(context) },
) {
    private val resolver get() = context.contentResolver

    /** Null when the store refused the row, which the caller must not treat as saved. */
    fun insertReceived(m: IncomingSms): Uri? = write {
        insert(
            Sms.Inbox.CONTENT_URI,
            ContentValues().apply {
                put(Sms.ADDRESS, m.address)
                put(Sms.BODY, m.body)
                put(Sms.DATE, m.receivedAt)
                put(Sms.DATE_SENT, m.sentAt)
                put(Sms.READ, 0)
                put(Sms.SEEN, 0)
                if (m.subId >= 0) put(Sms.SUBSCRIPTION_ID, m.subId)
            },
        )
    }.orNull()

    /** Into the outbox. The value is the new row's id. */
    fun insertOutgoing(address: String, body: String, dateMs: Long, subId: Int): Stored<Long> = write {
        val uri = insert(
            Sms.CONTENT_URI,
            ContentValues().apply {
                put(Sms.ADDRESS, address)
                put(Sms.BODY, body)
                put(Sms.DATE, dateMs)
                put(Sms.TYPE, Sms.MESSAGE_TYPE_OUTBOX)
                put(Sms.READ, 1)
                put(Sms.SEEN, 1)
                if (subId >= 0) put(Sms.SUBSCRIPTION_ID, subId)
            },
        )
        uri?.lastPathSegment?.toLongOrNull() ?: error("not saved")
    }

    /** SMS only. [box] is a `Sms.MESSAGE_TYPE_*`. */
    fun setType(id: Long, box: Int, errorCode: Int = 0): Stored<Unit> = write {
        val values = ContentValues().apply { put(Sms.TYPE, box); put(Sms.ERROR_CODE, errorCode) }
        check(resolver.update(Uri.withAppendedPath(Sms.CONTENT_URI, "$id"), values, null, null) > 0)
    }

    // ── picture messages going out ──

    /** Into the MMS outbox with its addresses and parts, before the radio hears of it. Nothing is left on failure. */
    fun insertOutgoingMms(recipients: List<String>, text: String, files: List<Pdu.Part>, dateMs: Long, subId: Int): Stored<Long> = write {
        val values = ContentValues().apply {
            put("msg_box", Sms.MESSAGE_TYPE_OUTBOX)
            put("m_type", SEND_REQ)
            put("date", dateMs / 1000)
            put("read", 1)
            put("seen", 1)
            put("v", PduHeaders.CURRENT_MMS_VERSION)
            put("ct_t", "application/vnd.wap.multipart.mixed")
            put("tr_id", "T$dateMs")
            put("m_cls", "personal")
            put("m_size", files.sumOf { it.bytes.size.toLong() } + text.toByteArray().size)
            thread(recipients)?.let { put("thread_id", it) }
            if (subId >= 0) put(Sms.SUBSCRIPTION_ID, subId)
        }
        val id = insert(Uri.parse("content://mms/outbox"), values)?.lastPathSegment?.toLongOrNull() ?: error("not saved")
        try {
            insertAddress(id, "insert-address-token", FROM)
            recipients.forEach { insertAddress(id, it, PduHeaders.TO) }
            val parts = Uri.parse("content://mms/$id/part")
            val words = if (text.isEmpty()) emptyList() else listOf(Pdu.Part("text/plain", "text_0.txt", "UTF-8", text.toByteArray()))
            (words + files).forEachIndexed { i, part -> insertPart(parts, i, part) }
        } catch (e: Exception) {
            resolver.delete(Uri.parse("content://mms/$id"), null, null)
            throw e
        }
        id
    }

    /** Who a stored MMS goes to and what is in it, to compose the PDU. Null when a part can't be read. */
    fun outgoingMms(id: Long): Pair<List<String>, List<Pdu.Part>>? = read {
        val to = mutableListOf<String>()
        query(Uri.parse("content://mms/$id/addr"), arrayOf("address", "type"), null, null, null) { a ->
            while (a.moveToNext()) if (a.long("type").toInt() == PduHeaders.TO) a.string("address")?.let(to::add)
        }
        to.distinct() to allParts(id).map { p ->
            val name = p.part.name ?: "text_0.txt"
            val text = p.text
            val bytes = text?.toByteArray()
                ?: checkNotNull(resolver.openInputStream(Uri.withAppendedPath(PARTS, "${p.part.partId}"))).use { it.readBytes() }
            Pdu.Part(p.part.mime, name, if (text != null) "UTF-8" else null, bytes)
        }
    }.orNull()

    fun setMmsBox(id: Long, box: Int): Stored<Unit> = write {
        val values = ContentValues().apply { put("msg_box", box) }
        check(resolver.update(Uri.parse("content://mms/$id"), values, null, null) > 0)
    }

    fun setRead(kind: Int, ids: List<Long>, read: Boolean): Stored<Int> = write {
        val values = ContentValues().apply {
            put(Sms.READ, if (read) 1 else 0)
            if (read) put(Sms.SEEN, 1)
        }
        ids.chunked(CHUNK).sumOf { resolver.update(uri(kind), values, inIds("_id", it), null) }
    }

    fun delete(kind: Int, ids: List<Long>): Stored<Int> = write {
        ids.chunked(CHUNK).sumOf { resolver.delete(uri(kind), inIds("_id", it), null) }
    }

    /** Newest first, strictly older than ([beforeMs], [beforeId]). MMS compares whole seconds. */
    fun page(kind: Int, beforeMs: Long, beforeId: Long, limit: Int): Stored<List<StoreRow>> = read {
        val date = if (kind == Kind.MMS) beforeMs / 1000 else beforeMs
        rows(
            kind, "${only(kind)} AND (date < ? OR (date = ? AND _id < ?))",
            arrayOf("$date", "$date", "$beforeId"), "date DESC, _id DESC", limit,
        )
    }

    fun rows(kind: Int, ids: List<Long>): Stored<List<StoreRow>> = read {
        ids.chunked(CHUNK).flatMap { rows(kind, "${only(kind)} AND ${inIds("_id", it)}", null, null, it.size) }
    }

    fun lights(kind: Int, afterId: Long = 0): Stored<List<LightRow>> = read {
        val box = if (kind == Kind.MMS) "msg_box" else Sms.TYPE
        query(uri(kind), arrayOf("_id", "date", box, "read", "thread_id"), "${only(kind)} AND _id > $afterId", null, "_id") { c ->
            buildList {
                while (c.moveToNext()) add(
                    LightRow(c.long("_id"), ms(kind, c.long("date")), c.long(box).toInt(), c.long("read") != 0L, c.long("thread_id")),
                )
            }
        }
    }

    fun stats(kind: Int): Stored<StoreStats> = read {
        fun first(column: String) = query(uri(kind), arrayOf("_id", "date"), only(kind), null, "$column DESC") {
            if (it.moveToFirst()) it.long(column) else 0L
        }
        fun count(selection: String) = query(uri(kind), arrayOf("_id"), selection, null, null) { it.count }
        StoreStats(count(only(kind)), first("_id"), ms(kind, first("date")), count("${only(kind)} AND read = 0"))
    }

    /** The files of one MMS, without its text and layout parts. */
    fun parts(mmsId: Long): Stored<List<StorePart>> = read { allParts(mmsId).filter { it.text == null }.map { it.part } }

    // ── inside ──

    private class Part(val part: StorePart, val text: String?)

    private fun allParts(mmsId: Long): List<Part> =
        query(PARTS, null, "mid = $mmsId", null, "_id") { c ->
            buildList {
                while (c.moveToNext()) {
                    val mime = c.string("ct").orEmpty()
                    if (mime == "application/smil") continue
                    val id = c.long("_id")
                    if (mime == "text/plain") {
                        add(Part(StorePart(id, mime, null, 0), c.string("text").orEmpty()))
                    } else {
                        val size = runCatching {
                            resolver.openAssetFileDescriptor(Uri.withAppendedPath(PARTS, "$id"), "r")?.use { it.length }
                        }.getOrNull() ?: 0L
                        add(Part(StorePart(id, mime, c.string("cl") ?: c.string("name"), size.coerceAtLeast(0)), null))
                    }
                }
            }
        }

    // ponytail: the provider has no limit argument, so the cursor is cut here. The query still sorts everything older.
    private fun rows(kind: Int, selection: String, args: Array<String>?, sort: String?, limit: Int): List<StoreRow> =
        query(uri(kind), null, selection, args, sort) { c ->
            buildList {
                while (size < limit && c.moveToNext()) add(if (kind == Kind.MMS) mms(c) else sms(c))
            }
        }

    private fun sms(c: Cursor) = StoreRow(
        kind = Kind.SMS,
        id = c.long("_id"),
        address = c.string(Sms.ADDRESS).orEmpty(),
        body = c.string(Sms.BODY).orEmpty(),
        dateMs = c.long(Sms.DATE),
        sentMs = c.long(Sms.DATE_SENT),
        box = c.long(Sms.TYPE).toInt(),
        read = c.long(Sms.READ) != 0L,
        subId = c.long(Sms.SUBSCRIPTION_ID, -1).toInt(),
    )

    private fun mms(c: Cursor): StoreRow {
        val id = c.long("_id")
        val box = c.long("msg_box").toInt()
        val incoming = box == Sms.MESSAGE_TYPE_INBOX
        var from = ""
        val to = mutableListOf<String>()
        query(Uri.parse("content://mms/$id/addr"), arrayOf("address", "type"), null, null, null) { a ->
            while (a.moveToNext()) {
                val address = a.string("address") ?: continue
                if (address == "insert-address-token") continue
                if (a.long("type").toInt() == FROM) from = address else to += address
            }
        }
        var members = if (incoming) emptyList() else to.distinct()
        if (incoming && to.size > 1) {
            val mine = own().map(::tail).toSet()
            members = (listOf(from) + to).distinct().filter { tail(it) !in mine }
        }
        if (members.size < 2) members = emptyList()

        val parts = allParts(id)
        var subject = c.string("sub").orEmpty()
        // The provider keeps the subject's bytes as Latin-1. 106 is UTF-8.
        if (c.long("sub_cs") == 106L) subject = String(subject.toByteArray(Charsets.ISO_8859_1), Charsets.UTF_8)
        val files = parts.filter { it.text == null }
        val waiting = c.long("m_type").toInt() == NOTIFICATION
        return StoreRow(
            kind = Kind.MMS,
            id = id,
            address = if (incoming) from else to.firstOrNull().orEmpty(),
            body = (listOf(subject) + parts.mapNotNull { it.text }).filter { it.isNotEmpty() }.joinToString("\n"),
            dateMs = ms(Kind.MMS, c.long("date")),
            sentMs = ms(Kind.MMS, c.long("date_sent")),
            box = box,
            read = c.long("read") != 0L,
            subId = c.long("sub_id", -1).toInt(),
            members = members,
            author = from.takeIf { incoming && members.isNotEmpty() },
            mmsState = if (waiting) MmsState.WAITING else if (files.isNotEmpty()) MmsState.READY else MmsState.NONE,
            mmsBytes = c.long("m_size"),
            mmsExpires = ms(Kind.MMS, c.long("exp")),
            partsKey = files.joinToString { "${it.part.mime}:${it.part.bytes}" },
        )
    }

    /** MMS keeps seconds. This is the only place that knows. */
    private fun ms(kind: Int, date: Long) = if (kind == Kind.MMS) date * 1000 else date

    private fun tail(number: String) = number.filter(Char::isDigit).takeLast(10)

    private fun uri(kind: Int): Uri = if (kind == Kind.MMS) Uri.parse("content://mms") else Sms.CONTENT_URI

    /** No drafts, and for MMS only messages: not delivery or read reports. */
    private fun only(kind: Int) = if (kind == Kind.MMS) "msg_box != 3 AND m_type IN (128,130,132)" else "type != 3"

    private fun inIds(column: String, ids: List<Long>) = "$column IN (${ids.joinToString(",")})"

    private fun <T> query(uri: Uri, projection: Array<String>?, selection: String?, args: Array<String>?, sort: String?, block: (Cursor) -> T): T =
        (resolver.query(uri, projection, selection, args, sort) ?: error("no cursor")).use(block)

    /** Null is retried once without the SIM id, which some phones refuse. */
    private fun insert(uri: Uri, values: ContentValues): Uri? = runCatching { resolver.insert(uri, values) }.getOrNull()
        ?: if (values.containsKey(Sms.SUBSCRIPTION_ID)) {
            values.remove(Sms.SUBSCRIPTION_ID)
            resolver.insert(uri, values)
        } else {
            null
        }

    private fun <T> write(block: () -> T): Stored<T> {
        if (!held()) return Stored.Failed(StoreError.NO_ROLE)
        return try {
            val value = block()
            if (value == null) Stored.Failed(StoreError.FAILED) else Stored.Ok(value)
        } catch (e: SecurityException) {
            Stored.Failed(if (held()) StoreError.DENIED else StoreError.NO_ROLE)
        } catch (e: Exception) {
            Stored.Failed(StoreError.FAILED)
        }
    }

    /** A role lost during a read gives empty cursors, so it is checked again after. */
    private fun <T> read(block: () -> T): Stored<T> {
        val result = write(block)
        return if (held()) result else Stored.Failed(StoreError.NO_ROLE)
    }

    private fun Cursor.long(column: String, default: Long = 0): Long {
        val i = getColumnIndex(column)
        return if (i < 0 || isNull(i)) default else getLong(i)
    }

    private fun Cursor.string(column: String): String? {
        val i = getColumnIndex(column)
        return if (i < 0) null else getString(i)
    }

    // ── picture messages coming in ──

    fun hasRole() = held()

    /** The row for a notice already kept. A failed read is null: a second row is better than none. */
    fun mmsByLocation(location: String, transactionId: String): Long? = read {
        query(uri(Kind.MMS), arrayOf("_id"), "ct_l = ? AND tr_id = ?", arrayOf(location, transactionId), null) {
            if (it.moveToFirst()) it.long("_id") else null
        } ?: -1L
    }.orNull()?.takeIf { it >= 0 }

    /** The notice of a picture message, before it is fetched. Null when the store refused it. */
    fun insertMmsNotice(n: Pdu.Notification, from: String, subId: Int, receivedAt: Long): Long? = write {
        val values = ContentValues().apply {
            put("msg_box", Sms.MESSAGE_TYPE_INBOX)
            put("m_type", NOTIFICATION)
            put("read", 0)
            put("seen", 0)
            put("date", receivedAt / 1000)
            put("ct_l", n.contentLocation)
            put("tr_id", n.transactionId)
            put("exp", n.expiryMs / 1000)
            put("m_size", n.size)
            put("m_cls", "personal")
            put("v", PduHeaders.CURRENT_MMS_VERSION)
            put("ct_t", "application/vnd.wap.multipart.related")
            n.subject?.let { putSubject(it) }
            thread(listOf(from))?.let { put("thread_id", it) }
            if (subId >= 0) put(Sms.SUBSCRIPTION_ID, subId)
        }
        val id = insert(Uri.parse("content://mms/inbox"), values)?.lastPathSegment?.toLongOrNull() ?: return@write null
        // Without its sender the notice is still the message.
        if (from.isNotEmpty()) runCatching { insertAddress(id, from, FROM) }
        id
    }.orNull()

    fun mmsNotice(id: Long): MmsNotice? = read {
        query(Uri.parse("content://mms/$id"), null, null, null, null) { c ->
            if (!c.moveToFirst()) null else c.string("ct_l")?.let {
                MmsNotice(it, c.string("tr_id").orEmpty(), c.long("exp") * 1000, c.long("m_type").toInt() != NOTIFICATION)
            }
        }
    }.orNull()

    /**
     * The fetched message into the notice's row. Parts and addresses go first and the type is changed last, so a
     * write that stops half way leaves a notice that can be fetched again.
     */
    fun saveMms(id: Long, message: Pdu.Retrieved): Stored<Unit> = write {
        val row = Uri.parse("content://mms/$id")
        // Deleted while it was on its way: nothing to do.
        val exists = query(row, arrayOf("_id"), null, null, null) { it.count } > 0
        if (!exists) return@write
        val parts = Uri.parse("content://mms/$id/part")
        val addresses = Uri.parse("content://mms/$id/addr")
        val sender = message.from ?: query(addresses, arrayOf("address", "type"), null, null, null) { a ->
            var found: String? = null
            while (a.moveToNext()) if (a.long("type").toInt() == FROM) found = a.string("address")
            found
        }
        resolver.delete(parts, null, null)
        resolver.delete(addresses, null, null)
        sender?.let { insertAddress(id, it, FROM) }
        message.to.forEach { insertAddress(id, it, PduHeaders.TO) }
        message.cc.forEach { insertAddress(id, it, PduHeaders.CC) }
        message.parts.forEachIndexed { i, part -> insertPart(parts, i, part) }

        val values = ContentValues().apply {
            put("m_type", RETRIEVED)
            put("m_size", message.parts.sumOf { it.bytes.size.toLong() })
            if (message.dateMs > 0) put("date_sent", message.dateMs / 1000)
            message.messageId?.let { put("m_id", it) }
            message.subject?.let { putSubject(it) }
            val everybody = listOfNotNull(sender) + message.to + message.cc
            val mine = own().map(::tail).toSet()
            val others = if (message.to.size + message.cc.size > 1) everybody.filter { tail(it) !in mine } else listOfNotNull(sender)
            thread(others)?.let { put("thread_id", it) }
        }
        check(resolver.update(row, values, null, null) > 0)
    }

    private fun insertAddress(id: Long, address: String, type: Int) {
        checkNotNull(
            resolver.insert(
                Uri.parse("content://mms/$id/addr"),
                ContentValues().apply { put("address", address); put("type", type); put("charset", UTF_8) },
            ),
        )
    }

    private fun insertPart(parts: Uri, i: Int, part: Pdu.Part) {
        val mime = part.mime.ifEmpty { "application/octet-stream" }
        val text = mime == "text/plain" || mime == "application/smil"
        // A name from the network, later used as a file name.
        val name = part.name?.substringAfterLast('/')?.substringAfterLast('\\')?.take(100)?.ifEmpty { null } ?: "part$i"
        val values = ContentValues().apply {
            put("ct", mime)
            put("seq", if (mime == "application/smil") -1 else i)
            put("cl", name)
            put("name", name)
            put("cid", "<$name>")
            if (text) {
                val charset = runCatching { charset(part.charset!!) }.getOrDefault(Charsets.UTF_8)
                put("chset", UTF_8)
                put("text", String(part.bytes, charset))
            }
        }
        val uri = checkNotNull(resolver.insert(parts, values))
        if (!text) checkNotNull(resolver.openOutputStream(uri)).use { it.write(part.bytes) }
    }

    /** The provider keeps a subject's bytes as Latin-1. */
    private fun ContentValues.putSubject(subject: String) {
        put("sub", String(subject.toByteArray(Charsets.UTF_8), Charsets.ISO_8859_1))
        put("sub_cs", UTF_8)
    }

    /** The thread other apps will show it in. */
    private fun thread(addresses: List<String>): Long? = runCatching {
        Telephony.Threads.getOrCreateThreadId(context, addresses.filter { it.isNotEmpty() }.toSet())
    }.getOrNull()

    private companion object {
        const val RETRIEVED = 132
        const val UTF_8 = 106
        const val CHUNK = 500
        const val FROM = 137
        const val NOTIFICATION = 130
        const val SEND_REQ = 128
        val PARTS: Uri = Uri.parse("content://mms/part")
    }
}
