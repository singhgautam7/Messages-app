package com.grs.sms.notify

import org.robolectric.Shadows.shadowOf
import android.app.Notification
import android.content.ClipboardManager
import android.widget.FrameLayout
import android.widget.TextView
import com.grs.sms.R
import com.grs.sms.Category
import com.grs.sms.data.Kind
import com.grs.sms.receive.Harness
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class NotifierTest {
    private val h = Harness()
    private val body = "482913 is your OTP for Rs.1,299.00 at BlueKart, a/c XX4821. ID AB12CD34"

    private fun words(n: Notification) = listOf(Notification.EXTRA_TITLE, Notification.EXTRA_TEXT, Notification.EXTRA_BIG_TEXT)
        .joinToString(" ") { n.extras.getCharSequence(it)?.toString().orEmpty() }

    private fun posted(plain: Boolean): Notification {
        if (plain) {
            h.notifier.plain(h.sms("VM-HDFCBK", body), Category.OTP)
        } else {
            h.notifier.post(Post(Category.OTP, "VM-HDFCBK", "VM-HDFCBK", body, 1, ref = 2, isOtp = true))
        }
        return h.only.also { h.notifier.withdraw(h.shown.single().tag) }
    }

    @Test fun theLockScreenHoldsNoCodeOrAmount() {
        for (mode in listOf("full", "sender", "nothing")) {
            for (plain in listOf(true, false)) {
                h.settings.set("notify.lockScreen", mode)
                h.settings.set("notify.lockCode", false)
                val n = posted(plain)
                assertEquals(Notification.VISIBILITY_PRIVATE, n.visibility)
                val shown = words(n.publicVersion)
                for (secret in listOf("482913", "1,299", "4821", "AB12CD34")) assertFalse("$mode $secret", secret in shown)
                h.settings.set("notify.lockCode", true)
                val withCode = words(posted(plain).publicVersion)
                assertEquals(mode != "nothing", "482913" in withCode)
                assertFalse("1,299" in withCode || "4821" in withCode)
            }
        }
    }

    @Test fun aCodeThatCameFromAContactIsHiddenToo() {
        h.settings.set("notify.lockScreen", "full")
        h.notifier.post(Post(Category.PERSONAL, "Asha", "+919800000001", "your OTP 482913", 1, ref = 2, chatId = 3, isOtp = true))
        assertFalse("482913" in words(h.only.publicVersion))
    }

    @Test fun silentOnlyAfterDontAllow() {
        val name = android.Manifest.permission.POST_NOTIFICATIONS
        com.grs.sms.system.Consent.set(h.context, name, declined = true)
        h.notifier.plain(h.sms("VM-HDFCBK", body), Category.OTP)
        h.notifier.post(Post(Category.PERSONAL, "Asha", "+919800000001", "hi", 1, ref = 4, chatId = 3))
        assertEquals(0, h.shown.size)
        com.grs.sms.system.Consent.set(h.context, name, declined = false)
        h.notifier.plain(h.sms("VM-HDFCBK", body), Category.OTP)
        assertEquals(1, h.shown.size)
    }

    @Test fun buttonsAndChannels() {
        h.notifier.post(Post(Category.OTP, "VM-HDFCBK", "VM-HDFCBK", body, 1, ref = 2, chatId = 3, isOtp = true))
        assertEquals(listOf("Copy code", "Mark as read", "Delete"), titles())
        assertTrue(h.only.actions[0].isAuthenticationRequired)
        h.notifier.withdraw(h.shown.single().tag)
        h.notifier.post(Post(Category.PERSONAL, "Asha", "+919800000001", "hi", 1, ref = 4, chatId = 3))
        assertEquals(listOf("Reply", "Mark as read", "Delete"), titles())
        h.notifier.withdraw(h.shown.single().tag)
        h.notifier.post(Post(Category.PROMOTIONAL, "VM-SHOPPY", "VM-SHOPPY", "sale", 1, ref = 6, chatId = 4))
        h.notifier.post(Post(Category.PROMOTIONAL, "VM-SHOPPY", "VM-SHOPPY", "more", 2, ref = 8, chatId = 4))
        assertEquals("promotional", h.only.channelId)
        assertEquals("2 offers from VM-SHOPPY", h.text(h.only))
    }

    private fun titles() = h.only.actions.map { it.title.toString() }

    @Test fun buttonsFollowTheUsersOrderAndNeverMoreThanThree() {
        fun posted(p: Post): List<String> {
            h.notifier.post(p)
            return titles().also { h.notifier.withdraw(h.shown.single().tag) }
        }
        val otp = Post(Category.PERSONAL, "Asha", "+919800000001", "your OTP is 482913", 1, ref = 4, chatId = 3, isOtp = true)
        assertEquals(listOf("Copy code", "Reply", "Mark as read"), posted(otp))
        val scam = Post(Category.OTHERS, "+919800000009", "+919800000009", "Pay at http://x.example", 1, ref = 2, scam = true)
        assertEquals(listOf("Mark as read", "Delete", "Block"), posted(scam))
        assertTrue(h.settings.set("notify.buttons", listOf("block", "delete", "-read", "reply", "copy", "details", "delivered")))
        assertEquals(listOf("Delete", "Reply", "Copy code"), posted(otp))
        assertEquals(listOf("Block", "Delete"), posted(scam))
    }

    private fun bin() = com.grs.sms.library.Library(
        h.context, h.f.db, h.f.index, h.f.store, h.f.contacts, setting = { 30 }, flag = { false }, now = { h.f.clock },
    )

    private fun deleter(refuse: Boolean = false): Actions {
        val library = bin()
        return Actions(
            h.context, h.f.store, h.f.db, h.f.index, h.notifier,
            bin = { ids, batch -> if (refuse) com.grs.sms.channel.Result(false) else library.deleteForUndo(ids, batch) },
            unbin = library::undoForNotification, enrich = {},
        ) { _, _ -> true }
    }

    private fun twoMessages() {
        h.f.clock = 1_700_000_000_000
        with(h) { receiver().receive(sms("+919800000001", "one")) }
        h.f.clock += 1000
        with(h) { receiver().receive(sms("+919800000001", "two")) }
        // Past what the notifier remembers, and Android's limit on fast updates.
        Thread.sleep(2100)
    }

    private fun batch() = h.only.extras.getLong("msg.batch")

    @Test fun deleteThenUndoInTheSamePlace() = runBlocking {
        twoMessages()
        val tag = h.shown.single().tag
        val before = h.notifier.refs(tag)
        // So that the restored ones can't get the same ids again.
        h.f.fake.sms("VM-OTHER", "x", h.f.clock)
        val actions = deleter()
        actions.delete(tag)
        assertEquals("2 messages deleted", h.title(h.only))
        assertEquals(listOf("Undo"), titles())
        assertEquals(tag, h.shown.single().tag)
        assertEquals(1, h.stored())
        val shown = words(h.only) + h.only.extras.keySet().joinToString { "${h.only.extras.get(it)}" }
        for (secret in listOf("+919800000001", "one", "two")) assertFalse(secret, Regex("\\b${Regex.escape(secret)}(?!\\w)").containsMatchIn(shown))

        actions.undo(tag, batch())
        assertEquals(listOf("one", "two"), h.lines)
        assertEquals(3, h.stored())
        assertTrue(h.f.db.messages().lights(Kind.SMS).none { it.read })
        val after = h.notifier.refs(h.shown.single().tag)
        assertTrue(after.size == 2 && after.none { it in before })
        actions.markRead(h.shown.single().tag)
        assertTrue(h.f.db.messages().lights(Kind.SMS).all { it.read })
        assertEquals(0, h.shown.size)
    }

    @Test fun aNewMessageWhileUndoIsUpStays() = runBlocking {
        twoMessages()
        val tag = h.shown.single().tag
        val actions = deleter()
        actions.delete(tag)
        val batch = batch()
        h.f.clock += 1000
        with(h) { receiver().receive(sms("+919800000001", "three")) }
        // Undo makes room for it, and still works from where it went.
        assertEquals(setOf(tag, "undo:$batch"), h.shown.map { it.tag }.toSet())
        assertEquals(batch, h.shown.single { it.tag != tag }.notification.extras.getLong("msg.batch"))
        actions.undo("undo:$batch", batch)
        assertEquals(tag, h.shown.single().tag)
        assertEquals(listOf("one", "two", "three"), h.lines)
        assertEquals(3, h.stored())
    }

    @Test fun aRefusedDeletePutsTheNotificationBack() = runBlocking {
        twoMessages()
        deleter(refuse = true).delete(h.shown.single().tag)
        assertEquals(listOf("one", "two"), h.lines)
        assertTrue(titles().none { it == "Undo" })
        assertEquals(2, h.stored())
    }

    @Test fun aDeleteThatFailsHalfWayPutsEverythingBack() = runBlocking {
        twoMessages()
        val library = bin()
        Actions(
            h.context, h.f.store, h.f.db, h.f.index, h.notifier,
            bin = { ids, batch -> library.deleteForUndo(ids.take(1), batch).copy(ok = false) },
            unbin = library::undoForNotification, enrich = {},
        ) { _, _ -> true }.delete(h.shown.single().tag)
        assertEquals(listOf("one", "two"), h.lines)
        assertTrue(titles().none { it == "Undo" })
        assertEquals(2, h.stored())
    }

    @Test fun readingWorksAfterTheProcessDied() {
        h.notifier.post(Post(Category.PERSONAL, "Asha", "+919800000001", "one", 1, ref = 2, chatId = 3))
        Thread.sleep(2100) // past what the notifier remembers
        h.notifier.post(Post(Category.PERSONAL, "Asha", "+919800000001", "two", 2, ref = 4, chatId = 3))
        assertEquals(listOf("one", "two"), h.lines)
        val fresh = Notifier(h.context, h.settings)
        fresh.cancelRead(listOf(2))
        assertEquals(listOf("two"), h.lines)
        fresh.cancelRead(listOf(4))
        assertEquals(0, h.shown.size)
    }

    private fun actions(sent: Boolean) = Actions(h.context, h.f.store, h.f.db, h.f.index, h.notifier) { _, _ -> sent }

    @Test fun aMessageArrivingDuringAReplyStaysAnnounced() = runBlocking {
        h.f.clock = 1_700_000_000_000
        with(h) { receiver().receive(sms("+919800000001", "hi")) }
        Actions(h.context, h.f.store, h.f.db, h.f.index, h.notifier) { _, _ ->
            h.f.clock += 1000
            with(h) { receiver().receive(sms("+919800000001", "one more")) }
            true
        }.reply(h.shown.single().tag, h.f.db.messages().lights(Kind.SMS).first().let { h.f.db.messages().byId(it.id)!!.chatId }, "yes")
        assertEquals(1, h.shown.size)
    }

    @Test fun theFullScreenAlertMasksAsTheLockedNotificationDoes() {
        com.grs.sms.Graph.settings.set("notify.lockScreen", "full")
        shadowOf(h.context.getSystemService(android.app.KeyguardManager::class.java)).setKeyguardLocked(true)
        val post = Post(Category.OTP, "BANK", "VM-BANK", "123456 is your OTP for Rs 500", 1, isOtp = true)
        val alert = org.robolectric.Robolectric.buildActivity(AlertActivity::class.java, AlertActivity.intent(h.context, post, "t", "Rs 500")).setup().get()
        val shown = listOf(R.id.body, R.id.amount).joinToString { alert.findViewById<android.widget.TextView>(it).text }
        assertFalse(shown, "123456" in shown || "500" in shown)
    }

    @Test fun markAsReadAndReply() = runBlocking {
        h.f.clock = 1_700_000_000_000
        with(h) { receiver().receive(sms("+919800000001", "hi")) }
        actions(true).markRead(h.shown.single().tag)
        assertEquals(0, h.shown.size)
        assertTrue(h.f.db.messages().lights(Kind.SMS).single().read)

        with(h) { receiver().receive(sms("+919800000001", "again", f.clock + 1)) }
        val chat = h.f.db.chats().all().single().id
        actions(false).reply(h.shown.single().tag, chat, "ok")
        assertEquals(listOf("again", "Not sent. ok"), h.lines)
        actions(true).reply(h.shown.single().tag, chat, "ok")
        assertEquals(0, h.shown.size)
    }

    @Test fun copiedCodesAreMarkedSensitive() {
        copyCode(h.context, "482913")
        val clip = h.context.getSystemService(ClipboardManager::class.java).primaryClip!!
        assertEquals("482913", clip.getItemAt(0).text.toString())
        assertTrue(clip.description.extras.getBoolean("android.content.extra.IS_SENSITIVE"))
    }

    @Test fun aNewCodeIsCopiedOnlyWhenAskedAndOnlyOnceItIsUp() {
        val clipboard = h.context.getSystemService(ClipboardManager::class.java)
        clipboard.clearPrimaryClip()
        val copied = mutableListOf<Pair<String, Int>>()
        val receiver = h.receiver(copy = { copied += it to h.shown.size })
        with(h) { receiver.receive(sms("VM-HDFCBK", body)) }
        assertEquals(emptyList<Pair<String, Int>>(), copied)
        h.settings.set("otp.autoCopy", true)
        with(h) { receiver.receive(sms("VM-HDFCBK", "771204 is your OTP. Do not share it.", f.clock + 1)) }
        assertEquals("771204", copied.single().first)
        assertTrue(copied.single().second > 0)
        // A failing clipboard leaves the notification alone.
        with(h) { receiver(copy = { error("no clipboard") }).receive(sms("VM-BLUEKT", "993311 is your OTP.", f.clock + 2)) }
        assertTrue(h.shown.any { "993311" in words(it.notification) })
    }

    @Test fun codeSizeScalesTheDigitsAndKeepsLargeAsDrawn() {
        fun size(value: String): Float {
            h.settings.set("otp.codeSize", value)
            val n = posted(plain = false)
            val view = n.bigContentView.apply(h.context, FrameLayout(h.context))
            return view.findViewById<TextView>(R.id.cell).textSize / h.context.resources.displayMetrics.density
        }
        assertEquals(30f, size("large"), 0.1f)
        assertEquals(24f, size("normal"), 0.1f)
        assertEquals(36f, size("xlarge"), 0.1f)
    }

    @Test fun deleteAsksForAnUnlockOnlyWhenItIsForGoodOrTheAppIsLocked() {
        fun asks() = posted(plain = false).actions.single { it.title == "Delete" }.isAuthenticationRequired
        assertFalse(asks())
        h.settings.set("cleanup.binDays", 0)
        assertTrue(asks())
        h.settings.set("cleanup.binDays", 30)
        h.settings.set("privacy.appLock", true)
        assertTrue(asks())
    }

    @Test fun aCollapsedCodeCanBeCopied() {
        fun icon(): android.view.View = posted(plain = false).contentView.apply(h.context, FrameLayout(h.context)).findViewById(R.id.copy)
        val clipboard = h.context.getSystemService(ClipboardManager::class.java)
        clipboard.clearPrimaryClip()
        val icon = icon()
        assertEquals(android.view.View.VISIBLE, icon.visibility)
        icon.performClick()
        shadowOf(android.os.Looper.getMainLooper()).idle()
        assertEquals("482913", clipboard.primaryClip!!.getItemAt(0).text.toString())
        h.settings.set("notify.buttons", listOf("-copy", "reply", "details", "delivered", "read", "delete", "block"))
        assertEquals(android.view.View.GONE, icon().visibility)
    }

    @Test fun scamWarningsOffTakesTheWordingOut() {
        fun scam(): Notification {
            h.notifier.post(Post(Category.OTHERS, "+919800000009", "+919800000009", "Pay at http://x.example", 1, ref = 2, scam = true))
            return h.only.also { h.notifier.withdraw(h.shown.single().tag) }
        }
        assertEquals("Looks like a scam", h.title(scam()))
        h.settings.set("sorting.scamWarnings", false)
        assertEquals("+919800000009", h.title(scam()))
    }

    @Test fun aFailedSendIsNotAnnouncedOverItsOwnChat() {
        OnScreen.chat = 3
        OnScreen.foreground = true
        try {
            h.notifier.failed(1, 3, "Asha", "hi", "Not sent. No signal.")
            assertEquals(0, h.shown.size)
            h.notifier.failed(2, 4, "Ravi", "hi", "Not sent. No signal.")
            OnScreen.foreground = false
            h.notifier.failed(1, 3, "Asha", "hi", "Not sent. No signal.")
            assertEquals(2, h.shown.size)
        } finally {
            OnScreen.chat = 0
            OnScreen.foreground = false
        }
    }

    @Test fun anExpandedCodeSaysUntilWhenOnlyWhenTheTextSaysHowLong() {
        fun sub(text: String): String {
            h.notifier.post(Post(Category.OTP, "VM-BLUKRT-S", "VM-BLUKRT-S", text, 0, ref = 2, isOtp = true))
            val view = h.only.bigContentView.apply(h.context, FrameLayout(h.context))
            h.notifier.withdraw(h.shown.single().tag)
            return view.findViewById<TextView>(R.id.sub).text.toString()
        }
        val time = android.text.format.DateFormat.getTimeFormat(h.context).format(java.util.Date(600_000))
        assertEquals("From VM-BLUKRT-S. Works until $time", sub("482913 is your OTP. Valid for 10 minutes."))
        assertEquals("From VM-BLUKRT-S. Works until $time", sub("482913 is your OTP, expires in 10 min."))
        assertEquals("From VM-BLUKRT-S", sub("482913 is your OTP. Do not share it."))
        assertEquals("From VM-BLUKRT-S", sub("482913 is your OTP, valid for 10 minutes. The link expires in 30 minutes."))
    }

    @Test fun theReplyBoxNamesTheSimOnlyWithTwo() {
        fun hint(sims: Int, lock: Int? = null): String {
            val notifier = Notifier(
                h.context, h.settings,
                sims = { (1..sims).map { com.grs.sms.sim.SimInfo(it, it, "SIM $it") } }, simLock = { lock }, later = { it() },
            )
            notifier.post(Post(Category.PERSONAL, "Asha", "+919800000001", "hi", 1, ref = 2, chatId = 3, subId = 2))
            return h.only.actions[0].remoteInputs.single().label.toString().also { notifier.withdraw(h.shown.single().tag) }
        }
        assertEquals("Reply", hint(1))
        assertEquals("Reply from SIM 2", hint(2))
        assertEquals("Reply from SIM 1", hint(2, lock = 1))
    }

    @Test fun promotionsAreOneLineWithNoHeading() {
        h.notifier.post(Post(Category.PROMOTIONAL, "VM-SHOPPY", "VM-SHOPPY", "sale", 1, ref = 6, chatId = 4))
        assertEquals(null, h.only.extras.getCharSequence(Notification.EXTRA_TITLE))
    }

    @Test fun aParcelsPlainTextStartsWithACapital() {
        h.notifier.parcel(1, ParcelLine(1, "Desk lamp", "Out for delivery", null, "today before 8 PM", 5, code = "7314"), silent = false)
        assertEquals("Today before 8 PM. Code 7314", h.text(h.only))
    }

    @Test fun theLockedFullScreenAlertKeepsTheBankNameOff() {
        com.grs.sms.Graph.settings.set("notify.lockScreen", "sender")
        shadowOf(h.context.getSystemService(android.app.KeyguardManager::class.java)).setKeyguardLocked(true)
        val post = Post(Category.TRANSACTIONS, "Northway Bank", "Northway Bank", "Rs 500 debited", 1)
        val alert = org.robolectric.Robolectric.buildActivity(AlertActivity::class.java, AlertActivity.intent(h.context, post, "t", "−₹500")).setup().get()
        fun text(id: Int) = alert.findViewById<TextView>(id).text.toString()
        assertEquals(listOf("Messages", "New bank message", "Unlock to see it"), listOf(R.id.sender, R.id.amount, R.id.body).map(::text))
    }
}
