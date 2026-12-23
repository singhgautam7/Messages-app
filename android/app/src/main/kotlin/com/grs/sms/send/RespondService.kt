package com.grs.sms.send

import android.Manifest
import android.app.Service
import android.content.Intent
import android.content.pm.PackageManager
import android.os.IBinder
import android.telephony.TelephonyManager
import com.grs.sms.Graph
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch

/** "Reply with message" from an incoming call. Only the phone app can start it: the manifest asks its permission. */
class RespondService : Service() {
    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val request = parse(intent)
        if (request == null || checkSelfPermission(Manifest.permission.SEND_SMS) != PackageManager.PERMISSION_GRANTED) {
            stopSelf(startId)
            return START_NOT_STICKY
        }
        Graph.scope.launch(Dispatchers.IO) {
            try {
                // Each person gets their own text.
                for (address in request.addresses) Graph.sender.reply(Graph.index.chatFor(listOf(address)), request.text)
            } catch (e: Exception) {
                // Nothing to log: it could carry a number.
            } finally {
                stopSelf(startId)
            }
        }
        return START_NOT_STICKY
    }

    internal class Request(val addresses: List<String>, val text: String)

    internal companion object {
        private val SCHEMES = setOf("sms", "smsto", "mms", "mmsto")

        fun parse(intent: Intent?): Request? = runCatching {
            if (intent?.action != TelephonyManager.ACTION_RESPOND_VIA_MESSAGE) return null
            val uri = intent.data?.takeIf { it.scheme?.lowercase() in SCHEMES } ?: return null
            val addresses = uri.schemeSpecificPart.substringBefore('?').split(',', ';')
                .map { it.trim() }
                .filter { a -> a.any(Char::isDigit) && a.all { it.isDigit() || it in "+*# -()." } }
            val text = intent.getCharSequenceExtra(Intent.EXTRA_TEXT)?.toString()
            if (addresses.isEmpty() || text.isNullOrBlank()) null else Request(addresses, text)
        }.getOrNull()
    }
}
