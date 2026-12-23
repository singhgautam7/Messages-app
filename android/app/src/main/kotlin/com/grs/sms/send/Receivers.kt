package com.grs.sms.send

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.telephony.SmsMessage
import com.grs.sms.Graph
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch

/** `sms-part://message/part/attempt`, as [Sender] made it. */
internal class PartRef(val messageId: Long, val part: Int, val attempt: Long) {
    companion object {
        fun of(uri: Uri?): PartRef? {
            val path = uri?.pathSegments ?: return null
            return PartRef(
                uri.host?.toLongOrNull() ?: return null,
                path.getOrNull(0)?.toIntOrNull() ?: return null,
                path.getOrNull(1)?.toLongOrNull() ?: return null,
            )
        }
    }
}

private fun BroadcastReceiver.async(block: suspend () -> Unit) {
    val pending = goAsync()
    Graph.scope.launch(Dispatchers.IO) {
        try {
            block()
        } catch (e: Exception) {
            // The row stays SENDING and becomes "not confirmed". Nothing to log: it could carry content.
        } finally {
            pending?.finish()
        }
    }
}

class SentReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val ref = PartRef.of(intent.data) ?: return
        val code = resultCode
        async { Graph.sender.sent(ref.messageId, ref.part, ref.attempt, code) }
    }
}

class DeliveredReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val ref = PartRef.of(intent.data) ?: return
        val arrived = arrived(intent) ?: return
        async { Graph.sender.delivered(ref.messageId, ref.part, arrived) }
    }

    /** Null while the network is still trying, or without a report to read. */
    private fun arrived(intent: Intent): Boolean? {
        val pdu = intent.getByteArrayExtra("pdu") ?: return null
        val format = intent.getStringExtra("format")
        val status = runCatching { SmsMessage.createFromPdu(pdu, format)?.status }.getOrNull() ?: return null
        // 3GPP TP-Status: under 0x20 delivered, under 0x40 still trying. 3GPP2 keeps an error class on top.
        return if (format == "3gpp2") {
            when (status ushr 24) { 0 -> true; 3 -> false; else -> null }
        } else {
            when { status < 0x20 -> true; status < 0x40 -> null; else -> false }
        }
    }
}
