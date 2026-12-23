package com.grs.sms.early

import android.app.NotificationChannel
import android.app.NotificationManager
import android.widget.RemoteViews
import androidx.core.app.NotificationCompat
import androidx.test.platform.app.InstrumentationRegistry
import com.grs.sms.R as AppR
import com.grs.sms.test.R
import org.junit.Test

/** Early test 4: posts long texts three ways, to be looked at in screenshots. It asserts nothing about height. */
class NotificationHeightTest {
    @Test
    fun postLongTexts() {
        val inst = InstrumentationRegistry.getInstrumentation()
        val app = inst.targetContext
        val nm = app.getSystemService(NotificationManager::class.java)
        nm.createNotificationChannel(NotificationChannel("early", "Early", NotificationManager.IMPORTANCE_DEFAULT))
        // 320 characters, the length of a two-part bank text.
        val text = (1..32).joinToString("") { "word%02d abc".format(it) }
        fun base() = NotificationCompat.Builder(app, "early").setSmallIcon(AppR.drawable.ic_stat_messages)
            .setContentTitle("Title").setContentText(text)
        val custom = RemoteViews(inst.context.packageName, R.layout.early_big).apply { setTextViewText(R.id.ruler, text) }
        val kind = InstrumentationRegistry.getArguments().getString("kind")
        nm.cancelAll()
        val n = when (kind) {
            "decorated" -> base().setStyle(NotificationCompat.DecoratedCustomViewStyle())
                .setCustomContentView(custom).setCustomBigContentView(custom).addAction(0, "Copy code", null).addAction(0, "Delete", null)
            "bare" -> base().setCustomContentView(custom).setCustomBigContentView(custom)
            else -> base().setStyle(NotificationCompat.BigTextStyle().bigText(text)).addAction(0, "Copy code", null)
        }
        nm.notify(4, n.build())
        Thread.sleep(300)
        check(nm.activeNotifications.any { it.id == 4 }) { "not posted" }
    }
}
