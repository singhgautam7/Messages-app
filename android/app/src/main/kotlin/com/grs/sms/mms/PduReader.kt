package com.grs.sms.mms

import com.grs.sms.mms.pdu.CharacterSets
import com.grs.sms.mms.pdu.DeliveryInd
import com.grs.sms.mms.pdu.EncodedStringValue
import com.grs.sms.mms.pdu.NotificationInd
import com.grs.sms.mms.pdu.PduParser
import com.grs.sms.mms.pdu.PduPart
import com.grs.sms.mms.pdu.ReadOrigInd
import com.grs.sms.mms.pdu.ReadRecInd
import com.grs.sms.mms.pdu.RetrieveConf
import com.grs.sms.mms.pdu.SendConf

/** A parsed MMS PDU. Times are epoch milliseconds, 0 when not given. None of these prints its content. */
sealed class Pdu {
    final override fun toString(): String = javaClass.simpleName

    class Notification(
        val contentLocation: String,
        val transactionId: String,
        val from: String?,
        val size: Long,
        val expiryMs: Long,
        val subject: String?,
    ) : Pdu()

    class Retrieved(
        val from: String?,
        val to: List<String>,
        val cc: List<String>,
        val dateMs: Long,
        val subject: String?,
        val transactionId: String?,
        val messageId: String?,
        /** 0 when not given. 0x80 is OK, anything else is the carrier's error. */
        val status: Int,
        val parts: List<Part>,
    ) : Pdu()

    class Part(val mime: String, val name: String?, val charset: String?, val bytes: ByteArray) {
        override fun toString() = "Part"
    }

    class SendResult(val status: Int, val transactionId: String?, val messageId: String?) : Pdu()
    class DeliveryReport(val messageId: String, val status: Int, val to: List<String>, val dateMs: Long) : Pdu()
    class ReadReport(val messageId: String, val from: String?, val status: Int, val dateMs: Long) : Pdu()
}

/** The only way into the copied parser. Its input comes from the network: nothing gets out but null. */
object PduReader {
    const val MAX_BYTES = 5 * 1024 * 1024
    const val MAX_PARTS = 100
    const val MAX_RECIPIENTS = 100

    @Synchronized // PduParser keeps state in static fields.
    fun parse(bytes: ByteArray): Pdu? {
        if (bytes.isEmpty() || bytes.size > MAX_BYTES) return null
        return try {
            read(bytes)
        } catch (e: Throwable) { // StackOverflowError and OutOfMemoryError too.
            null
        }
    }

    private fun read(bytes: ByteArray): Pdu? = when (val pdu = PduParser(bytes, true).parse()) {
        is NotificationInd -> pdu.contentLocation?.let(::ascii)
            ?.takeIf { it.startsWith("http://", true) || it.startsWith("https://", true) }
            ?.let {
                Pdu.Notification(
                    it, ascii(pdu.transactionId), address(pdu.from), pdu.messageSize, millis(pdu.expiry), text(pdu.subject),
                )
            }
        is RetrieveConf -> {
            val to = addresses(pdu.to)
            val cc = addresses(pdu.cc)
            val body = pdu.body
            if (to.size + cc.size > MAX_RECIPIENTS || body.partsNum > MAX_PARTS) null
            else Pdu.Retrieved(
                address(pdu.from), to, cc, millis(pdu.date), text(pdu.subject), pdu.transactionId?.let(::ascii),
                pdu.messageId?.let(::ascii), pdu.retrieveStatus, List(body.partsNum) { part(body.getPart(it)) },
            )
        }
        is SendConf -> Pdu.SendResult(pdu.responseStatus, pdu.transactionId?.let(::ascii), pdu.messageId?.let(::ascii))
        is DeliveryInd -> addresses(pdu.to).takeIf { it.size <= MAX_RECIPIENTS }
            ?.let { Pdu.DeliveryReport(ascii(pdu.messageId), pdu.status, it, millis(pdu.date)) }
        is ReadOrigInd -> Pdu.ReadReport(ascii(pdu.messageId), address(pdu.from), pdu.readStatus, millis(pdu.date))
        is ReadRecInd -> Pdu.ReadReport(ascii(pdu.messageId), address(pdu.from), pdu.readStatus, millis(pdu.date))
        else -> null
    }

    private fun part(p: PduPart) = Pdu.Part(
        mime = ascii(p.contentType),
        name = (p.name ?: p.filename ?: p.contentLocation)?.let { String(it, Charsets.UTF_8) },
        charset = p.charset.takeIf { it != 0 }?.let { runCatching { CharacterSets.getMimeName(it) }.getOrNull() },
        bytes = p.data ?: ByteArray(0),
    )

    /** Ids and URLs: one byte, one char, so they can be written back as they came. */
    private fun ascii(bytes: ByteArray) = String(bytes, Charsets.ISO_8859_1)

    private fun millis(seconds: Long) = if (seconds in 1..Long.MAX_VALUE / 1000) seconds * 1000 else 0

    private fun text(value: EncodedStringValue?): String? = value?.string?.ifEmpty { null }

    private fun address(value: EncodedStringValue?): String? = text(value)?.substringBefore("/TYPE=")?.ifEmpty { null }

    private fun addresses(values: Array<EncodedStringValue>?): List<String> = values?.mapNotNull(::address).orEmpty()
}
