package com.grs.sms.receive

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/** A picture message is waiting at the carrier. Downloading comes with Phase 2 and must land before the phone gate. */
class WapPushReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) = Unit
}
