package com.grs.sms.safety

import java.io.DataInputStream
import java.io.DataOutputStream
import java.io.File
import java.io.FilterOutputStream
import java.io.IOException
import java.io.InputStream
import java.io.OutputStream
import java.io.PushbackInputStream
import java.security.GeneralSecurityException
import java.security.SecureRandom
import java.util.zip.ZipEntry
import java.util.zip.ZipInputStream
import java.util.zip.ZipOutputStream
import javax.crypto.Cipher
import javax.crypto.SecretKey
import javax.crypto.SecretKeyFactory
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.spec.PBEKeySpec
import javax.crypto.spec.SecretKeySpec
import org.json.JSONArray
import org.json.JSONObject

/*
 * The backup file: a zip of manifest.json, keeps.json, settings.json, sms.jsonl, then for each picture
 * message its files mms/<n>/<i> followed by mms/<n>.json, and end.json with the counts. With a password
 * the whole zip is sealed in chunks of AES-GCM, the key from PBKDF2.
 */

const val FORMAT = 1
private val MAGIC = "SSMSENC1".toByteArray()
private const val ITERATIONS = 600_000
private const val CHUNK = 64 * 1024
private const val MAX_LINE = 1 shl 20
private const val MAX_JSON = 32 shl 20
const val MAX_PART = 32L shl 20
private const val MAX_PARTS = 100

class WrongPassword : IOException()
class BadFile : IOException()
class NewerFile : IOException()

/** One file of a picture message. */
class BPart(val mime: String, val name: String?, val file: File) {
    override fun toString() = "BPart"
}

/** One message of a backup or an import. No readable toString. */
class BMsg(
    val mms: Boolean,
    val address: String,
    val body: String,
    val dateMs: Long,
    val sentMs: Long,
    /** `Telephony.Sms.MESSAGE_TYPE_*`. */
    val box: Int,
    val read: Boolean,
    val subId: Int,
    val slot: Int,
    /** MMS only: address and `PduHeaders` type of every person. */
    val people: List<Pair<String, Int>> = emptyList(),
    val parts: List<BPart> = emptyList(),
    /** MMS only: type and size of every file, also of those left out. See `StoreRow.partsKey`. */
    val partsKey: String = "",
) {
    override fun toString() = "BMsg"

    fun json(): JSONObject = JSONObject()
        .put("a", address).put("b", body).put("d", dateMs).put("s", sentMs).put("x", box)
        .put("r", read).put("i", subId).put("l", slot)
        .apply { if (partsKey.isNotEmpty()) put("k", partsKey) }

    companion object {
        fun of(o: JSONObject, mms: Boolean, parts: List<BPart> = emptyList()): BMsg {
            val people = o.optJSONArray("people")
            return BMsg(
                mms, o.getString("a"), o.getString("b"), o.getLong("d"), o.optLong("s"), o.optInt("x", 1),
                o.optBoolean("r"), o.optInt("i", -1), o.optInt("l"),
                List(people?.length() ?: 0) { people!!.getJSONArray(it).let { p -> p.getString(0) to p.getInt(1) } },
                parts, o.optString("k"),
            )
        }
    }
}

private fun key(password: String, salt: ByteArray, iterations: Int): SecretKey {
    val spec = PBEKeySpec(password.toCharArray(), salt, iterations, 256)
    return try {
        SecretKeySpec(SecretKeyFactory.getInstance("PBKDF2WithHmacSHA256").generateSecret(spec).encoded, "AES")
    } finally {
        spec.clearPassword()
    }
}

/** The key is new for every file, so a counter is a safe nonce. [kind] 0: a chunk, 1: the last, 2: the password check. */
private fun cipher(mode: Int, key: SecretKey, kind: Int, n: Long, header: ByteArray): Cipher =
    Cipher.getInstance("AES/GCM/NoPadding").apply {
        val nonce = java.nio.ByteBuffer.allocate(12).putInt(kind).putLong(n).array()
        init(mode, key, GCMParameterSpec(128, nonce))
        updateAAD(header)
    }

private class Sealed(out: OutputStream, private val key: SecretKey, private val header: ByteArray) : OutputStream() {
    private val out = DataOutputStream(out)
    private val buffer = ByteArray(CHUNK)
    private var used = 0
    private var n = 0L
    private var closed = false

    override fun write(b: Int) = write(byteArrayOf(b.toByte()), 0, 1)

    override fun write(b: ByteArray, off: Int, len: Int) {
        var from = off
        var left = len
        while (left > 0) {
            if (used == CHUNK) chunk(last = false)
            val take = minOf(left, CHUNK - used)
            System.arraycopy(b, from, buffer, used, take)
            used += take
            from += take
            left -= take
        }
    }

    private fun chunk(last: Boolean) {
        val sealed = cipher(Cipher.ENCRYPT_MODE, key, if (last) 1 else 0, n++, header).doFinal(buffer, 0, used)
        out.writeByte(if (last) 1 else 0)
        out.writeInt(sealed.size)
        out.write(sealed)
        used = 0
    }

    override fun close() {
        if (closed) return
        closed = true
        chunk(last = true)
        out.close()
    }
}

private class Opened(input: InputStream, private val key: SecretKey, private val header: ByteArray) : InputStream() {
    private val input = DataInputStream(input)
    private var plain = ByteArray(0)
    private var at = 0
    private var n = 0L
    private var last = false

    override fun read(): Int = if (fill()) plain[at++].toInt() and 0xff else -1

    override fun read(b: ByteArray, off: Int, len: Int): Int {
        if (len == 0) return 0
        if (!fill()) return -1
        val take = minOf(len, plain.size - at)
        System.arraycopy(plain, at, b, off, take)
        at += take
        return take
    }

    private fun fill(): Boolean {
        while (at == plain.size) {
            if (last) return false
            // A cut file ends here, before its last chunk, and throws.
            val flag = input.readByte().toInt()
            val size = input.readInt()
            if (flag !in 0..1 || size !in 16..CHUNK + 16) throw BadFile()
            val sealed = ByteArray(size).also(input::readFully)
            plain = try {
                cipher(Cipher.DECRYPT_MODE, key, flag, n++, header).doFinal(sealed)
            } catch (e: GeneralSecurityException) {
                throw BadFile()
            }
            at = 0
            last = flag == 1
        }
        return true
    }

    override fun close() = input.close()
}

private fun sealed(out: OutputStream, password: String, iterations: Int): OutputStream {
    val salt = ByteArray(16).also(SecureRandom()::nextBytes)
    val header = MAGIC + salt + java.nio.ByteBuffer.allocate(4).putInt(iterations).array()
    val key = key(password, salt, iterations)
    out.write(header)
    out.write(cipher(Cipher.ENCRYPT_MODE, key, 2, 0, header).doFinal(MAGIC))
    return Sealed(out, key, header)
}

/** Whether [input] asks for a password. Reads nothing away. */
fun isSealed(input: PushbackInputStream): Boolean = starts(input, MAGIC)

/** [input] needs a pushback buffer of at least 8 bytes. */
fun starts(input: PushbackInputStream, with: ByteArray): Boolean {
    val head = ByteArray(with.size)
    var got = 0
    while (got < head.size) {
        val n = input.read(head, got, head.size - got)
        if (n < 0) break
        got += n
    }
    if (got > 0) input.unread(head, 0, got)
    return got == head.size && head.contentEquals(with)
}

/** The plain zip inside [input]. A wrong password is known here, before anything else is read. */
fun open(input: PushbackInputStream, password: String): InputStream {
    if (!isSealed(input)) return input
    val data = DataInputStream(input)
    val header = ByteArray(MAGIC.size + 20).also(data::readFully)
    val iterations = java.nio.ByteBuffer.wrap(header, MAGIC.size + 16, 4).int
    // A file can't make the phone work for hours.
    if (iterations !in 1..5_000_000) throw BadFile()
    val check = ByteArray(MAGIC.size + 16).also(data::readFully)
    val key = key(password, header.copyOfRange(MAGIC.size, MAGIC.size + 16), iterations)
    try {
        cipher(Cipher.DECRYPT_MODE, key, 2, 0, header).doFinal(check)
    } catch (e: GeneralSecurityException) {
        throw WrongPassword()
    }
    return Opened(input, key, header)
}

/** Writes in the order the reader needs: the constructor, any number of [sms], then [mms], then [finish]. */
class ArchiveWriter(
    out: OutputStream,
    password: String,
    keeps: JSONObject,
    settings: JSONObject?,
    now: Long = System.currentTimeMillis(),
    iterations: Int = ITERATIONS,
) : AutoCloseable {
    private val zip = ZipOutputStream(if (password.isEmpty()) out else sealed(out, password, iterations))
    private var smsCount = 0
    private var mmsCount = 0
    private var smsOpen = false

    init {
        entry("manifest.json", JSONObject().put("format", FORMAT).put("app", "com.grs.sms").put("createdMs", now))
        entry("keeps.json", keeps)
        settings?.let { entry("settings.json", it) }
    }

    private fun entry(name: String, json: JSONObject) {
        zip.putNextEntry(ZipEntry(name))
        zip.write(json.toString().toByteArray())
        zip.closeEntry()
    }

    fun sms(m: BMsg) {
        check(mmsCount == 0)
        if (!smsOpen) {
            zip.putNextEntry(ZipEntry("sms.jsonl"))
            smsOpen = true
        }
        // JSON escapes new lines, so one message is one line.
        zip.write((m.json().toString() + "\n").toByteArray())
        smsCount++
    }

    /** [parts] writes each file's bytes into the stream it is given. */
    fun mms(m: BMsg, parts: List<Triple<String, String?, (OutputStream) -> Unit>>) {
        endSms()
        val list = JSONArray()
        parts.forEachIndexed { i, (mime, name, copy) ->
            zip.putNextEntry(ZipEntry("mms/$mmsCount/$i"))
            copy(object : FilterOutputStream(zip) {
                override fun write(b: ByteArray, off: Int, len: Int) = zip.write(b, off, len)
                override fun close() = Unit
            })
            zip.closeEntry()
            list.put(JSONObject().put("m", mime).put("n", name ?: ""))
        }
        val people = JSONArray()
        m.people.forEach { people.put(JSONArray().put(it.first).put(it.second)) }
        entry("mms/$mmsCount.json", m.json().put("people", people).put("p", list))
        mmsCount++
    }

    private fun endSms() {
        if (smsOpen) zip.closeEntry()
        smsOpen = false
    }

    fun finish() {
        endSms()
        entry("end.json", JSONObject().put("sms", smsCount).put("mms", mmsCount))
        zip.finish()
    }

    override fun close() = zip.close()
}

class Archived(val keeps: JSONObject?, val settings: JSONObject?)

private val ENTRY = Regex("manifest\\.json|keeps\\.json|settings\\.json|end\\.json|sms\\.jsonl|mms/(\\d{1,9})(\\.json|/(\\d{1,3}))")

/**
 * Reads the whole zip in order. Entry names are only matched, never used as paths: a picture message's files
 * are spooled into [spool] under our own names and are gone when [message] returns. Throws on anything
 * cut short, too large or not ours.
 */
fun readArchive(input: InputStream, spool: File, onHead: (Archived) -> Unit = {}, message: (BMsg) -> Unit) {
    val zip = ZipInputStream(input)
    var manifest = false
    var keeps: JSONObject? = null
    var settings: JSONObject? = null
    var headSent = false
    var sms = 0
    var mms = 0
    var ended = false
    val files = ArrayList<File>()
    spool.mkdirs()
    fun head() {
        if (!headSent) onHead(Archived(keeps, settings))
        headSent = true
    }
    try {
        while (!ended) {
            val entry = zip.nextEntry ?: break
            val match = ENTRY.matchEntire(entry.name) ?: throw BadFile()
            val name = entry.name
            if (!manifest && name != "manifest.json") throw BadFile()
            when {
                name == "manifest.json" -> {
                    val o = JSONObject(text(zip, MAX_JSON))
                    if (o.getString("app") != "com.grs.sms") throw BadFile()
                    if (o.getInt("format") > FORMAT) throw NewerFile()
                    manifest = true
                }
                name == "keeps.json" -> keeps = JSONObject(text(zip, MAX_JSON))
                name == "settings.json" -> settings = JSONObject(text(zip, MAX_JSON))
                name == "sms.jsonl" -> {
                    head()
                    lines(zip) { sms++; message(BMsg.of(JSONObject(it), mms = false)) }
                }
                name == "end.json" -> {
                    head()
                    val o = JSONObject(text(zip, MAX_JSON))
                    if (o.getInt("sms") != sms || o.getInt("mms") != mms || files.isNotEmpty()) throw BadFile()
                    ended = true
                }
                match.groupValues[2] == ".json" -> {
                    head()
                    val o = JSONObject(text(zip, MAX_JSON))
                    val list = o.getJSONArray("p")
                    if (list.length() != files.size) throw BadFile()
                    val parts = files.mapIndexed { i, file ->
                        val p = list.getJSONObject(i)
                        BPart(p.getString("m"), p.optString("n").ifEmpty { null }, file)
                    }
                    mms++
                    message(BMsg.of(o, mms = true, parts))
                    files.forEach(File::delete)
                    files.clear()
                }
                else -> {
                    if (files.size >= MAX_PARTS) throw BadFile()
                    val file = File(spool, "part${files.size}")
                    files += file
                    file.outputStream().use { copyCapped(zip, it, MAX_PART) }
                }
            }
        }
        if (!ended) throw BadFile()
    } finally {
        files.forEach(File::delete)
    }
}

fun copyCapped(from: InputStream, to: OutputStream, cap: Long) {
    val buffer = ByteArray(8192)
    var total = 0L
    while (true) {
        val n = from.read(buffer)
        if (n < 0) return
        total += n
        if (total > cap) throw BadFile()
        to.write(buffer, 0, n)
    }
}

private fun text(from: InputStream, cap: Int): String =
    java.io.ByteArrayOutputStream().also { copyCapped(from, it, cap.toLong()) }.toString("UTF-8")

private fun lines(from: InputStream, each: (String) -> Unit) {
    val buffer = ByteArray(8192)
    val line = java.io.ByteArrayOutputStream()
    while (true) {
        val n = from.read(buffer)
        if (n < 0) break
        var start = 0
        for (i in 0 until n) {
            if (buffer[i] != '\n'.code.toByte()) continue
            line.write(buffer, start, i - start)
            each(line.toString("UTF-8"))
            line.reset()
            start = i + 1
        }
        line.write(buffer, start, n - start)
        if (line.size() > MAX_LINE) throw BadFile()
    }
    // Every line ends with a new line, so anything left was cut.
    if (line.size() > 0) throw BadFile()
}
