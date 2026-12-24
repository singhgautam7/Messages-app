package com.grs.sms.safety

import android.content.ContentValues
import android.content.Context
import android.net.Uri
import android.provider.Telephony
import android.provider.Telephony.Sms
import com.grs.sms.R
import com.grs.sms.data.MmsState
import com.grs.sms.Keep
import com.grs.sms.data.Index
import com.grs.sms.data.Kind
import com.grs.sms.mms.pdu.PduHeaders
import com.grs.sms.sim.SimInfo
import com.grs.sms.sorting.SortInput
import com.grs.sms.sorting.Sorter
import com.grs.sms.store.SmsStore
import com.grs.sms.store.StoreRow
import com.grs.sms.store.Stored
import java.io.File
import java.io.IOException
import java.io.InputStream
import java.io.OutputStream
import java.io.PushbackInputStream
import kotlinx.coroutines.CancellationException
import org.json.JSONObject

private const val FROM = 137
private const val TO = 151
private const val PAGE = 500

class Choice(val otp: Boolean, val media: Boolean, val settings: Boolean)

/** What a file holds, worked out before anything is written. */
class Scan(
    val fromXml: Boolean, val messages: Int, val oldestMs: Long, val newestMs: Long, val already: Int,
    val files: Int, val unknownSim: Int, val asSlot: Int,
)

class Restored(val added: Int, val failed: Int, val uiSettings: String?)

/**
 * Export, preview and restore. Restore only adds: a message already there is skipped, so running it again
 * after an interruption finishes it.
 * ponytail: the restart reads the whole file again, a checkpoint only if that proves slow.
 */
class Backup(
    private val context: Context,
    private val store: SmsStore,
    private val keyOf: (String) -> String,
    private val keeps: () -> List<Keep>,
    private val engineSettings: () -> Map<String, Any>,
    private val setSetting: (String, Any?) -> Unit,
    private val sims: () -> List<SimInfo>,
    private val country: (Int) -> String = { "" },
    /** Brings the index up to date with what was written, so the keeps find their messages. */
    private val indexAgain: suspend () -> Unit = {},
    private val iterations: Int = 600_000,
) {
    private val resolver get() = context.contentResolver
    private val spool get() = File(context.cacheDir, "restore")

    // ── out ──

    suspend fun export(
        out: OutputStream,
        password: String,
        uiSettings: String,
        choice: Choice,
        check: () -> Unit = {},
        progress: (Int, Int) -> Unit = { _, _ -> },
    ): Int {
        val saved = JSONObject()
        for (keep in keeps()) {
            val value = keep.save()
            // Without the switch only stars and corrections go along: they belong to the messages.
            if (choice.settings) saved.put(keep.name, value)
            else if (keep.name == CoreKeep.NAME) saved.put(keep.name, JSONObject().put(CoreKeep.USER, value.optJSONArray(CoreKeep.USER)))
        }
        val settings = if (!choice.settings) null else JSONObject()
            .put("engine", JSONObject(engineSettings()))
            .put("ui", runCatching { JSONObject(uiSettings) }.getOrDefault(JSONObject()))
        val total = KINDS.sumOf { (store.stats(it) as? Stored.Ok)?.value?.count ?: throw IOException() }
        val slots = sims().associate { it.subId to it.slot }
        var seen = 0
        var written = 0
        ArchiveWriter(out, password, saved, settings, iterations = iterations).use { writer ->
            for (kind in KINDS) each(kind) { row ->
                check()
                progress(++seen, total)
                if (!choice.otp && isOtp(row)) return@each
                val message = BMsg(
                    kind == Kind.MMS, row.address, readable(row).body, row.dateMs, row.sentMs, row.box, row.read, row.subId,
                    slots[row.subId] ?: 0, if (kind == Kind.MMS) people(row.id) else emptyList(),
                    partsKey = row.partsKey,
                )
                if (kind == Kind.SMS) writer.sms(message) else writer.mms(message, if (choice.media) parts(row.id) else emptyList())
                written++
            }
            writer.finish()
        }
        return written
    }

    /** A picture message that was never downloaded has no words of its own, so it is given some that say so. */
    private fun readable(row: StoreRow): StoreRow {
        if (row.mmsState != MmsState.WAITING) return row
        val note = "${context.getString(R.string.notify_picture)}. ${context.getString(R.string.mms_e39)}"
        return row.copy(body = listOf(row.body, note).filter { it.isNotEmpty() }.joinToString("\n"))
    }

    private fun each(kind: Int, block: (StoreRow) -> Unit) {
        var ms = Long.MAX_VALUE
        var id = Long.MAX_VALUE
        while (true) {
            val page = (store.page(kind, ms, id, PAGE) as? Stored.Ok)?.value ?: throw IOException()
            page.forEach(block)
            val last = page.lastOrNull() ?: return
            ms = last.dateMs
            id = last.id
        }
    }

    private fun isOtp(row: StoreRow) = row.incoming &&
        Sorter.sort(SortInput(row.address, row.body, true, row.dateMs, country(row.subId))).isOtp

    private fun people(mmsId: Long): List<Pair<String, Int>> = buildList {
        resolver.query(Uri.parse("content://mms/$mmsId/addr"), arrayOf("address", "type"), null, null, null)?.use {
            while (it.moveToNext()) {
                val address = it.getString(0) ?: continue
                if (address != "insert-address-token") add(address to it.getInt(1))
            }
        }
    }

    private fun parts(mmsId: Long): List<Triple<String, String?, (OutputStream) -> Unit>> =
        (store.parts(mmsId) as? Stored.Ok)?.value.orEmpty().map { part ->
            Triple(part.mime, part.name) { out: OutputStream ->
                // A file Android has lost leaves an empty part, not a failed backup.
                val input = runCatching { resolver.openInputStream(Uri.parse("content://mms/part/${part.partId}")) }.getOrNull()
                input?.use { copyCapped(it, out, MAX_PART) }
                Unit
            }
        }

    // ── in ──

    /** Whether the file asks for a password. */
    fun needsPassword(input: InputStream): Boolean = input.use { isSealed(PushbackInputStream(it, 8)) }

    private fun read(input: InputStream, password: String, onHead: (Archived) -> Unit, message: (BMsg) -> Unit): Boolean {
        val pushed = PushbackInputStream(input.buffered(), 8)
        if (isSealed(pushed) || starts(pushed, "PK".toByteArray())) {
            readArchive(open(pushed, password), spool, onHead, message)
            return false
        }
        readSmsXml(pushed, spool, message)
        return true
    }

    /** Reads the whole file, so a damaged one is found before anything changes. */
    fun scan(open: () -> InputStream, password: String, check: () -> Unit = {}, progress: (Int) -> Unit = {}): Scan {
        val there = existing()
        val present = sims()
        var messages = 0
        var oldest = Long.MAX_VALUE
        var newest = 0L
        var already = 0
        var files = 0
        var unknown = 0
        val xml = open().use { input ->
            read(input, password, {}) { m ->
                check()
                progress(++messages)
                oldest = minOf(oldest, m.dateMs)
                newest = maxOf(newest, m.dateMs)
                files += m.parts.size
                if (take(there, m)) already++
                else if (m.subId >= 0 && present.none { it.subId == m.subId || it.slot == m.slot }) unknown++
            }
        }
        return Scan(xml, messages, if (messages == 0) 0 else oldest, newest, already, files, unknown, present.firstOrNull()?.slot ?: 0)
    }

    /** [scan] must have passed. Decisions first, so messages are sorted by them as they arrive. */
    suspend fun restore(
        open: () -> InputStream,
        password: String,
        total: Int,
        check: () -> Unit = {},
        progress: (Int, Int) -> Unit = { _, _ -> },
    ): Restored {
        var head = Archived(null, null)
        val there = existing()
        val present = sims()
        val before = count()
        var done = 0
        var tried = 0
        threads.clear()
        batch.clear()
        var core: JSONObject? = null
        // Decisions that change how a message is indexed have to be in before it is.
        open().use { input ->
            val pushed = PushbackInputStream(input.buffered(), 8)
            if (isSealed(pushed) || starts(pushed, "PK".toByteArray())) {
                runCatching {
                    readArchive(open(pushed, password), spool, { head = it; throw Enough() }) { }
                }.exceptionOrNull()?.let { if (it !is Enough) throw it }
                core = head.keeps?.optJSONObject(CoreKeep.NAME)
            }
        }
        core?.let { saved -> keeps().firstOrNull { it.name == CoreKeep.NAME }?.restore(saved) }
        try {
            open().use { input ->
                read(input, password, {}) { m ->
                    check()
                    progress(++done, total)
                    if (take(there, m)) return@read
                    tried++
                    write(m, simFor(m, present))
                }
            }
            flush()
        } catch (e: CancellationException) {
            // What is in stays. Running it again skips it.
            indexAgain()
            throw e
        }
        indexAgain()
        head.keeps?.let { saved ->
            for (keep in keeps()) saved.optJSONObject(keep.name)?.let { keep.restore(it) }
        }
        head.settings?.optJSONObject("engine")?.let { engine ->
            // The app lock is switched on by hand, on the phone it locks.
            for (key in engine.keys()) if (key != "privacy.appLock") setSetting(key, engine.get(key))
        }
        // Android 16 can drop a row without saying so, so the rows are counted.
        val added = (count() - before).coerceIn(0, tried)
        return Restored(added, tried - added, head.settings?.optJSONObject("ui")?.toString())
    }

    private class Enough : RuntimeException()

    private fun count() = KINDS.sumOf { (store.stats(it) as? Stored.Ok)?.value?.count ?: throw IOException() }

    /** How many of each message the phone already has. */
    private fun existing(): HashMap<Long, Int> {
        val there = HashMap<Long, Int>()
        for (kind in KINDS) each(kind) { there.merge(print(readable(it)), 1, Int::plus) }
        return there
    }

    private fun print(row: StoreRow): Long {
        val key = if (row.members.isEmpty()) keyOf(row.address) else row.members.map(keyOf).sorted().joinToString(",")
        return Index.fingerprint(row, key)
    }

    /** True when the phone has this one, which then can't be matched a second time. */
    private fun take(there: HashMap<Long, Int>, m: BMsg): Boolean {
        val row = asRow(m)
        // Without its pictures: the phone may have it with them, or from an earlier restore of this file without.
        if (m.parts.isEmpty() && m.partsKey.isNotEmpty()) return takeOne(there, row.copy(partsKey = m.partsKey)) || takeOne(there, row)
        return takeOne(there, row)
    }

    private fun takeOne(there: HashMap<Long, Int>, row: StoreRow): Boolean {
        val print = print(row)
        val left = there[print] ?: return false
        if (left == 1) there.remove(print) else there[print] = left - 1
        return true
    }

    /** As the store will give it back, see `SmsStore.mms`. */
    private fun asRow(m: BMsg): StoreRow {
        val incoming = m.box == Sms.MESSAGE_TYPE_INBOX
        var members = emptyList<String>()
        if (m.mms) {
            val from = m.people.lastOrNull { it.second == FROM }?.first.orEmpty()
            val to = m.people.filter { it.second != FROM }.map { it.first }
            if (!incoming) members = to.distinct()
            else if (to.size > 1) {
                val mine = sims().mapNotNull { it.number }.map(::tail).toSet()
                members = (listOf(from) + to).distinct().filter { tail(it) !in mine }
            }
            if (members.size < 2) members = emptyList()
        }
        return StoreRow(
            kind = if (m.mms) Kind.MMS else Kind.SMS, id = 0, address = m.address, body = m.body,
            dateMs = if (m.mms) m.dateMs / 1000 * 1000 else m.dateMs, box = m.box, members = members,
            partsKey = m.parts.joinToString { "${it.mime}:${it.file.length()}" },
        )
    }

    private fun tail(number: String) = number.filter(Char::isDigit).takeLast(10)

    /** The same slot when this phone has it, else the first SIM. */
    private fun simFor(m: BMsg, present: List<SimInfo>): Int {
        if (m.subId < 0 && m.slot == 0) return -1
        return (present.firstOrNull { it.slot == m.slot } ?: present.firstOrNull { it.subId == m.subId } ?: present.firstOrNull())
            ?.subId ?: -1
    }

    /** A row Android refuses is left out, and the count shows it. */
    private fun write(m: BMsg, subId: Int) {
        runCatching { if (m.mms) writeMms(m, subId) else writeSms(m, subId) }
    }

    private fun insert(uri: Uri, values: ContentValues): Uri? = runCatching { resolver.insert(uri, values) }.getOrNull()
        ?: if (values.containsKey(Sms.SUBSCRIPTION_ID)) {
            values.remove(Sms.SUBSCRIPTION_ID)
            resolver.insert(uri, values)
        } else null

    /**
     * The chat of each address, for one restore. Left to itself, Android searches all its addresses for every message.
     * ponytail: a chat deleted while a restore runs keeps its old number here. Its messages are still stored and shown.
     */
    private val threads = HashMap<String, Long>()

    private fun threadOf(address: String): Long? = threads[address]
        ?: runCatching { Telephony.Threads.getOrCreateThreadId(context, address) }.getOrNull()?.also { threads[address] = it }

    /** Texts on their way in. Android tells every app about each insert, so they go together. */
    private val batch = ArrayList<ContentValues>()
    private var batchChars = 0

    private fun flush() {
        val rows = batch.toTypedArray()
        batch.clear()
        batchChars = 0
        if (rows.isEmpty() || runCatching { resolver.bulkInsert(Sms.CONTENT_URI, rows) }.getOrDefault(0) == rows.size) return
        // Android says how many it took, not which. Twins in one batch count as one here: the total then says so.
        for (row in rows) runCatching { if (!has(row)) insert(Sms.CONTENT_URI, row) }
    }

    private fun has(row: ContentValues): Boolean = resolver.query(
        Sms.CONTENT_URI, arrayOf("_id"), "date = ? AND type = ? AND address = ? AND body = ?",
        arrayOf(Sms.DATE, Sms.TYPE, Sms.ADDRESS, Sms.BODY).map { row.getAsString(it).orEmpty() }.toTypedArray(), null,
    )!!.use { it.count > 0 }

    private fun writeSms(m: BMsg, subId: Int) {
        batchChars += m.body.length
        batch.add(
            ContentValues().apply {
                put(Sms.ADDRESS, m.address)
                put(Sms.BODY, m.body)
                put(Sms.DATE, m.dateMs)
                put(Sms.DATE_SENT, m.sentMs)
                // Anything that was on its way comes back as failed: nothing is ever sent by itself.
                put(Sms.TYPE, if (m.box == Sms.MESSAGE_TYPE_INBOX || m.box == Sms.MESSAGE_TYPE_SENT) m.box else Sms.MESSAGE_TYPE_FAILED)
                put(Sms.READ, if (m.read) 1 else 0)
                put(Sms.SEEN, 1)
                if (m.address.isNotEmpty()) threadOf(m.address)?.let { put(Sms.THREAD_ID, it) }
                if (subId >= 0) put(Sms.SUBSCRIPTION_ID, subId)
            },
        )
        // One call to Android holds about 1 MB.
        if (batch.size == 100 || batchChars > 100_000) flush()
    }

    private fun writeMms(m: BMsg, subId: Int) {
        val incoming = m.box == Sms.MESSAGE_TYPE_INBOX
        val row = insert(
            Uri.parse("content://mms"),
            ContentValues().apply {
                put("msg_box", if (incoming || m.box == Sms.MESSAGE_TYPE_SENT) m.box else Sms.MESSAGE_TYPE_FAILED)
                put("m_type", if (incoming) 132 else 128)
                put("read", if (m.read) 1 else 0)
                put("seen", 1)
                put("date", m.dateMs / 1000)
                put("date_sent", m.sentMs / 1000)
                put("m_cls", "personal")
                put("v", PduHeaders.CURRENT_MMS_VERSION)
                put("ct_t", "application/vnd.wap.multipart.related")
                val others = m.people.filter { !incoming || it.second == FROM }.map { it.first }.filter { it.isNotEmpty() }
                runCatching { Telephony.Threads.getOrCreateThreadId(context, others.toSet()) }.getOrNull()?.let { put("thread_id", it) }
                if (subId >= 0) put(Sms.SUBSCRIPTION_ID, subId)
            },
        ) ?: return
        val id = row.lastPathSegment!!.toLong()
        try {
            for ((address, type) in m.people) {
                checkNotNull(
                    resolver.insert(
                        Uri.parse("content://mms/$id/addr"),
                        ContentValues().apply { put("address", address); put("type", if (type == 0) TO else type); put("charset", UTF_8) },
                    ),
                )
            }
            val parts = Uri.parse("content://mms/$id/part")
            if (m.body.isNotEmpty()) {
                checkNotNull(
                    resolver.insert(parts, ContentValues().apply { put("ct", "text/plain"); put("seq", 0); put("chset", UTF_8); put("text", m.body) }),
                )
            }
            m.parts.forEachIndexed { i, part ->
                // The name is only a column, but other apps may use it as a file name.
                val name = part.name?.substringAfterLast('/')?.substringAfterLast('\\')?.take(100)?.ifEmpty { null } ?: "part$i"
                val uri = checkNotNull(
                    resolver.insert(parts, ContentValues().apply { put("ct", part.mime); put("seq", i + 1); put("cl", name); put("name", name) }),
                )
                checkNotNull(resolver.openOutputStream(uri)).use { out -> part.file.inputStream().use { it.copyTo(out) } }
            }
        } catch (e: Exception) {
            resolver.delete(row, null, null)
        }
    }

    private companion object {
        const val UTF_8 = 106
        val KINDS = listOf(Kind.SMS, Kind.MMS)
    }
}
