package com.grs.sms.compose

import android.content.Intent
import android.net.Uri
import com.grs.sms.channel.Chip
import com.grs.sms.channel.Result
import com.grs.sms.data.Fixture
import com.grs.sms.system.LaunchParser
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class ComposeTest {
    private val f = Fixture()
    private var clock = 1_000_000L
    private var late = "askOverHour"
    private var answer = Result(true)
    private val sent = mutableListOf<String>()
    private val missed = mutableListOf<Boolean>()

    private val scheduler = Scheduler(
        f.db,
        send = { clientId, _, _, _ -> sent += clientId; answer },
        late = { late },
        changed = {},
        failed = { _, m -> missed += m },
        now = { clock },
        io = Dispatchers.Unconfined,
        accepted = { chatId, text -> f.index.dropDraft(chatId, text) },
    )

    private suspend fun later(at: Long = clock + 1000) = scheduler.schedule(0, 1, "later", at, 1).id!!
    private fun row(id: Long) = f.db.scheduled().byId(id)

    @Test
    fun aRestoredTextWaitsForTheUser() = runBlocking {
        val row = org.json.JSONObject().put("to", "+919800012345").put("text", "from the backup")
            .put("atMs", System.currentTimeMillis() + 3_600_000).put("createdAt", 1)
        ComposeFeature.keep.restore(org.json.JSONObject().put("rows", org.json.JSONArray().put(row)))
        val saved = kotlinx.coroutines.withContext(Dispatchers.IO) { com.grs.sms.Graph.db.scheduled().list(0) }
        assertEquals(ScheduledState.MISSED, saved.single { it.text == "from the backup" }.state)
    }

    @Test
    fun aDueTextGoesOnce() = runBlocking {
        val id = later()
        assertEquals(clock + 1000, scheduler.next()!!.atMs)
        scheduler.run(clock)
        assertEquals(0, sent.size)
        clock += 1000
        scheduler.run(clock)
        scheduler.run(clock)
        scheduler.sendNow(id)
        assertEquals(1, sent.size)
        assertNull(row(id))
    }

    @Test
    fun schedulingTakesTheDraftWithIt() = runBlocking {
        val chat = f.index.chatFor(listOf("+919800000001"))
        f.index.saveDraft(chat, "later ")
        scheduler.schedule(0, chat, "later", clock + 1000, 1)
        assertNull(f.db.chats().byId(chat)!!.draft)
    }

    @Test
    fun aChatRowShowsItsEarliestScheduledText() = runBlocking {
        val message = f.index.addReceived(f.row(1, "+919800000001", "hi", f.clock))
        val chat = f.db.messages().byId(message)!!.chatId
        scheduler.schedule(0, chat, "second", clock + 9000, 1)
        scheduler.schedule(0, chat, "first", clock + 5000, 1)
        assertEquals(clock + 5000, f.chats.page(Chip.ALL, false, null, 10).rows.single().scheduledMs)
    }

    @Test
    fun muchTooLateAsksAndSendsNothing() = runBlocking {
        val id = later()
        clock += 2 * 3_600_000L
        scheduler.run(clock)
        assertEquals(0, sent.size)
        assertEquals(ScheduledState.MISSED, row(id)!!.state)
        assertEquals(listOf(true), missed)
    }

    @Test
    fun aDeathWhileSendingIsNeverSentAgain() = runBlocking {
        val id = later()
        f.db.scheduled().claim(id)
        clock += 5000
        scheduler.run(clock)
        assertEquals(0, sent.size)
        assertEquals(ScheduledState.FAILED, row(id)!!.state)
    }

    @Test
    fun aFailureIsKeptAndAPastTimeIsRefused() = runBlocking {
        answer = Result(false, "E-05")
        val id = later()
        clock += 1000
        scheduler.run(clock)
        assertEquals(5, row(id)!!.error)
        assertEquals(false, scheduler.schedule(0, 1, "x", clock, 1).ok)
        assertEquals(false, scheduler.schedule(0, 1, " ", clock + 1, 1).ok)
    }

    @Test
    fun picturesLoseQualityThenSizeUntilTheyFit() {
        val tried = mutableListOf<Pair<Int, Int>>()
        val bytes = fit(700, 800) { side, quality -> tried += side to quality; ByteArray(side * quality / 40) }
        assertEquals(675, bytes!!.size)
        assertEquals(listOf(800 to 90, 800 to 75, 800 to 60, 800 to 45, 600 to 90, 600 to 75, 600 to 60, 600 to 45), tried)
        assertNull(fit(10, 800) { _, _ -> ByteArray(100) })
    }

    @Test
    fun aShareTakesOnlyOtherAppsContent() = runBlocking {
        var files = emptyList<Uri>()
        val parser = LaunchParser({ files = it }) { 1 }
        val ok = Uri.parse("content://other.app/1")
        val streams = arrayListOf(
            ok,
            Uri.parse("file:///data/data/com.grs.sms/databases/x"),
            Uri.parse("content://com.grs.sms.mms/compose/a"),
            Uri.parse("content://0@com.grs.sms.mms/compose/a"),
        )
        val launch = parser.parse(Intent(Intent.ACTION_SEND_MULTIPLE).putParcelableArrayListExtra(Intent.EXTRA_STREAM, streams))
        assertEquals("", launch!!.text)
        assertNull(launch.chatId)
        assertEquals(listOf(ok), files)
        assertNull(parser.parse(Intent(Intent.ACTION_SEND)))
    }
}
