package com.grs.sms.mms

import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.telephony.SmsManager
import androidx.core.content.FileProvider
import com.grs.sms.Graph
import com.grs.sms.mms.pdu.CharacterSets
import com.grs.sms.mms.pdu.EncodedStringValue
import com.grs.sms.mms.pdu.PduBody
import com.grs.sms.mms.pdu.PduComposer
import com.grs.sms.mms.pdu.PduPart
import com.grs.sms.mms.pdu.SendReq
import com.grs.sms.send.MMS_DATA_OFF
import com.grs.sms.send.MMS_FAILED
import com.grs.sms.send.MMS_NOT_ALLOWED
import com.grs.sms.send.MMS_NOT_READY
import com.grs.sms.send.MMS_NO_NETWORK
import com.grs.sms.send.MMS_SIM
import com.grs.sms.send.NOT_CONFIRMED
import com.grs.sms.store.SmsStore
import com.grs.sms.system.Sims
import java.io.File
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch

/** What a carrier allows. [maxBytes] is for the whole PDU. */
class MmsLimits(val maxBytes: Int, val allowed: Boolean, val maxWidth: Int, val maxHeight: Int)

/** Picture messages going out. Only [com.grs.sms.send.Sender] decides when; this composes and hands over. */
object MmsSender {
    /** What carriers accept when they say nothing. */
    private const val DEFAULT_MAX = 300 * 1024

    fun limits(sims: Sims, subId: Int): MmsLimits {
        val config = runCatching { sims.smsManager(subId).carrierConfigValues }.getOrNull()
        fun int(key: String, default: Int) = config?.getInt(key, default)?.takeIf { it > 0 } ?: default
        return MmsLimits(
            maxBytes = int(SmsManager.MMS_CONFIG_MAX_MESSAGE_SIZE, DEFAULT_MAX),
            allowed = config?.getBoolean(SmsManager.MMS_CONFIG_MMS_ENABLED, true) ?: true,
            maxWidth = int(SmsManager.MMS_CONFIG_MAX_IMAGE_WIDTH, 2048),
            maxHeight = int(SmsManager.MMS_CONFIG_MAX_IMAGE_HEIGHT, 2048),
        )
    }

    fun compose(context: Context, to: List<String>, parts: List<Pdu.Part>, nowMs: Long): ByteArray {
        val body = PduBody()
        parts.forEachIndexed { i, part ->
            val name = (part.name ?: "part$i").toByteArray()
            body.addPart(
                PduPart().apply {
                    contentType = part.mime.toByteArray()
                    contentLocation = name
                    contentId = "part$i".toByteArray()
                    setName(name)
                    filename = name
                    if (part.charset != null) charset = CharacterSets.UTF_8
                    data = part.bytes
                },
            )
        }
        val request = SendReq()
        to.forEach { request.addTo(EncodedStringValue(it)) }
        request.date = nowMs / 1000
        request.contentType = "application/vnd.wap.multipart.mixed".toByteArray()
        request.body = body
        return checkNotNull(PduComposer(context, request).make())
    }

    fun transmit(context: Context, store: SmsStore, sims: Sims, subId: Int, id: Long, providerId: Long, attempt: Long) {
        val (to, parts) = checkNotNull(store.outgoingMms(providerId))
        check(to.isNotEmpty() && parts.isNotEmpty())
        val file = file(context, id)
        file.writeBytes(compose(context, to, parts, System.currentTimeMillis()))
        val uri = FileProvider.getUriForFile(context, "${context.packageName}.mms", file)
        val done = Intent(context, MmsResultReceiver::class.java).setData(Uri.parse("mms-send://$id/$attempt"))
        // Android fills in the HTTP status and the carrier's answer.
        val mutable = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) PendingIntent.FLAG_MUTABLE else 0
        val pending = PendingIntent.getBroadcast(context, 0, done, PendingIntent.FLAG_UPDATE_CURRENT or mutable)
        sims.smsManager(subId).sendMultimediaMessage(context, uri, null, null, pending)
    }

    fun file(context: Context, id: Long) = File(context.cacheDir, "mms").apply { mkdirs() }.resolve("$id.send")

    /**
     * `SmsManager.MMS_ERROR_*` to the error catalogue, section D. NOT_CONFIRMED where the carrier may have taken it:
     * unspecified, I/O, retry and anything unknown.
     */
    fun errorFor(resultCode: Int, httpStatus: Int): Int = when (resultCode) {
        SmsManager.MMS_ERROR_INVALID_APN, SmsManager.MMS_ERROR_UNABLE_CONNECT_MMS, 8 -> MMS_NO_NETWORK
        SmsManager.MMS_ERROR_HTTP_FAILURE -> if (httpStatus >= 400) MMS_FAILED else NOT_CONFIRMED
        SmsManager.MMS_ERROR_CONFIGURATION_ERROR -> MMS_NOT_READY
        9, 10 -> MMS_SIM
        11 -> MMS_DATA_OFF
        12 -> MMS_NOT_ALLOWED
        else -> NOT_CONFIRMED
    }
}

/** The result of a send, delivered to [MmsResultReceiver]. */
internal fun BroadcastReceiver.mmsSent(context: Context, intent: Intent) {
    val uri = intent.data ?: return
    val id = uri.host?.toLongOrNull() ?: return
    val attempt = uri.lastPathSegment?.toLongOrNull() ?: return
    val code = resultCode
    val http = intent.getIntExtra(SmsManager.EXTRA_MMS_HTTP_STATUS, 0)
    val response = intent.getByteArrayExtra(SmsManager.EXTRA_MMS_DATA)
    val pending = goAsync()
    Graph.scope.launch(Dispatchers.IO) {
        try {
            Graph.sender.mmsSent(id, attempt, code, http, response)
            MmsSender.file(context, id).delete()
        } catch (e: Exception) {
            // The row stays SENDING and becomes "not confirmed". Nothing to log: it could carry content.
        } finally {
            pending?.finish()
        }
    }
}
