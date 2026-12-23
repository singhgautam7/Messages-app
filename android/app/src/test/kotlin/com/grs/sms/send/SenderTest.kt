package com.grs.sms.send

import android.app.Activity
import android.app.PendingIntent
import android.content.Intent
import android.net.Uri
import android.provider.Settings.Global
import android.telephony.SmsManager
import com.grs.sms.data.Fixture
import com.grs.sms.data.MessageEntity
import com.grs.sms.data.SendState
import com.grs.sms.sim.SimInfo
import com.grs.sms.system.Settings
import com.grs.sms.system.SimState
import java.util.Collections
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.job
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

private const val OK = Activity.RESULT_OK
private const val NO_SERVICE = SmsManager.RESULT_ERROR_NO_SERVICE

private class Crash : Error()

@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34])
class SenderTest {
    private class Call(val subId: Int, val to: String, val parts: List<String>, val sent: List<PendingIntent>, val delivered: List<PendingIntent>?)
    private class Wait(val ms: Long, val gate: CompletableDeferred<Unit>, val job: Job)

    private lateinit var f: Fixture
    private lateinit var settings: Settings
    private val calls = Collections.synchronizedList(mutableListOf<Call>())
    private val waits = Collections.synchronizedList(mutableListOf<Wait>())
    private val announced = mutableListOf<Pair<Long, Int>>()
    private val withdrawn = mutableListOf<Long>()
    private var sims = listOf(SimInfo(1, 1, "A"))
    private var states = mapOf<Int, SimState>()
    private var onStep: (String) -> Unit = {}
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Unconfined)
    private lateinit var sender: Sender
    private var chat = 0L
    private val person = "+919800010000"

    private fun newSender() = Sender(
        f.context, f.db, f.index, f.store, settings,
        held = { f.role }, activeSims = { sims }, defaultSubId = { 1 }, simState = { states[it] ?: SimState.READY },
        divide = { _, text -> text.chunked(10) },
        radio = { subId, to, parts, sent, delivered -> calls += Call(subId, to, parts, sent, delivered) },
        scope = scope, io = Dispatchers.Unconfined, now = { f.clock },
        wait = { ms ->
            val wait = Wait(ms, CompletableDeferred(), currentCoroutineContext().job)
            waits += wait
            wait.gate.await()
        },
        step = { onStep(it) },
        plan = {},
        announce = { m, error -> announced += m.id to error },
        withdraw = { withdrawn += it },
    )

    @Before
    fun setUp() {
        f = Fixture()
        settings = Settings(f.context)
        settings.resetAll()
        calls.clear()
        waits.clear()
        onStep = {}
        sims = listOf(SimInfo(1, 1, "A"))
        states = emptyMap()
        f.role = true
        Global.putInt(f.context.contentResolver, Global.AIRPLANE_MODE_ON, 0)
        sender = newSender()
        chat = runBlocking { f.index.chatFor(listOf(person)) }
    }

    private suspend fun send(text: String = "hello", clientId: String = "c1") = sender.send(clientId, chat, text, 1)
    private fun message(id: Long): MessageEntity = f.db.messages().byId(id)!!
    private fun state(id: Long) = message(id).state
    private fun storeType(id: Long) =
        f.fake.db.rawQuery("SELECT type FROM sms WHERE _id = ${message(id).providerId}", null).use { it.moveToFirst(); it.getInt(0) }
    private fun storeCount() = f.fake.db.rawQuery("SELECT COUNT(*) FROM sms", null).use { it.moveToFirst(); it.getInt(0) }

    private suspend fun result(call: Call, part: Int, code: Int) {
        val ref = PartRef.of(shadowOf(call.sent[part]).savedIntent.data)!!
        sender.sent(ref.messageId, ref.part, ref.attempt, code)
    }

    private suspend fun fire(wait: Wait) {
        wait.gate.complete(Unit)
        wait.job.join()
    }

    private val long = "0123456789".repeat(2) + "abc" // three parts

    private fun draft() = f.db.chats().byId(chat)!!.draft

    @Test
    fun whatWasSentIsNoLongerADraft() = runBlocking {
        settings.set("send.signature", "Asha")
        f.index.saveDraft(chat, "hello \n")
        send()
        assertNull(draft())

        // A reply from the notification leaves what was half typed.
        f.index.saveDraft(chat, "half typed")
        assertTrue(sender.reply(chat, "yes"))
        assertEquals("half typed", draft())

        // Refused before anything was stored: it stays.
        f.role = false
        f.index.saveDraft(chat, "not yet")
        assertFalse(send("not yet", "c2").ok)
        assertEquals("not yet", draft())
        f.role = true

        // Undo during the delay brings it back once.
        settings.set("send.delay", 3)
        val id = send("not yet", "c3").id!!
        assertNull(draft())
        assertTrue(sender.cancel(id).ok)
        assertEquals("not yet", draft())
    }

    @Test
    fun oneClientIdSendsOnce() = runBlocking {
        val first = send()
        assertEquals(first.id, send().id)
        assertEquals(1, calls.size)
        val many = (1..20).map { async(Dispatchers.Default) { send("again", "c2").id } }.awaitAll()
        assertEquals(1, many.toSet().size)
        assertEquals(2, calls.size)
        assertEquals(2, storeCount())
        assertEquals(SendState.SENDING, state(first.id!!))
    }

    @Test
    fun aLostClaimStopsTheSend() = runBlocking {
        settings.set("send.delay", 3)
        val id = send().id!!
        assertTrue(f.index.claim(id))
        fire(waits.single())
        assertEquals(0, calls.size)
    }

    @Test
    fun aCrashAfterAnyStepNeverSendsTwice() = runBlocking {
        for ((n, at) in listOf("stored", "indexed", "claimed", "parts", "radio").withIndex()) {
            val before = calls.size
            onStep = { if (it == at) throw Crash() }
            assertTrue(at, runCatching { send(clientId = "k$n") }.exceptionOrNull() is Crash)
            onStep = {}
            sender = newSender()
            sender.settle()
            sender.settle()
            val id = send(clientId = "k$n").id!!
            f.clock += 180_000
            sender.settle()
            assertTrue(at, calls.size - before <= 1)
            assertTrue(at, state(id) != SendState.SENT)
            assertTrue(at, state(id) != SendState.QUEUED)
            when (at) {
                "indexed" -> assertEquals(at, 1, calls.size - before)
                "claimed", "parts" -> assertEquals(at, 0, calls.size - before)
            }
            if (at != "stored" && at != "indexed") assertEquals(at, SendState.NOT_CONFIRMED, state(id))
        }
    }

    @Test
    fun partsInAnyOrder() = runBlocking {
        val orders = listOf(listOf(0, 1, 2), listOf(0, 2, 1), listOf(1, 0, 2), listOf(1, 2, 0), listOf(2, 0, 1), listOf(2, 1, 0))
        for ((n, order) in orders.withIndex()) {
            val id = send(long, "o$n").id!!
            val call = calls.last()
            assertEquals(3, call.parts.size)
            assertEquals(3, call.sent.map { shadowOf(it).requestCode }.toSet().size)
            assertTrue(call.sent.all { shadowOf(it).flags and PendingIntent.FLAG_IMMUTABLE != 0 })
            assertNull(call.delivered)
            order.dropLast(1).forEach { result(call, it, OK) }
            assertEquals(SendState.SENDING, state(id))
            result(call, order.last(), OK)
            assertEquals(SendState.SENT, state(id))
            assertEquals(2, storeType(id))
        }
    }

    @Test
    fun aSendThatDoesNotGoIsAnnouncedAndWithdrawnWhenItDoes() = runBlocking {
        val id = send().id!!
        result(calls.last(), 0, NO_SERVICE)
        assertEquals(listOf(id to 24), announced)
        sender.retry(id, -1)
        assertEquals(listOf(id), withdrawn)
        f.clock += 180_000
        sender.settle()
        assertEquals(id to NOT_CONFIRMED, announced.last())
        result(calls.last(), 0, OK)
        assertEquals(2, withdrawn.size)
        assertEquals(id, withdrawn.last())
    }

    @Test
    fun failures() = runBlocking {
        val some = send(long, "p").id!!
        result(calls.last(), 1, NO_SERVICE)
        result(calls.last(), 0, OK)
        assertEquals(SendState.SENDING, state(some))
        result(calls.last(), 2, OK)
        assertEquals(SendState.FAILED, state(some))
        assertEquals(34, message(some).error)
        assertEquals(5, storeType(some))

        val none = send(long, "q").id!!
        (0..2).forEach { result(calls.last(), it, NO_SERVICE) }
        assertEquals(24, message(none).error)
    }

    @Test
    fun lateAndRepeatedResults() = runBlocking {
        val id = send(long).id!!
        val first = calls.last()
        result(first, 0, OK)
        result(first, 0, OK)
        result(first, 0, NO_SERVICE) // after its own success
        f.clock += 120_000
        fire(waits.last())
        assertEquals(SendState.NOT_CONFIRMED, state(id))
        result(first, 1, OK)
        result(first, 2, OK)
        assertEquals(SendState.SENT, state(id))
        result(first, 2, NO_SERVICE)
        assertEquals(SendState.SENT, state(id))

        val again = send(long, "c2").id!!
        val old = calls.last()
        f.clock += 120_000
        sender.settle()
        sender.retry(again, 1)
        val retried = calls.last()
        result(old, 0, NO_SERVICE) // the first attempt's failure, late
        (0..2).forEach { result(retried, it, OK) }
        assertEquals(SendState.SENT, state(again))

        sender.deleteUnsent(again)
        f.index.remove(listOf(again))
        result(retried, 0, OK)
        assertNull(f.db.messages().byId(again))
        assertTrue(f.db.state().parts(again).isEmpty())
    }

    @Test
    fun delayThenCancel() = runBlocking {
        settings.set("send.delay", 5)
        settings.set("send.signature", "Sam")
        val id = send().id!!
        assertEquals(SendState.QUEUED, state(id))
        assertEquals(f.clock + 5000, message(id).sendAt)
        assertEquals(5000L, waits.single().ms)
        assertTrue(sender.cancel(id).ok)
        fire(waits.single())
        assertTrue(calls.isEmpty())
        assertNull(f.db.messages().byId(id))
        assertEquals(0, storeCount())
        assertEquals("hello", f.db.chats().byId(chat)!!.draft)
    }

    @Test
    fun cancelAtTheLastMomentCancelsOrSends() = runBlocking {
        settings.set("send.delay", 3)
        repeat(30) { n ->
            val before = calls.size
            val id = send(clientId = "r$n").id!!
            val wait = waits.last()
            val cancel = async(Dispatchers.Default) { sender.cancel(id) }
            launch(Dispatchers.Default) { fire(wait) }
            val cancelled = cancel.await().ok
            wait.job.join()
            assertEquals(if (cancelled) 0 else 1, calls.size - before)
        }
    }

    @Test
    fun onlyTheComposerWaitsAndTheAlarmKnowsWhen() = runBlocking {
        settings.set("send.delay", 10)
        assertTrue(sender.reply(chat, "yes"))
        assertEquals(1, calls.size)
        assertTrue(waits.isEmpty() || waits.all { it.ms >= 120_000 })
        val id = send(clientId = "later").id!!
        assertEquals(1, calls.size)
        assertEquals(f.clock + 10_000, sender.next()!!.atMs)
        // The process and its timer are gone: the alarm sends it.
        sender = newSender()
        f.clock += 10_000
        sender.run(f.clock)
        assertEquals(2, calls.size)
        assertEquals(SendState.SENDING, state(id))
    }

    @Test
    fun settleAfterTheProcessDied() = runBlocking {
        settings.set("send.delay", 10)
        val early = send(clientId = "a").id!!
        sender = newSender()
        waits.clear()
        f.clock += 4000
        sender.settle()
        assertEquals(6000L, waits.single().ms)
        assertTrue(calls.isEmpty())
        f.clock += 6000 + 59_000
        sender.settle()
        assertEquals(1, calls.size)
        assertEquals(SendState.SENDING, state(early))

        val old = send(clientId = "b").id!!
        f.clock += 10_000 + 60_000
        sender.settle()
        assertEquals(SendState.FAILED, state(old))
        assertEquals(33, message(old).error)
        assertEquals(1, calls.size)
        // Two minutes without a result.
        f.clock += 60_000
        sender.settle()
        assertEquals(SendState.NOT_CONFIRMED, state(early))
        assertEquals(35, message(early).error)
    }

    @Test
    fun retryStartsOneAttemptForTheMissingParts() = runBlocking {
        val id = send(long).id!!
        result(calls.last(), 0, OK)
        result(calls.last(), 1, NO_SERVICE)
        result(calls.last(), 2, NO_SERVICE)
        (1..2).map { async(Dispatchers.Default) { sender.retry(id, 1) } }.awaitAll()
        assertEquals(2, calls.size)
        assertEquals(long.chunked(10).drop(1), calls.last().parts)
        assertEquals(1, storeCount())
        assertEquals(4, storeType(id)) // outbox again
        assertFalse(sender.deleteUnsent(id).ok)
        result(calls.last(), 0, OK)
        result(calls.last(), 1, OK)
        assertEquals(SendState.SENT, state(id))
        sender.retry(id, 1)
        assertEquals(2, calls.size)

        val failed = send("bye", "c2").id!!
        result(calls.last(), 0, NO_SERVICE)
        assertTrue(sender.deleteUnsent(failed).ok)
        assertEquals(1, storeCount())
    }

    @Test
    fun sims() = runBlocking {
        sims = emptyList()
        assertEquals("E-12", send().errorId)
        assertEquals("E-12", sender.simChoice(chat).errorId)
        states = mapOf(1 to SimState.PIN)
        assertEquals("E-13", sender.simChoice(chat).errorId)
        sims = listOf(SimInfo(1, 1, "A"))
        assertEquals("E-13", send().errorId)

        states = emptyMap()
        val locked = sender.lockSim(chat, 7)
        assertEquals("E-17", locked.errorId)
        assertTrue(locked.locked && locked.ask)
        assertEquals("E-17", sender.send("c", chat, "x", 7).errorId)
        assertFalse(sender.reply(chat, "from the shade"))
        assertEquals("from the shade", f.db.chats().byId(chat)!!.draft)
        sender.lockSim(chat, null)
        assertEquals("E-16", sender.send("c", chat, "x", 7).errorId)
        assertEquals(0, storeCount())

        sims = listOf(SimInfo(1, 1, "A"), SimInfo(2, 2, "B"))
        settings.set("send.simNewChats", "ask")
        assertTrue(sender.simChoice(chat).ask)
        assertFalse(sender.reply(chat, "which"))
        assertTrue(calls.isEmpty())
        settings.set("send.simNewChats", "sim2")
        assertEquals(2L, sender.simChoice(chat).subId)
        assertTrue(sender.reply(chat, "yes"))
        assertEquals(2, calls.single().subId)
        assertEquals(2, sender.sims().size)
    }

    @Test
    fun checksBeforeTheRadio() = runBlocking {
        assertEquals("E-28", send("  ").errorId)
        f.role = false
        assertEquals("E-02", send().errorId)
        f.role = true
        onStep = { if (it == "claimed") f.role = false }
        val lost = send(clientId = "l").id!!
        assertEquals(2, message(lost).error)
        onStep = {}
        f.role = true
        // Airplane mode: Wi-Fi calling may still send, so the radio is asked first.
        Global.putInt(f.context.contentResolver, Global.AIRPLANE_MODE_ON, 1)
        val id = send(clientId = "a").id!!
        assertEquals(1, calls.size)
        result(calls.last(), 0, SmsManager.RESULT_ERROR_RADIO_OFF)
        assertEquals(14, message(id).error)
        sender.retry(id, 1)
        result(calls.last(), 0, OK)
        assertEquals(SendState.SENT, state(id))
    }

    @Test
    fun theSendingLimit() = runBlocking {
        val single = send().id!!
        result(calls.last(), 0, SmsManager.RESULT_ERROR_LIMIT_EXCEEDED)
        assertEquals(25, message(single).error)

        settings.set("mms.group", "sms")
        chat = f.index.chatFor(listOf(person, "+919800010001", "+919800010002"))
        val first = send(clientId = "g").id!!
        result(calls.last(), 0, SmsManager.RESULT_RIL_REQUEST_RATE_LIMITED)
        assertEquals(19, message(first).error)
        assertEquals(listOf(2000L, 4000L), waits.takeLast(2).map { it.ms })

        // The process dies: the rest go on the next wake, within the minute.
        sender = newSender()
        f.clock += 30_000
        sender.settle()
        assertEquals(4, calls.size)
        result(calls.last(), 0, SmsManager.RESULT_ERROR_LIMIT_EXCEEDED)
        assertEquals(1, f.db.state().unsettled().size)
    }

    @Test
    fun signaturePlainCharsAndCounts() = runBlocking {
        assertEquals(1L, sender.count("").parts)
        assertEquals(160L, sender.count("").left)
        val hindi = sender.count("अ".repeat(71))
        assertTrue(hindi.unicode)
        assertEquals(2L, hindi.parts)
        assertTrue(sender.count("ok 😀").unicode)
        assertEquals(68L, sender.count("😀").left)

        val fancy = "“Ça va” – it’s á…"
        assertTrue(sender.count(fancy).unicode)
        settings.set("send.plainChars", true)
        assertEquals("\"Ca va\" - it's a...", plainChars(fancy).replace('Ç', 'C'))
        assertFalse(sender.count(fancy).unicode)
        assertEquals("é à ñ", plainChars("é à ñ"))
        assertEquals("á नमस्ते", plainChars("á नमस्ते"))
        assertEquals("á 😀", plainChars("á 😀"))

        settings.set("send.signature", "Sam")
        assertEquals(160L - 6, sender.count("hi").left)
        val id = send("á").id!!
        assertEquals("a\nSam", f.db.messages().body(id))
        assertEquals("a\nSam", calls.last().parts.joinToString(""))
    }

    @Test
    fun aGroupSetToSeparateTextsSendsOneEach() = runBlocking {
        chat = f.index.chatFor(listOf(person, "+919800010001"))
        settings.set("mms.group", "sms")
        val id = send().id
        assertEquals(id, send().id)
        assertEquals(1, calls.size)
        fire(waits.single { it.ms == 2000L })
        assertEquals(setOf(person, "+919800010001"), calls.map { it.to }.toSet())
        assertEquals(2, calls.size)
        assertEquals(2, storeCount())
    }

    @Test
    fun deliveryReports() = runBlocking {
        settings.set("send.deliveryReports", true)
        val id = send(long).id!!
        val call = calls.last()
        assertTrue(call.delivered!!.all { shadowOf(it).flags and PendingIntent.FLAG_MUTABLE != 0 })
        assertEquals(6, (call.sent + call.delivered!!).map { shadowOf(it).savedIntent }.map { "${it.component} ${it.data}" }.toSet().size)
        sender.delivered(id, 0, true) // before its own sent result
        (0..2).forEach { result(call, it, OK) }
        assertEquals(SendState.SENT, state(id))
        sender.delivered(id, 1, true)
        sender.delivered(id, 2, true)
        sender.delivered(id, 2, true)
        assertEquals(SendState.DELIVERED, state(id))
    }

    @Test
    fun everyResultCodeHasARow() {
        val codes = SmsManager::class.java.fields.filter { it.name.startsWith("RESULT_") && !it.name.startsWith("RESULT_RECEIVE") }
        assertTrue(codes.size > 60)
        codes.forEach { assertTrue(it.name, it.getInt(null) in SEND_ERRORS) }
        // API 35 and 36 may be newer than the SDK the test runs on.
        ((0..33) + (100..137)).forEach { assertTrue("$it", it in SEND_ERRORS) }
        assertEquals(33, errorFor(9999))
    }

    @Test
    fun theRealRadioAndReceiver() = runBlocking {
        val real = Sender(
            f.context, f.db, f.index, f.store, settings,
            held = { true }, activeSims = { sims }, simState = { SimState.READY },
            scope = scope, io = Dispatchers.Unconfined, wait = { CompletableDeferred<Unit>().await() },
        )
        assertTrue(real.send("real", chat, "hi", 1).ok)
        val params = shadowOf(com.grs.sms.Graph.sims.smsManager(1)).lastSentTextMessageParams
        assertEquals(person, params.destinationAddress)
        assertEquals("hi", params.text)
        val intent = shadowOf(params.sentIntent).savedIntent
        assertEquals(SentReceiver::class.java.name, intent.component!!.className)
        assertFalse(f.context.packageManager.getReceiverInfo(intent.component!!, 0).exported)
        assertEquals(0, PartRef.of(intent.data)!!.part)

        assertTrue(real.send("long", chat, "x".repeat(400), 1).ok)
        assertEquals(3, shadowOf(com.grs.sms.Graph.sims.smsManager(1)).lastSentMultipartTextMessageParams.parts.size)
    }

    @Test
    fun respondServiceRefusesBadIntents() {
        fun intent(uri: String?, text: String? = "busy", action: String? = "android.intent.action.RESPOND_VIA_MESSAGE") =
            Intent(action).apply {
                data = uri?.let(Uri::parse)
                text?.let { putExtra(Intent.EXTRA_TEXT, it) }
            }
        val good = RespondService.parse(intent("smsto:+91%2098000%2010000,9800010001;abc?body=x"))!!
        assertEquals(listOf("+91 98000 10000", "9800010001"), good.addresses)
        assertEquals("9800010000", RespondService.parse(intent("sms:9800010000"))!!.addresses.single())
        listOf(
            null, intent(null), intent("tel:123"), intent("smsto:"), intent("smsto:abc"),
            intent("smsto:123", text = null), intent("smsto:123", text = " "),
            intent("smsto:123", action = Intent.ACTION_SEND), intent("smsto:123", action = null),
        ).forEach {
            assertNull("$it", RespondService.parse(it))
            val service = org.robolectric.Robolectric.buildService(RespondService::class.java).create().get()
            service.onStartCommand(it, 0, 1)
            assertTrue(shadowOf(service).isStoppedBySelf)
        }
    }
}
