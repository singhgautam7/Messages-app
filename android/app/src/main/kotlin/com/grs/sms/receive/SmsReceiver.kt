package com.grs.sms.receive

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.SystemClock
import android.provider.Telephony.Sms
import android.telephony.SubscriptionManager
import android.util.Log
import com.grs.sms.BuildConfig
import com.grs.sms.notify.Notifier
import com.grs.sms.store.IncomingSms
import com.grs.sms.store.SmsStore
import kotlin.concurrent.thread

/** A text for the default SMS app. Runs without Flutter. Android keeps it on the main thread, so work moves off it. */
class SmsReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Sms.Intents.SMS_DELIVER_ACTION) return
        val started = SystemClock.elapsedRealtime()
        val message = read(intent) ?: return
        val app = context.applicationContext
        val pending = goAsync()
        thread(name = "receive") {
            try {
                // Stored first. Announced even when storing fails, so the person still sees it.
                val saved = runCatching { SmsStore(app).insertReceived(message) }.getOrNull() != null
                Notifier(app).plain(message)
                if (BuildConfig.DEBUG) Log.d(TAG, "saved=$saved ms=${SystemClock.elapsedRealtime() - started}")
            } finally {
                pending.finish()
            }
        }
    }

    private fun read(intent: Intent): IncomingSms? {
        val parts = Sms.Intents.getMessagesFromIntent(intent)?.filterNotNull().orEmpty()
        val first = parts.firstOrNull() ?: return null
        return IncomingSms(
            address = first.originatingAddress ?: "",
            body = parts.joinToString("") { it.messageBody ?: "" },
            sentAt = first.timestampMillis,
            receivedAt = System.currentTimeMillis(),
            subId = intent.getIntExtra(SubscriptionManager.EXTRA_SUBSCRIPTION_INDEX, SubscriptionManager.INVALID_SUBSCRIPTION_ID),
        )
    }

    private companion object {
        const val TAG = "MsgReceive"
    }
}
