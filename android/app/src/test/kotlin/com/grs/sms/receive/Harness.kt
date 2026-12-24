package com.grs.sms.receive

import android.app.Notification
import android.app.NotificationManager
import android.service.notification.StatusBarNotification
import android.provider.Telephony.Sms
import com.grs.sms.Category
import com.grs.sms.data.Arrival
import com.grs.sms.data.Fixture
import com.grs.sms.data.Kind
import com.grs.sms.data.SenderFlagEntity
import com.grs.sms.notify.Notifier
import com.grs.sms.notify.Post
import com.grs.sms.notify.copyCode
import com.grs.sms.rules.Outcome
import com.grs.sms.store.IncomingSms
import com.grs.sms.store.StoreRow
import com.grs.sms.system.Settings
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertTrue

/** The receiver over the fake store and a real index, sorter and notifier. */
class Harness {
    val f = Fixture()
    val context = f.context
    val settings = Settings(context).also { it.resetAll() }
    val notifier = Notifier(context, settings)
    private val manager = context.getSystemService(NotificationManager::class.java)

    init {
        manager.cancelAll()
        f.index.onGone = notifier::cancelRead
    }

    fun receiver(
        store: (IncomingSms) -> Long? = { f.store.insertReceived(it)?.lastPathSegment?.toLongOrNull() },
        row: (IncomingSms, Long) -> StoreRow = { m, id ->
            StoreRow(Kind.SMS, id, m.address, m.body, m.receivedAt, m.sentAt, Sms.MESSAGE_TYPE_INBOX, false, m.subId)
        },
        sort: (StoreRow) -> Arrival = { runBlocking { f.index.arrival(it) } },
        on: (Category) -> Boolean = { settings.bool("notify.${it.name.lowercase()}") },
        notify: (Post, () -> String?) -> Unit = { post, plain -> notifier.post(post, plain) },
        index: (StoreRow) -> Unit = { runBlocking { f.index.addReceived(it) } },
        plainAfterMs: Long = 5_000,
        giveUpMs: Long = 8_000,
        rule: (IncomingSms, Arrival) -> Outcome? = { _, _ -> null },
        muted: (StoreRow, Arrival) -> Boolean = { _, _ -> false },
        copy: (String) -> Unit = { copyCode(context, it) },
    ) = Receiver(
        context, Kind.SMS, store, row, sort, on, notify, index, derive = {},
        plain = notifier::plain, withdraw = notifier::withdraw, now = { f.clock },
        plainAfterMs = plainAfterMs, giveUpMs = giveUpMs, rule = rule, enrich = {}, muted = muted,
        autoCopy = { settings.bool("otp.autoCopy") }, copy = copy,
    )

    fun sms(address: String, body: String, at: Long = f.clock) = IncomingSms(address, body, at, at, 1)

    fun Receiver.receive(m: IncomingSms) {
        val done = CountDownLatch(1)
        handle(m) { done.countDown() }
        assertTrue("finish was not called", done.await(10, TimeUnit.SECONDS))
    }

    fun block(key: String) = f.db.state().put(SenderFlagEntity(key, blocked = true, changedAt = 1))

    val shown: List<StatusBarNotification> get() = manager.activeNotifications.toList()
    val only: Notification get() = shown.single().notification
    fun text(n: Notification) = n.extras.getCharSequence(Notification.EXTRA_TEXT).toString()
    fun title(n: Notification) = n.extras.getCharSequence(Notification.EXTRA_TITLE).toString()
    val lines: List<String> get() = shown.flatMap { it.notification.extras.getStringArray("msg.texts")!!.toList() }
    fun stored(): Int = f.fake.db.rawQuery("SELECT * FROM sms", null).use { it.count }
}
