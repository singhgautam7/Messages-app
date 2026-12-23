package com.grs.sms.receive

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.provider.Telephony.Sms
import android.telephony.SubscriptionManager
import com.grs.sms.Graph
import com.grs.sms.store.IncomingSms

/** A text for the default SMS app. Runs without Flutter. [Receiver] does the work off the main thread. */
class SmsReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Sms.Intents.SMS_DELIVER_ACTION) return
        val message = read(intent) ?: return
        val pending = goAsync()
        Graph.receiver.handle(message) { pending.finish() }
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
}
