package com.grs.sms.send

import android.app.Service
import android.content.Intent
import android.os.IBinder

/** "Reply with message" from an incoming call. Sending comes with Phase 2. */
class RespondService : Service() {
    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        stopSelf(startId)
        return START_NOT_STICKY
    }
}
