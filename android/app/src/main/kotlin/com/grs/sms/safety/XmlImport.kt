package com.grs.sms.safety

import android.util.Xml
import java.io.File
import java.io.InputStream
import org.xmlpull.v1.XmlPullParser

private const val FROM = 137
private const val TO = 151
private const val MAX_PARTS = 100

private fun XmlPullParser.text(name: String): String? = getAttributeValue(null, name)?.takeIf { it != "null" }
private fun XmlPullParser.number(name: String, default: Long = 0) = text(name)?.toLongOrNull() ?: default

/** Seconds and milliseconds both turn up. */
private fun millis(value: Long) = if (value in 1 until 100_000_000_000L) value * 1000 else value

/**
 * A file of the "SMS Backup & Restore" app, one message at a time. A document type is refused, so no entity
 * can be declared. Part files are spooled into [spool] and are gone when [message] returns.
 */
fun readSmsXml(input: InputStream, spool: File, message: (BMsg) -> Unit) {
    val parser = Xml.newPullParser()
    parser.setInput(input, null)
    var root = false
    var mms: MmsDraft? = null
    spool.mkdirs()
    try {
        while (true) {
            // nextToken, or the document type passes unseen.
            when (parser.nextToken()) {
                XmlPullParser.DOCDECL -> throw BadFile()
                XmlPullParser.END_DOCUMENT -> break
                XmlPullParser.START_TAG -> {
                    if (!root) {
                        if (parser.name != "smses") throw BadFile()
                        root = true
                    } else {
                        when (parser.name) {
                            "sms" -> sms(parser)?.let(message)
                            "mms" -> mms = MmsDraft(parser)
                            "part" -> mms?.part(parser, spool)
                            "addr" -> mms?.addr(parser)
                        }
                    }
                }
                XmlPullParser.END_TAG -> if (parser.name == "mms") {
                    mms?.let {
                        it.message()?.let(message)
                        it.clear()
                    }
                    mms = null
                }
            }
        }
        // Cut short: the root was never closed.
        if (!root || parser.depth != 0 || mms != null) throw BadFile()
    } finally {
        mms?.clear()
    }
}

private fun sms(p: XmlPullParser): BMsg? {
    val box = p.number("type", 1).toInt()
    // A draft is not a message.
    if (box == 3) return null
    val address = p.text("address") ?: return null
    return BMsg(
        mms = false, address = address, body = p.text("body") ?: "", dateMs = millis(p.number("date")),
        sentMs = millis(p.number("date_sent")), box = box, read = p.number("read", 1) != 0L,
        subId = p.number("sub_id", -1).toInt(), slot = 0,
    )
}

private class MmsDraft(p: XmlPullParser) {
    private val box = p.number("msg_box", 1).toInt()
    // The store keeps whole seconds for picture messages.
    private val date = millis(p.number("date")) / 1000 * 1000
    private val sent = millis(p.number("date_sent")) / 1000 * 1000
    private val read = p.number("read", 1) != 0L
    private val subId = p.number("sub_id", -1).toInt()
    private val type = p.number("m_type", 132).toInt()
    private val numbers = p.text("address").orEmpty().split('~').filter { it.isNotBlank() }
    private val texts = ArrayList<String>().apply { p.text("sub")?.takeIf { it.isNotEmpty() }?.let(::add) }
    private val people = ArrayList<Pair<String, Int>>()
    private val files = ArrayList<BPart>()

    fun part(p: XmlPullParser, spool: File) {
        val mime = p.text("ct") ?: return
        if (mime == "application/smil") return
        if (mime == "text/plain") {
            p.text("text")?.takeIf { it.isNotEmpty() }?.let(texts::add)
            return
        }
        val data = p.text("data") ?: return
        if (files.size >= MAX_PARTS || data.length > MAX_PART * 4 / 3 + 4) throw BadFile()
        val file = File(spool, "xml${files.size}")
        file.writeBytes(java.util.Base64.getMimeDecoder().decode(data))
        files += BPart(mime, p.text("cl") ?: p.text("name"), file)
    }

    fun addr(p: XmlPullParser) {
        val address = p.text("address") ?: return
        if (address == "insert-address-token" || people.size >= MAX_PARTS) return
        people += address to p.number("type", TO.toLong()).toInt()
    }

    fun message(): BMsg? {
        // Delivery and read reports, and drafts, are not messages.
        if (box == 3 || type !in listOf(128, 130, 132)) return null
        val incoming = box == 1
        val known = people.ifEmpty {
            numbers.mapIndexed { i, n -> n to if (incoming && i == 0) FROM else TO }
        }
        val address = (if (incoming) known.firstOrNull { it.second == FROM } else known.firstOrNull { it.second != FROM })
            ?.first ?: numbers.firstOrNull() ?: return null
        return BMsg(
            mms = true, address = address, body = texts.joinToString("\n"), dateMs = date, sentMs = sent, box = box,
            read = read, subId = subId, slot = 0, people = known, parts = files,
        )
    }

    fun clear() = files.forEach { it.file.delete() }
}
