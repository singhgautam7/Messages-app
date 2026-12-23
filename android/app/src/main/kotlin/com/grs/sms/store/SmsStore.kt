package com.grs.sms.store

import android.content.ContentValues
import android.content.Context
import android.net.Uri
import android.provider.Telephony.Sms

/** One received text, all its parts joined. Never put this in a log: it has no toString on purpose. */
class IncomingSms(val address: String, val body: String, val sentAt: Long, val receivedAt: Long, val subId: Int) {
    override fun toString() = "IncomingSms"
}

/** Android's message store. It is the only home of message content. */
class SmsStore(private val context: Context) {
    /** Null when the store refused the row, which the caller must not treat as saved. */
    fun insertReceived(m: IncomingSms): Uri? = context.contentResolver.insert(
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
}
