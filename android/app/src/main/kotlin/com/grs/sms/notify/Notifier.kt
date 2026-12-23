package com.grs.sms.notify

import android.annotation.SuppressLint
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import androidx.core.app.NotificationCompat
import com.grs.sms.MainActivity
import com.grs.sms.R
import com.grs.sms.store.IncomingSms

class Notifier(private val context: Context) {
    private val manager = context.getSystemService(NotificationManager::class.java)

    /** The plain template. Every other layout falls back to this one. */
    @SuppressLint("MissingPermission") // Without the permission Android drops it and the message is still stored.
    fun plain(m: IncomingSms) {
        manager.createNotificationChannel(
            NotificationChannel(PERSONAL, "Personal", NotificationManager.IMPORTANCE_HIGH),
        )
        val open = PendingIntent.getActivity(
            context, 0, Intent(context, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE,
        )
        manager.notify(
            m.address.hashCode(),
            NotificationCompat.Builder(context, PERSONAL)
                .setSmallIcon(R.drawable.ic_stat_messages)
                .setContentTitle(m.address)
                .setContentText(m.body)
                .setStyle(NotificationCompat.BigTextStyle().bigText(m.body))
                .setVisibility(NotificationCompat.VISIBILITY_PRIVATE)
                .setContentIntent(open)
                .setAutoCancel(true)
                .build(),
        )
    }

    private companion object {
        const val PERSONAL = "personal"
    }
}
