package com.grs.sms.data

import com.grs.sms.channel.Chip
import com.grs.sms.channel.ImportEvent
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34]) // Robolectric needs Java 21 for SDK 36, the build runs 17.
class ImportSyncTest {
    private lateinit var f: Fixture

    @Before
    fun setUp() {
        f = Fixture()
    }

    private fun count() = f.db.messages().count()

    @Test
    fun importsTwoThousandRows() = runBlocking {
        f.seed(2000)
        val events = mutableListOf<ImportEvent>()
        val listening = launch(Dispatchers.Unconfined, CoroutineStart.UNDISPATCHED) {
            f.changes.events.collect { if (it is ImportEvent) events += it }
        }
        assertTrue(f.importer().run())
        listening.cancel()
        assertEquals(2000, count())
        assertEquals(f.fromScratch(), f.summaries())
        assertEquals(events.last().total, events.last().done)
        assertEquals(2000L, events.last().total)
        // The clock stood still, so only the start and the end were told.
        assertEquals(2, events.size)
        assertEquals(Importer.Step.DONE, f.importer().step())
    }

    @Test
    fun theFirstStepDrawsEveryChat() = runBlocking {
        f.seed(300, senders = 20)
        val all = f.fake.db.rawQuery("SELECT COUNT(*) FROM (SELECT thread_id FROM sms UNION SELECT thread_id FROM mms)", null)
            .use { it.moveToFirst(); it.getInt(0) }
        assertEquals(Importer.Step.MORE, f.importer(50).step())
        assertEquals(all, count())
    }

    @Test
    fun killedAfterEveryBatchAndResumed() = runBlocking {
        f.seed(230)
        assertTrue(f.importer(20).run())
        val whole = f.snapshot()
        assertEquals(230, whole.size)
        for (kill in 0..13) {
            f = Fixture()
            f.seed(230)
            val first = f.importer(20)
            repeat(kill) { first.step() }
            assertTrue(f.importer(20).run())
            assertEquals("killed after $kill", whole, f.snapshot())
            assertEquals(f.fromScratch(), f.summaries())
        }
    }

    @Test
    fun aLiveMessageDuringImportIsKept() = runBlocking {
        f.seed(100)
        val importer = f.importer(20)
        importer.step()
        importer.step()
        val id = f.fake.sms("+919800010001", "live one", 1_900_000_000_000)
        val message = f.index.addReceived(f.row(id, "+919800010001", "live one", 1_900_000_000_000))
        // A check while older rows are still coming in must not reconcile everything.
        assertFalse(f.sync.quickCheck().full)
        assertTrue(count() < 100)
        f.index.setCategory(listOf(message), com.grs.sms.Category.OTHERS)
        assertTrue(importer.run())
        assertEquals(101, count())
        assertEquals(com.grs.sms.Category.OTHERS.id, f.db.messages().byId(message)!!.category)
    }

    @Test
    fun deletedAndInsertedBehindOurBack() = runBlocking {
        f.seed(60)
        f.importer().run()
        assertEquals(0, f.sync.quickCheck().removed)

        f.fake.delete("sms", 3)
        f.fake.sms("+919800019999", "new", 1_800_000_000_000)
        f.sync.quickCheck()
        assertEquals(60, count())
        assertEquals(null, f.db.messages().byProvider(Kind.SMS, 3))
        assertEquals(f.fromScratch(), f.summaries())

        // Read elsewhere.
        f.fake.db.execSQL("UPDATE sms SET read = 1")
        f.fake.db.execSQL("UPDATE mms SET read = 1")
        f.sync.quickCheck()
        assertTrue(f.summaries().all { it.endsWith("/0") })
    }

    @Test
    fun aChatDeletedByAnotherAppKeepsItsTextForLaterVisibleAndUnsent() = runBlocking {
        val id = f.fake.sms("+919800019999", "only one", 1_800_000_000_000)
        f.seed(20)
        f.importer().run()
        val chat = f.db.messages().byId(f.db.messages().byProvider(Kind.SMS, id)!!.id)!!.chatId
        val dao = f.db.scheduled()
        dao.insert(com.grs.sms.compose.ScheduledEntity(chatId = chat, text = "later", atMs = 1, zone = "", subId = 1, createdAt = 1))
        f.fake.delete("sms", id)
        f.sync.quickCheck()
        assertEquals(null, dao.nextAt())
        assertEquals(com.grs.sms.compose.ScheduledState.MISSED, dao.list(chat).single().state)
    }

    @Test
    fun sameIdWithAnotherBodyIsAnotherMessage() = runBlocking {
        val kept = f.fake.sms("+919800010001", "first", 1000)
        val reused = f.fake.sms("+919800010001", "old words", 2000)
        f.importer().run()
        f.index.setStarred(listOf(f.db.messages().byProvider(Kind.SMS, reused)!!.id), true)
        f.fake.delete("sms", reused)
        // Android hands the newest id out again. Count, id, date and unread all look as before.
        assertEquals(reused, f.fake.sms("+919800010001", "new words", 2000))
        assertTrue(f.sync.reconcile().ok)
        val now = f.db.messages().byProvider(Kind.SMS, reused)!!
        assertEquals("new words", f.db.messages().body(now.id))
        assertFalse(now.starred)
        assertEquals(2, count())
        assertTrue(f.db.messages().byProvider(Kind.SMS, kept) != null)
        assertEquals(f.fromScratch(), f.summaries())
    }

    @Test
    fun aRestoreReattachesStarsAndAResetKeepsThem() = runBlocking {
        for (i in 1..30) f.fake.sms("+919800010001", "text $i", i * 1000L)
        f.importer().run()
        val id = f.db.messages().byProvider(Kind.SMS, 5)!!.id
        f.index.setStarred(listOf(id), true)
        f.index.setPinned(listOf(f.db.messages().byId(id)!!.chatId), true)

        f.fake.db.delete("sms", null, null)
        val reset = f.sync.reconcile()
        assertTrue(reset.reset)
        assertEquals(0, count())
        assertEquals(1, f.db.state().userStates(listOf(Index.fingerprint(f.row(0, "", "text 5", 5000), "+919800010001"))).size)
        assertTrue(f.db.chats().all().single().pinned)

        // Another tool puts them back under new ids.
        for (i in 1..30) f.fake.sms("+919800010001", "text $i", i * 1000L, id = 100L + i)
        f.sync.reconcile()
        assertTrue(f.db.messages().byProvider(Kind.SMS, 105)!!.starred)
        assertEquals(30, count())
    }

    @Test
    fun aStoreThatFailsOrARoleLostRemovesNothing() = runBlocking {
        f.seed(40)
        f.importer().run()
        for (failure in listOf(SecurityException(), android.database.sqlite.SQLiteException())) {
            f.fake.fail = failure
            assertFalse(f.sync.reconcile().ok)
            assertFalse(f.sync.quickCheck().ok)
        }
        f.fake.fail = null
        f.fake.onQuery = { f.role = false }
        assertFalse(f.sync.reconcile().ok)
        assertEquals(40, count())
        // Android's store first, so nothing says read.
        val chat = f.db.chats().all().map { it.id }
        assertEquals("E-02", f.chats.setRead(chat, Chip.ALL, true).errorId)
        assertTrue(f.summaries().any { !it.endsWith("/0") })
    }

    @Test
    fun roleLostMidImportResumes() = runBlocking {
        f.seed(100)
        val importer = f.importer(20)
        importer.step()
        importer.step()
        f.fake.onQuery = { f.role = false }
        assertEquals(Importer.Step.FAILED, importer.step())
        f.fake.onQuery = {}
        f.role = true
        assertTrue(importer.run())
        assertEquals(100, count())
    }

    @Test
    fun sentElsewhereIsNeverQueuedHere() = runBlocking {
        f.fake.sms("+919800010001", "stuck in the outbox", 1000, type = 4)
        f.importer().run()
        val m = f.db.messages().byProvider(Kind.SMS, 1)!!
        assertEquals(SendState.NOT_CONFIRMED, m.state)
        assertFalse(f.index.setState(m.id, SendState.QUEUED))
        assertFalse(f.index.claim(m.id))
    }
}
