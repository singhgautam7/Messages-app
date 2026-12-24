package com.grs.sms.data

import com.grs.sms.Category
import com.grs.sms.channel.Chip
import com.grs.sms.channel.ChatsEvent
import com.grs.sms.channel.MessageState
import com.grs.sms.store.IncomingSms
import com.grs.sms.store.StorePart
import com.grs.sms.store.StoreRow
import java.io.File
import kotlin.random.Random
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withTimeout
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34]) // Robolectric needs Java 21 for SDK 36, the build runs 17.
class IndexApiTest {
    private lateinit var f: Fixture

    @Before
    fun setUp() {
        f = Fixture()
    }

    private fun number(i: Int) = "+9198000${10000 + i}"

    private suspend fun list(chip: Chip = Chip.ALL, unreadOnly: Boolean = false) = f.chats.page(chip, unreadOnly, null, 100).rows

    @Test
    fun addingTwiceAddsOnce() = runBlocking {
        val row = f.row(1, number(1), "hello", 1000)
        val id = f.index.addReceived(row)
        f.index.setRead(listOf(id), true)
        assertEquals(id, f.index.addReceived(row))
        assertEquals(1, f.db.messages().count())
        assertEquals(0L, list().single().unread)

        val out = f.row(2, number(1), "reply", 2000, box = 4)
        val sent = f.index.addOutgoing(out, "client-1", sendAt = 5000)
        assertEquals(sent, f.index.addOutgoing(out.copy(id = 3), "client-1"))
        assertEquals(2, f.db.messages().count())
        assertEquals(5000L, list().single().scheduledMs)
        assertTrue(f.index.claim(sent))
        assertFalse(f.index.claim(sent))
        f.index.setState(sent, SendState.FAILED, 23)
        assertEquals("E-23", list().single().errorId)

        // The id again with other words is another message.
        val other = f.index.addReceived(row.copy(body = "changed"))
        assertTrue(other != id)
        assertNull(f.db.messages().byId(id))
        assertEquals(f.fromScratch(), f.summaries())
    }

    @Test
    fun summaryEqualsARecomputationAfterRandomOperations() = runBlocking {
        val random = Random(42)
        val bodies = listOf("hello", "Your OTP is 123456", "Rs 1,250 debited from a/c XX4821", "50% off sale today", "आपका पार्सल")
        val ids = mutableListOf<Long>()
        repeat(500) { step ->
            val pick = { ids[random.nextInt(ids.size)] }
            when (if (ids.isEmpty()) 0 else random.nextInt(9)) {
                0, 1, 2 -> ids += f.index.addReceived(
                    f.row(random.nextLong(60), if (random.nextBoolean()) "VM-SHOP" else number(random.nextInt(4)), bodies.random(random), random.nextLong(50), box = if (random.nextInt(5) == 0) 2 else 1),
                )
                3 -> f.index.remove(listOf(pick()))
                4 -> f.index.setCategory(listOf(pick()), Category.entries.random(random))
                5 -> f.index.setRead(listOf(pick()), random.nextBoolean())
                6 -> f.index.setState(pick(), SendState.SENT)
                7 -> f.index.setStarred(listOf(pick()), random.nextBoolean())
                else -> f.index.add(listOf(f.row(random.nextLong(60), number(1), "batch $step", random.nextLong(50))))
            }
            if (step % 50 == 49) assertEquals("after $step", f.fromScratch(), f.summaries())
        }
    }

    @Test
    fun pagingGivesEveryChatOnceWhileRowsArrive() = runBlocking {
        // Three chats share each time.
        for (i in 0 until 57) f.index.addReceived(f.row(i.toLong(), number(i), "m", 1000L + i / 3))
        val pinned = list().takeLast(2).map { it.chatId }
        f.chats.setPinned(pinned, true)

        val seen = mutableListOf<Long>()
        var cursor: String? = null
        var page = 0
        do {
            val result = f.chats.page(Chip.ALL, false, cursor, 10)
            seen += result.rows.map { it.chatId }
            cursor = result.cursor
            f.index.addReceived(f.row(1000L + page, number(100 + page), "new", 5000L + page))
            page++
        } while (cursor != null)
        assertEquals(57, seen.size)
        assertEquals(57, seen.toSet().size)
        assertEquals(pinned.toSet(), seen.take(2).toSet())
        assertEquals(10 + 2, f.chats.page(Chip.ALL, false, "rubbish", 10).rows.size)
        assertEquals(1 + 2, f.chats.page(Chip.ALL, false, null, -5).rows.size)
    }

    @Test
    fun archivedBlockedPinnedMutedAndCounts() = runBlocking {
        f.db.state().put(SenderFlagEntity(number(4), blocked = true, changedAt = 0))
        for (i in 1..4) f.index.addReceived(f.row(i.toLong(), number(i), "m$i", i * 1000L))
        val byTitle = list().associate { it.title to it.chatId }
        assertEquals(setOf(number(1), number(2), number(3)), byTitle.keys)
        // Blocked: indexed, readable, in no chip.
        assertEquals(4, f.db.messages().count())

        f.chats.setArchived(listOf(byTitle.getValue(number(1))), true)
        f.chats.setPinned(listOf(byTitle.getValue(number(2))), true)
        f.chats.setMuted(listOf(byTitle.getValue(number(3))), -1)
        val rows = list()
        assertEquals(listOf(number(2), number(3)), rows.map { it.title })
        assertTrue(rows[0].pinned)
        assertTrue(rows[1].muted)
        val counts = f.chats.counts().associateBy { it.chip }
        assertEquals(2L, counts.getValue(Chip.ALL).totalChats)
        assertEquals(2L, counts.getValue(Chip.PERSONAL).unreadChats)
        assertEquals(0L, counts.getValue(Chip.GOVERNMENT).totalChats)

        assertTrue(f.chats.setRead(listOf(byTitle.getValue(number(2))), Chip.ALL, true).ok)
        assertEquals(listOf(number(3)), list(unreadOnly = true).map { it.title })

        f.keepArchived = true
        f.index.addReceived(f.row(9, number(1), "again", 9000))
        assertEquals(2, list().size)
        f.keepArchived = false
        f.index.addReceived(f.row(10, number(1), "and again", 10_000))
        assertEquals(3, list().size)
    }

    @Test
    fun aDraftPutsItsChatAtItsOwnTimeOnceOverAllPages() = runBlocking {
        for (i in 1..30) f.index.addReceived(f.row(i.toLong(), number(i), "m$i", i * 1000L))
        val ids = list().associate { it.title to it.chatId }
        fun draft(i: Int, at: Long) = runBlocking {
            f.clock = at
            f.threads.saveDraft(ids.getValue(number(i)), "half $i")
        }
        draft(3, 25_500) // Page 1 of 7 rows: older than the newest five.
        draft(5, 12_500) // Page 3.
        draft(1, 1500) // The last page.
        f.clock = 40_000
        val written = f.threads.chatFor(listOf(number(99)))
        f.threads.saveDraft(written, "nobody yet")

        val seen = mutableListOf<Pair<String, Long>>()
        var cursor: String? = null
        do {
            val page = f.chats.page(Chip.ALL, false, cursor, 7)
            page.rows.mapTo(seen) { it.title to it.timeMs }
            cursor = page.cursor
        } while (cursor != null)
        assertEquals(30, seen.size)
        assertEquals(30, seen.toSet().size)
        assertEquals(seen.sortedByDescending { it.second }, seen)
        assertEquals(number(3) to 25_500L, seen[5])

        val drafts = f.chats.drafts()
        assertEquals(listOf(number(99), number(3), number(5), number(1)), drafts.map { it.title })
        assertEquals(listOf(40_000L, 25_500L, 12_500L, 1500L), drafts.map { it.timeMs })
        assertEquals(0L, drafts[0].messageId)
        assertEquals(40_000L, f.threads.info(written)!!.draftMs)

        f.threads.saveDraft(ids.getValue(number(3)), "")
        assertEquals(3, f.db.chats().draftCount())
        assertEquals(3000L, list().single { it.title == number(3) }.timeMs)
    }

    @Test
    fun setReadWritesTheStoreAndMarkUnreadTakesTheNewest() = runBlocking {
        val first = f.fake.sms(number(1), "a", 1000)
        val second = f.fake.sms(number(1), "b", 2000)
        f.importer().run()
        val chat = list().single().chatId
        fun storeUnread() = f.store.stats(Kind.SMS).orNull()!!.unread
        f.chats.setRead(listOf(chat), Chip.ALL, true)
        assertEquals(0, storeUnread())
        f.chats.setRead(listOf(chat), Chip.ALL, false)
        assertEquals(1, storeUnread())
        assertTrue(f.db.messages().byProvider(Kind.SMS, first)!!.read)
        assertFalse(f.db.messages().byProvider(Kind.SMS, second)!!.read)
    }

    @Test
    fun contactsNameChatsAndWorkWithoutNumbersMatchingExactly() = runBlocking {
        f.people.people["98000 10001"] = "Asha"
        org.robolectric.Shadows.shadowOf(f.context.getSystemService(android.telephony.TelephonyManager::class.java)).setSimCountryIso("in")
        val contacts = Contacts(f.context)
        assertEquals("Asha", contacts.find(listOf("+919800010001")).values.single().name)
        org.robolectric.Shadows.shadowOf(f.context).denyPermissions(android.Manifest.permission.READ_CONTACTS)
        assertTrue(contacts.find(listOf("+919800010001")).isEmpty())
    }

    @Test
    fun searchTextHoldsHindiCardEndingsAndAmounts() = runBlocking {
        f.index.addReceived(f.row(1, "VM-HDFCBK", "Rs 1,250.00 debited from card XX4821", 1000))
        f.index.addReceived(f.row(2, number(1), "आपका पार्सल आ गया", 2000))
        fun find(term: String) = f.db.openHelper.readableDatabase
            .query("SELECT rowid FROM message_fts WHERE message_fts MATCH ?", arrayOf<Any>(term)).use { it.count }
        for (term in listOf("4821", "1250", "VMHDFCBK", "hdfcbk", "पार्सल")) assertEquals(term, 1, find(term))
    }

    @Test
    fun aCodeThatPaysSaysWhatForAndARowSaysWhyItIsSorted() = runBlocking {
        f.index.addReceived(f.row(1, "VM-BLUKRT-S", "482913 is your OTP to pay Rs.1,299 at BlueKart. Valid for 10 minutes. Do not share it with anyone.", 1000))
        val chat = list().single()
        assertEquals(Chip.OTP, chat.chip)
        val row = f.threads.page(chat.chatId, null, null, 10).rows.single()
        assertEquals("₹1,299 at BlueKart", row.otpFor)
        assertEquals(5L, row.rule)
    }

    @Test
    fun aThreadPagesBothWays() = runBlocking {
        for (i in 1..25) f.index.addReceived(f.row(i.toLong(), number(1), "$i", 1000L + i / 2))
        val chat = list().single().chatId
        val newest = f.threads.page(chat, null, null, 10)
        assertEquals((25 downTo 16).map { "$it" }, newest.rows.map { it.text })
        assertNull(newest.newerCursor)
        val middle = f.threads.page(chat, null, newest.olderCursor, 10)
        val oldest = f.threads.page(chat, null, middle.olderCursor, 10)
        assertEquals((5 downTo 1).map { "$it" }, oldest.rows.map { it.text })
        assertNull(oldest.olderCursor)
        assertEquals(middle.rows, f.threads.page(chat, null, oldest.newerCursor, 10).let { f.threads.page(chat, null, newest.olderCursor, 10).rows })
        assertEquals((15 downTo 6).map { "$it" }, f.threads.page(chat, null, oldest.newerCursor, 10).rows.map { it.text })

        val anchor = newest.rows.last().id - 6
        val around = f.threads.page(chat, anchor, null, 10)
        assertEquals((15 downTo 6).map { "$it" }, around.rows.map { it.text })
        assertNotNull(around.olderCursor)
        assertNotNull(around.newerCursor)
        assertEquals((25 downTo 16).map { "$it" }, f.threads.page(chat, null, around.newerCursor, 10).rows.map { it.text })
        assertEquals(10, f.threads.page(chat, null, "o:x:y", 10).rows.size)
        assertEquals(listOf("25"), f.threads.rows(listOf(newest.rows[0].id, 9999)).map { it.text })
        assertEquals(MessageState.RECEIVED, newest.rows[0].state)
    }

    @Test
    fun picturesAreMadeSmallAndBrokenOnesAreNull() = runBlocking {
        val good = File.createTempFile("good", ".png")
        good.outputStream().use {
            android.graphics.Bitmap.createBitmap(400, 200, android.graphics.Bitmap.Config.ARGB_8888)
                .compress(android.graphics.Bitmap.CompressFormat.PNG, 100, it)
        }
        val broken = File.createTempFile("broken", ".png").apply { writeText("not a picture") }
        f.fake.mms(number(1), emptyList(), "look", seconds = 1, image = good)
        f.fake.mms(number(1), emptyList(), null, seconds = 2, image = broken)
        f.importer().run()
        val rows = f.threads.page(list().single().chatId, null, null, 10).rows
        val made = f.threads.thumbnail(rows[1].id, rows[1].attachments.single().partId, 100)!!
        assertEquals(100, android.graphics.BitmapFactory.decodeFile(made).width)
        assertNull(f.threads.thumbnail(rows[0].id, rows[0].attachments.single().partId, 100))
        assertNull(f.threads.thumbnail(rows[0].id, rows[1].attachments.single().partId, 100))
    }

    @Test
    fun changesAreGathered() = runBlocking {
        val changes = Changes(this, gatherMs = 20)
        val event = async(Dispatchers.Unconfined, CoroutineStart.UNDISPATCHED) { withTimeout(2000) { changes.events.first() as ChatsEvent } }
        changes.chats(listOf(1), listOf(0, 1))
        changes.chats(listOf(2), listOf(0))
        assertEquals(listOf(1L, 2L), event.await().chatIds)
    }

    @Test
    fun listsAndThreadsNeverScanATable() {
        val sql = mapOf(Sql.PINNED to true, Sql.PAGE to true, Sql.COUNTS to true, Sql.OLDER to true, Sql.NEWER to true)
        for (query in sql.keys) {
            val plan = f.db.openHelper.readableDatabase.query("EXPLAIN QUERY PLAN " + query.replace(Regex(":\\w+"), "1")).use { c ->
                buildList { while (c.moveToNext()) add(c.getString(c.getColumnIndexOrThrow("detail"))) }
            }
            assertTrue(plan.toString(), plan.none { it.startsWith("SCAN") })
            assertTrue(plan.toString(), plan.any { "INDEX" in it })
        }
    }

    @Test
    fun noClassShowsItsText() = runBlocking {
        val secret = "SECRET4821"
        val row = StoreRow(Kind.SMS, 1, secret, secret, 1)
        val shown = listOf(
            row, IncomingSms(secret, secret, 0, 0, 0), StorePart(1, secret, secret, 1), Contact(secret, secret),
            Body(1, secret), ChatEntity(senderKey = secret, address = secret, type = 0, draft = secret),
            MessageText(1, secret, secret), ChatSummaryEntity(1, 0, 1, 1, secret, 0),
            SenderRuleEntity(secret, 1, 0), SenderFlagEntity(secret, changedAt = 0),
            ListRow(1, secret, secret, 0, secret, secret, false, 0, secret, 0, secret, 0, 0, 0, 0, 0, 0, 0, secret, false, false, 0),
        ).map { it.toString() }
        f.index.addReceived(row)
        val api = list().map { it.toString() } + f.db.messages().byId(1).toString()
        for (text in shown + api) assertFalse(text, secret in text)
    }
}
