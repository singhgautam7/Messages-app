package com.grs.sms.receive

import kotlinx.coroutines.runBlocking
import com.grs.sms.parcels.ParcelOverrideEntity
import com.grs.sms.parcels.ParcelLines
import com.grs.sms.parcels.ParcelRules
import com.grs.sms.parcels.Parcels
import com.grs.sms.data.DerivedRow
import com.grs.sms.data.Derived
import com.grs.sms.data.Deriver
import android.app.Notification
import com.grs.sms.data.Kind
import com.grs.sms.rules.Outcome
import com.grs.sms.rules.Style
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicInteger
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class ReceiverTest {
    private val h = Harness()
    private val stuck = CountDownLatch(1)

    private fun hang(): Nothing {
        stuck.await(20, TimeUnit.SECONDS)
        error("released")
    }

    /** Waits for the threads let go: a late one would post into the next test's notifications. */
    @After fun release() {
        stuck.countDown()
        Thread.getAllStackTraces().keys.filter { it.name.startsWith("receive") }.forEach { it.join(10_000) }
    }

    private fun Harness.check(receiver: Receiver, stored: Int = 1) = with(receiver) {
        h.notifier.cancelRead(emptyList())
        receive(sms("+919800000001", "see you"))
        assertEquals("see you", text(only))
        assertEquals(stored, this@check.stored())
    }

    @Test fun normalMessageIsStoredAnnouncedAndIndexed() {
        h.check(h.receiver())
        assertEquals(1, h.f.db.messages().count())
        assertEquals(Notification.FLAG_AUTO_CANCEL, h.only.flags and Notification.FLAG_AUTO_CANCEL)
        assertTrue(h.shown.single().tag.startsWith("chat:"))
    }

    @Test fun storeThrows() = h.check(h.receiver(store = { error("x") }), stored = 0)
    @Test fun storeRefuses() {
        h.check(h.receiver(store = { null }), stored = 0)
        assertEquals("Couldn't save a message. Free up space.", h.only.extras.getCharSequence(Notification.EXTRA_SUB_TEXT).toString())
    }
    @Test fun rowThrows() = h.check(h.receiver(row = { _, _ -> error("x") }))
    @Test fun sortThrows() = h.check(h.receiver(sort = { error("x") }))
    @Test fun lookupFails() {
        h.block("+919800000001")
        h.f.db.openHelper.writableDatabase.execSQL("DROP TABLE sender_flag")
        h.check(h.receiver())
    }
    @Test fun switchReadFails() = h.check(h.receiver(on = { error("x") }))
    @Test fun layoutThrows() = h.check(h.receiver(notify = { _, _ -> error("x") }))
    @Test fun layoutThrowsAfterAskingForThePlainOne() = h.check(h.receiver(notify = { _, plain -> plain(); error("x") }))
    @Test fun indexThrows() = h.check(h.receiver(index = { error("x") }))

    @Test fun storeHangs() = h.check(h.receiver(store = { hang() }, plainAfterMs = 50, giveUpMs = 400), stored = 0)
    @Test fun rowHangs() = h.check(h.receiver(row = { _, _ -> hang() }, plainAfterMs = 50, giveUpMs = 400))
    @Test fun sortHangs() = h.check(h.receiver(sort = { hang() }, plainAfterMs = 50, giveUpMs = 400))
    @Test fun layoutHangs() = h.check(h.receiver(notify = { _, _ -> hang() }, plainAfterMs = 50, giveUpMs = 400))
    @Test fun indexHangs() = h.check(h.receiver(index = { hang() }, plainAfterMs = 50, giveUpMs = 400))

    private fun slow(body: String, sender: String): Notification {
        val receiver = h.receiver(store = { Thread.sleep(300); h.f.store.insertReceived(it)!!.lastPathSegment!!.toLong() }, plainAfterMs = 30)
        with(h) { receiver.receive(sms(sender, body)) }
        return h.only
    }

    @Test fun laterVersionOfAPersonalMessageIsSilent() {
        val n = slow("see you", "+919800000001")
        assertTrue(h.shown.single().tag.startsWith("chat:"))
        // setSilent: only the summary would sound, and there is none.
        assertEquals(Notification.GROUP_ALERT_SUMMARY, n.groupAlertBehavior)
    }

    @Test fun laterVersionOfACodeReplacesInPlace() {
        val n = slow("123456 is your OTP", "VM-HDFCBK")
        assertTrue(h.shown.single().tag.startsWith("new:"))
        assertEquals("otp", n.channelId)
        assertTrue(n.flags and Notification.FLAG_ONLY_ALERT_ONCE != 0)
    }

    @Test fun blockedSenderIsStoredAndSilent() {
        h.block("+919800000001")
        with(h) { receiver().receive(sms("+919800000001", "see you")) }
        assertEquals(0, h.shown.size)
        assertEquals(1, h.stored())
        assertEquals(1, h.f.db.messages().count())
    }

    @Test fun blockedSenderIsShownWhenItCannotBeSaved() {
        h.block("+919800000001")
        with(h) { receiver(store = { null }).receive(sms("+919800000001", "see you")) }
        assertEquals(1, h.shown.size)
    }

    @Test fun thePlainOneIsTakenDownWhenTheAnswerIsSilence() {
        h.block("+919800000001")
        val receiver = h.receiver(store = { Thread.sleep(200); h.f.store.insertReceived(it)!!.lastPathSegment!!.toLong() }, plainAfterMs = 20)
        with(h) { receiver.receive(sms("+919800000001", "see you")) }
        assertEquals(0, h.shown.size)
    }

    @Test fun mutedChatIsQuiet() {
        with(h) {
            receiver().receive(sms("+919800000001", "one"))
            val chat = f.db.chats().all().single()
            f.db.chats().update(chat.copy(mutedUntil = -1))
            notifier.withdraw(shown.single().tag)
            receiver().receive(sms("+919800000001", "two", f.clock + 1))
            assertEquals(0, shown.size)
            f.db.chats().update(chat.copy(mutedUntil = f.clock - 1))
            receiver().receive(sms("+919800000001", "three", f.clock + 2))
            assertEquals(1, shown.size)
            assertEquals(3, stored())
        }
    }

    @Test fun aMutedParcelIsQuietUnlessARuleIsLoud() {
        with(h) {
            receiver(muted = { _, _ -> true }).receive(sms("VM-SWFTEX", "Your parcel is out for delivery"))
            assertEquals(0, shown.size)
            receiver(muted = { _, _ -> error("x") }).receive(sms("VM-SWFTEX", "Your parcel has arrived", f.clock + 1))
            assertEquals(1, shown.size)
            notifier.withdraw(shown.single().tag)
            val loud = Outcome(1, Style.LOUD, null, false, null)
            receiver(muted = { _, _ -> true }, rule = { _, _ -> loud }).receive(sms("VM-SWFTEX", "Delivery code 1234", f.clock + 2))
            assertEquals(1, shown.size)
            notifier.withdraw(shown.single().tag)
        }
    }

    /** The real lookup, on a parcel made and muted as the app does it. */
    @Test fun nothingIsPostedForTheTextsOfAMutedParcel() {
        with(h) {
            val parcels = Parcels({ f.db }, { ParcelRules(closeAtOnce = false, foodHours = 4, ask = true, cards = "all") }, now = { f.clock })
            val real = receiver(muted = { row, arrival -> ParcelLines.muted(row, arrival, parcels) { "IN" } })
            real.receive(sms("VM-SWFTEX-S", "Your parcel with AWB SW000111222 has been shipped."))
            val derived = object : Derived {
                override fun update(rows: List<DerivedRow>) = parcels.collect(rows)
                override fun prune() = parcels.prune()
                override suspend fun settled() = parcels.recompute()
            }
            runBlocking { Deriver(f.db, { listOf(derived) }, { "IN" }).run() }
            val card = f.db.parcels().all().single()
            f.db.parcels().add(ParcelOverrideEntity(kind = ParcelOverrideEntity.MUTED, print = f.db.parcels().textsOf(card.id).single().fingerprint, atMs = f.clock))
            shown.forEach { notifier.withdraw(it.tag) }

            real.receive(sms("VM-SWFTEX-S", "Your parcel with AWB SW000111222 is out for delivery today.", f.clock + 1))
            // Its delivery code is on the OTP chip.
            real.receive(sms("VM-SWFTEX-S", "482913 is the OTP to receive your parcel AWB SW000111222. Share it only at delivery.", f.clock + 2))
            assertEquals(0, shown.size)
            assertEquals(3, stored())
            assertEquals(3, f.db.messages().count())
            // Another parcel is announced as ever.
            real.receive(sms("VM-SWFTEX-S", "Your parcel with AWB SW000999888 is out for delivery today.", f.clock + 3))
            assertEquals(1, shown.size)
        }
    }

    @Test fun kindSwitchedOff() {
        assertTrue(h.settings.set("notify.otp", false))
        with(h) {
            receiver().receive(sms("VM-HDFCBK", "123456 is your OTP"))
            assertEquals(0, shown.size)
            assertEquals(1, stored())
        }
    }

    @Test fun twoFromOnePersonAreOneNotification() {
        with(h) {
            receiver().receive(sms("+919800000001", "one"))
            receiver().receive(sms("+919800000001", "two", f.clock + 1))
            assertEquals(1, shown.size)
            assertEquals(listOf("one", "two"), lines)
        }
    }

    @Test fun theSameTextTwiceIsTwoMessages() {
        with(h) {
            receiver().receive(sms("+919800000001", "same"))
            receiver().receive(sms("+919800000001", "same", f.clock + 1))
            assertEquals(listOf("same", "same"), lines)
            assertEquals(2, f.db.messages().count())
        }
    }

    @Test fun emptyBodyAndNoSender() {
        with(h) {
            receiver().receive(sms("+919800000001", ""))
            receiver().receive(sms("", "who is this", f.clock + 1))
            assertEquals(2, shown.size)
            assertEquals(2, stored())
        }
    }

    @Test fun fiftyAtOnce() {
        val receiver = h.receiver()
        val done = CountDownLatch(50)
        val finished = AtomicInteger()
        repeat(50) { receiver.handle(h.sms("+91980000000${it % 5}", "message $it", h.f.clock + it)) { finished.incrementAndGet(); done.countDown() } }
        assertTrue(done.await(30, TimeUnit.SECONDS))
        assertEquals(50, finished.get())
        assertEquals(50, h.stored())
        assertEquals(50, h.f.db.messages().count())
        assertEquals((0 until 50).map { "message $it" }.toSet(), h.lines.toSet())
        assertEquals(5, h.shown.size)
    }

    @Test fun readingAndDeletingTakeMessagesDown() {
        with(h) {
            receiver().receive(sms("+919800000001", "one"))
            receiver().receive(sms("+919800000001", "two", f.clock + 1))
            val ids = f.db.messages().lights(Kind.SMS).sortedBy { it.dateMs }.map { it.id }
            kotlinx.coroutines.runBlocking { f.index.setRead(listOf(ids[0]), true) }
            assertEquals(listOf("two"), lines)
            kotlinx.coroutines.runBlocking { f.index.remove(listOf(ids[1])) }
            assertEquals(0, shown.size)
        }
    }
}
