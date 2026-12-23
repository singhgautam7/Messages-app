package com.grs.sms.send

import android.app.Activity
import android.provider.Settings.Global
import android.telephony.SmsManager
import com.grs.sms.data.Fixture
import com.grs.sms.data.SendState
import com.grs.sms.mms.MmsSender
import com.grs.sms.mms.Pdu
import com.grs.sms.sim.SimInfo
import com.grs.sms.system.Settings
import com.grs.sms.system.SimState
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class MmsSendTest {
    private lateinit var f: Fixture
    private lateinit var settings: Settings
    private lateinit var sender: Sender
    private val handed = mutableListOf<Long>()
    private var attempt = 0L
    private val texts = mutableListOf<String>()
    private val picture = Pdu.Part("image/jpeg", "a.jpg", null, byteArrayOf(1, 2, 3))
    private val people = listOf("+919800010000", "+919800010001")

    @Before
    fun setUp() {
        f = Fixture()
        f.fake.addSendColumns()
        settings = Settings(f.context)
        settings.resetAll()
        f.role = true
        Global.putInt(f.context.contentResolver, Global.AIRPLANE_MODE_ON, 0)
        handed.clear()
        texts.clear()
        sender = Sender(
            f.context, f.db, f.index, f.store, settings,
            held = { f.role }, activeSims = { listOf(SimInfo(1, 1, "A")) }, defaultSubId = { 1 }, simState = { SimState.READY },
            divide = { _, text -> listOf(text) },
            radio = { _, to, _, _, _ -> texts += to },
            mms = { _, id, _, a -> handed += id; attempt = a },
            scope = CoroutineScope(SupervisorJob() + Dispatchers.Unconfined), io = Dispatchers.Unconfined, now = { f.clock },
            wait = { CompletableDeferred<Unit>().await() },
        )
    }

    private fun chat(to: List<String> = people.take(1)) = runBlocking { f.index.chatFor(to) }
    private fun state(id: Long) = f.db.messages().byId(id)!!.state

    @Test
    fun oneClientIdIsHandedOverOnce() = runBlocking {
        val chat = chat()
        val first = sender.sendMms("m1", chat, "look", listOf(picture), 1)
        assertEquals(first.id, sender.sendMms("m1", chat, "look", listOf(picture), 1).id)
        assertEquals(listOf(first.id), handed)
        assertEquals(SendState.SENDING, state(first.id!!))
        val (to, parts) = f.store.outgoingMms(f.db.messages().byId(first.id!!)!!.providerId)!!
        assertEquals(people.take(1), to)
        assertEquals(listOf("text/plain", "image/jpeg"), parts.map { it.mime })
        assertEquals(listOf<Byte>(1, 2, 3), parts[1].bytes.toList())
        assertTrue(MmsSender.compose(f.context, to, parts, f.clock).isNotEmpty())
    }

    @Test
    fun anUnsureResultIsNotSentAgainAndALateSuccessCounts() = runBlocking {
        val id = sender.sendMms("m1", chat(), "", listOf(picture), 1).id!!
        sender.mmsSent(id, attempt, SmsManager.MMS_ERROR_IO_ERROR, 0, null)
        assertEquals(SendState.NOT_CONFIRMED, state(id))
        assertEquals(1, handed.size)
        sender.mmsSent(id, attempt, Activity.RESULT_OK, 0, null)
        assertEquals(SendState.SENT, state(id))
    }

    @Test
    fun aRefusalFails() = runBlocking {
        val id = sender.sendMms("m1", chat(), "", listOf(picture), 1).id!!
        sender.mmsSent(id, attempt, SmsManager.MMS_ERROR_HTTP_FAILURE, 413, null)
        assertEquals(SendState.FAILED, state(id))
        assertEquals(MMS_FAILED, f.db.messages().byId(id)!!.error)
        assertEquals(NOT_CONFIRMED, MmsSender.errorFor(SmsManager.MMS_ERROR_HTTP_FAILURE, 0))
        assertEquals(NOT_CONFIRMED, MmsSender.errorFor(SmsManager.MMS_ERROR_RETRY, 0))
    }

    @Test
    fun aGroupIsOnePictureMessageOrATextEach() = runBlocking {
        sender.send("g1", chat(people), "hello", 1)
        assertEquals(1, handed.size)
        assertTrue(texts.isEmpty())
        settings.set("mms.group", "sms")
        sender.send("g2", chat(people), "hello", 1)
        assertEquals(1, handed.size)
        // The second waits its turn.
        assertEquals(people.take(1), texts)
    }
}
