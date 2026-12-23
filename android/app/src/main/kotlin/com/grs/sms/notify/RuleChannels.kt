package com.grs.sms.notify

import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Context
import android.media.AudioAttributes
import android.net.Uri
import android.provider.Settings
import com.grs.sms.R
import com.grs.sms.rules.Outcome
import com.grs.sms.rules.Style

/**
 * A rule with its own sound, vibration, or Loud or Silent has its own channel. Android fixes a channel's sound once it
 * is made, so the id says what is in it: a change makes a new channel and the old one is deleted.
 */
object RuleChannels {
    const val FULL_SCREEN = "fullscreen"

    /** Null: the message kind's own channel. */
    fun id(o: Outcome): String? {
        val plain = o.sound == null && o.vibrate
        return when {
            o.style == Style.NONE || (plain && o.style == Style.NORMAL) -> null
            plain && o.style == Style.FULL_SCREEN -> FULL_SCREEN
            else -> "rule:${o.ruleId}:${"${o.style}|${o.sound}|${o.vibrate}".hashCode()}"
        }
    }

    /** [name] is only used when the channel is made, or renamed by a save. */
    fun ensure(context: Context, o: Outcome, name: String?): String? {
        val id = id(o) ?: return null
        if (id == FULL_SCREEN) return id
        val manager = context.getSystemService(NotificationManager::class.java)
        if (name == null && manager.getNotificationChannel(id) != null) return id
        val importance = if (o.style == Style.SILENT) NotificationManager.IMPORTANCE_LOW else NotificationManager.IMPORTANCE_HIGH
        val label = context.getString(R.string.channel_rule, name ?: o.ruleId.toString())
        manager.createNotificationChannel(
            NotificationChannel(id, label, importance).apply {
                if (o.style != Style.SILENT) {
                    // "" is the picker's "Silent".
                    val sound = when (o.sound) {
                        null -> Settings.System.DEFAULT_NOTIFICATION_URI
                        "" -> null
                        else -> Uri.parse(o.sound)
                    }
                    setSound(sound, AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_NOTIFICATION).build())
                    enableVibration(o.vibrate)
                }
            },
        )
        return id
    }

    /** Deletes a rule's channels, all but [keep]. */
    fun remove(context: Context, ruleId: Long, keep: String? = null) {
        val manager = context.getSystemService(NotificationManager::class.java)
        manager.notificationChannels.map { it.id }.filter { it.startsWith("rule:$ruleId:") && it != keep }
            .forEach(manager::deleteNotificationChannel)
    }
}
