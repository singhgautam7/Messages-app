package com.grs.sms.library

import android.content.ContentProvider
import android.content.ContentValues
import android.content.pm.ProviderInfo
import android.net.Uri
import android.os.ParcelFileDescriptor
import com.grs.sms.Category
import com.grs.sms.channel.SearchQuery
import com.grs.sms.data.Fixture
import com.grs.sms.data.Place
import java.io.File
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.shadows.ShadowContentResolver

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class LibraryTest {
    private val fx = Fixture()
    private val settings = hashMapOf("cleanup.binDays" to 30)
    private val flags = hashMapOf<String, Boolean>()
    private var failDelete = false

    /** The fake store, which also takes the addresses and parts of an MMS, and can refuse to delete. */
    private inner class Store : ContentProvider() {
        override fun onCreate() = true
        override fun query(uri: Uri, p: Array<String>?, s: String?, a: Array<String>?, o: String?) = fx.fake.query(uri, p, s, a, o)
        override fun update(uri: Uri, v: ContentValues?, s: String?, a: Array<String>?) = fx.fake.update(uri, v, s, a)
        override fun getType(uri: Uri): String? = null

        override fun delete(uri: Uri, s: String?, a: Array<String>?): Int {
            check(!failDelete)
            val path = uri.pathSegments
            if (uri.authority == "mms" && path.getOrNull(0) != "part" && path.getOrNull(1) != "addr") {
                val where = path.firstOrNull()?.let { "_id = $it" } ?: s
                fx.fake.db.delete("addr", "msg_id IN (SELECT _id FROM mms WHERE $where)", null)
                fx.fake.db.delete("part", "mid IN (SELECT _id FROM mms WHERE $where)", null)
            }
            return fx.fake.delete(uri, s, a)
        }

        override fun insert(uri: Uri, values: ContentValues?): Uri? {
            if (uri.authority != "mms") return fx.fake.insert(uri, values)
            val path = uri.pathSegments
            val v = ContentValues(values)
            fun only(columns: Set<String>) = v.keySet().toList().filterNot { it in columns }.forEach(v::remove)
            return when (path.getOrNull(1)) {
                "addr" -> {
                    v.remove("charset")
                    v.put("msg_id", path[0].toLong())
                    fx.fake.db.insertOrThrow("addr", null, v)
                    Uri.parse("content://mms/${path[0]}/addr/1")
                }
                "part" -> {
                    v.put("mid", path[0].toLong())
                    only(PART)
                    val id = fx.fake.db.insertOrThrow("part", null, v)
                    fx.fake.files[id] = File.createTempFile("part", null)
                    Uri.parse("content://mms/part/$id")
                }
                else -> {
                    only(MMS)
                    Uri.parse("content://mms/${fx.fake.db.insertOrThrow("mms", null, v)}")
                }
            }
        }

        override fun openFile(uri: Uri, mode: String): ParcelFileDescriptor =
            if (mode == "r") fx.fake.openFile(uri, mode)
            else ParcelFileDescriptor.open(fx.fake.files.getValue(uri.lastPathSegment!!.toLong()), ParcelFileDescriptor.MODE_READ_WRITE)
    }

    init {
        val store = Store()
        store.attachInfo(fx.context, ProviderInfo().apply { authority = "sms;mms" })
        ShadowContentResolver.registerProviderInternal("sms", store)
        ShadowContentResolver.registerProviderInternal("mms", store)
    }

    private val library = Library(
        fx.context, fx.db, fx.index, fx.store, fx.contacts,
        setting = { settings[it] ?: 0 }, flag = { flags[it] == true },
        scope = CoroutineScope(Dispatchers.Unconfined), now = { fx.clock },
    )

    private fun add(vararg texts: Pair<String, String>, date: Long = fx.clock - 1000): List<Long> = runBlocking {
        texts.mapIndexed { i, (from, body) ->
            val id = fx.fake.sms(from, body, date + i)
            fx.index.add(listOf(fx.row(id, from, body, date + i))).single()
        }
    }

    private fun message(id: Long) = fx.db.messages().byId(id)
    private fun inStore(table: String = "sms") = fx.fake.db.rawQuery("SELECT COUNT(*) FROM $table", null).use { it.moveToFirst(); it.getInt(0) }
    private fun chatOf(id: Long) = message(id)!!.chatId
    private fun query(text: String = "", from: Double? = null, to: Double? = null, link: Boolean = false) =
        SearchQuery(text = text, amountFrom = from, amountTo = to, unread = false, starred = false, hasLink = link, hasAttachment = false)

    @Test fun deleteGoesToTheBinAndUndoBringsBackTheSameMessage() = runBlocking {
        val (a, b) = add("+919800000001" to "Reached, call you", "+919800000001" to "Bring curd")
        fx.index.setStarred(listOf(a), true)
        val before = message(a)!!

        val done = library.deleteChats(listOf(chatOf(a)), 0)

        assertTrue(done.ok)
        assertEquals(0, inStore())
        assertNull(message(b))
        assertEquals(2L, library.binPage(null, 10).total)

        library.undoDelete(done.id!!)

        assertEquals(2, inStore())
        assertEquals(0L, library.binPage(null, 10).total)
        val back = fx.db.messages().byPrints(listOf(before.fingerprint)).single()
        assertTrue(back.starred)
        assertEquals(before.dateMs, back.dateMs)
        assertEquals("Reached, call you", fx.db.messages().body(back.id))
    }

    @Test fun onlyTheChipsMessagesAreDeleted() = runBlocking {
        val (promo, other) = add("VM-SHOPZY-P" to "Sale today", "VM-SHOPZY-P" to "Your code is 482913. Do not share it.")
        val chip = message(promo)!!.category
        assertTrue(chip != message(other)!!.category)
        assertEquals(1L, library.otherMessages(listOf(chatOf(promo)), chip))

        library.deleteChats(listOf(chatOf(promo)), chip)

        assertNull(message(promo))
        assertNotNull(message(other))
    }

    @Test fun aRefusedDeleteKeepsTheMessageAndLeavesNoCopy() = runBlocking {
        val (a) = add("+919800000001" to "Keep me")
        failDelete = true

        val done = library.deleteMessages(listOf(a))

        assertFalse(done.ok)
        assertEquals("E-49", done.errorId)
        assertNotNull(message(a))
        assertEquals(1, inStore())
        assertEquals(0L, library.binPage(null, 10).total)
    }

    @Test fun withoutTheRoleNothingIsTouched() = runBlocking {
        val (a) = add("+919800000001" to "Keep me")
        fx.role = false
        assertEquals("E-02", library.deleteMessages(listOf(a)).errorId)
        assertNotNull(message(a))
    }

    @Test fun withTheBinOffDeleteIsForGood() = runBlocking {
        val (a) = add("+919800000001" to "Gone")
        settings["cleanup.binDays"] = 0
        assertNull(library.deleteMessages(listOf(a)).id)
        assertEquals(0, inStore())
        assertEquals(0L, library.binPage(null, 10).total)
    }

    @Test fun aPictureMessageComesBackWithItsFile() = runBlocking {
        val image = File.createTempFile("pic", ".png").apply { writeBytes(byteArrayOf(1, 2, 3, 4)) }
        val mms = fx.fake.mms("+919800000002", listOf("+919000000000"), "look", seconds = 1_790_000_000, image = image)
        val id = fx.index.add(fx.store.rows(1, listOf(mms)).orNull()!!).single()

        assertTrue(library.deleteMessages(listOf(id)).ok)
        assertEquals(0, inStore("mms"))
        assertEquals(0, inStore("part"))
        image.delete()

        assertTrue(library.restore(library.binPage(null, 10).rows.map { it.binId }).ok)

        assertEquals(1, inStore("mms"))
        assertEquals(2, inStore("part"))
        assertEquals(2, inStore("addr"))
        assertTrue(fx.fake.files.values.any { it.exists() && it.readBytes().contentEquals(byteArrayOf(1, 2, 3, 4)) })
        assertTrue(File(fx.context.filesDir, "bin").listFiles().orEmpty().isEmpty())
    }

    @Test fun aMoveOfOneStaysWhenTheSenderGetsARule() = runBlocking {
        val (a, b) = add("VM-SHOPZY-S" to "Your order is here", "VM-SHOPZY-S" to "Hello from the shop")
        val before = message(a)!!.category

        val one = library.moveMessage(a, Category.DELIVERY.id, false)
        assertEquals(Category.DELIVERY.id, message(a)!!.category)
        assertEquals(listOf(a), library.moved(null, 10).messages.map { it.id })

        val rule = library.moveChats(listOf(chatOf(b)), Category.PROMOTIONAL.id)
        assertEquals(Category.PROMOTIONAL.id, message(b)!!.category)
        assertEquals(Category.DELIVERY.id, message(a)!!.category)
        assertEquals("VM-SHOPZY-S", library.senderRules().single().title)

        library.undoMove(rule.id!!)
        assertTrue(library.senderRules().isEmpty())
        library.undoMove(one.id!!)
        assertEquals(before, message(a)!!.category)
        assertTrue(library.moved(null, 10).messages.isEmpty())
    }

    @Test fun blockingHidesTheChatAndKeepsItsMessages() = runBlocking {
        val (a) = add("+919800000003" to "Lucky draw winner")
        library.setBlocked(listOf(chatOf(a)), true)
        assertEquals(Place.BLOCKED, fx.db.chats().byId(chatOf(a))!!.place)
        assertNotNull(message(a))
        assertEquals("+919800000003", library.blockedSenders().single().address)
        assertEquals(1L, library.counts().blocked)
        library.setBlocked(listOf(chatOf(a)), false)
        assertEquals(Place.NORMAL, fx.db.chats().byId(chatOf(a))!!.place)
    }

    @Test fun markAllReadCanBeUndone() = runBlocking {
        val (a) = add("+919800000001" to "Hi")
        val done = library.markAllRead(0)
        assertTrue(message(a)!!.read)
        assertEquals(listOf("1"), done.args)
        library.undoMarkRead(done.id!!)
        assertFalse(message(a)!!.read)
    }

    @Test fun searchMatchesPrefixesFiltersAndPages() = runBlocking {
        val (bank, shop, friend) = add(
            "VM-NRTHWY-S" to "Rs.2,450.00 debited from A/c XX4821 at BlueKart",
            "VM-BLUKRT-S" to "BlueKart sale at www.bluekart.example",
            "+919800000001" to "Send the address or call me",
        )
        fun ids(q: SearchQuery) = library.search(q, null, 10).messages.map { it.id }
        assertEquals(listOf(shop, bank), ids(query("bluek")))
        assertEquals(listOf(bank), ids(query("4821")))
        // "or" is a word here, not an operator.
        assertEquals(listOf(friend), ids(query("address OR")))
        assertEquals(listOf(shop), ids(query("blue", link = true)))
        assertEquals(listOf(bank), ids(query(from = 1000.0, to = 10_000.0)))
        assertEquals(emptyList<Long>(), ids(query(from = 3000.0)))

        val first = library.search(query(), null, 2)
        assertEquals(3L, first.total)
        assertEquals(listOf(bank), library.search(query(), first.cursor, 2).messages.map { it.id })
    }

    @Test fun historyKeepsTheLastTwenty() {
        for (i in 1..25) {
            fx.clock++
            library.addSearch("q$i")
        }
        library.addSearch("  ")
        assertEquals(20, library.searchHistory().size)
        assertEquals("q25", library.searchHistory().first())
        library.removeSearch("q25")
        assertEquals("q24", library.searchHistory().first())
        library.removeSearch(null)
        assertTrue(library.searchHistory().isEmpty())
    }

    @Test fun cleanUpDoesOnlyWhatTheSettingsSay() = runBlocking {
        val day = Library.DAY
        val (otp) = add("VM-BLUKRT-S" to "Your code is 482913. Do not share it.", date = fx.clock - 2 * day)
        val (promo) = add("VM-SHOPZY-P" to "Old offer", date = fx.clock - 100 * day)
        assertEquals(Category.OTP.id, message(otp)!!.category)

        library.run(fx.clock)
        assertNotNull(message(otp))
        assertNotNull(message(promo))

        flags["otp.autoDelete"] = true
        settings["cleanup.oldPromo"] = 90
        library.run(fx.clock)
        assertNull(message(otp))
        assertNull(message(promo))
        assertEquals(2L, library.binPage(null, 10).total)
        assertEquals("OTP message", library.binPage(null, 10).rows.first { it.otp }.text)
        assertEquals(fx.clock + 30 * day + 1, library.next()!!.atMs)

        fx.clock += 31 * day
        library.run(fx.clock)
        assertEquals(0L, library.binPage(null, 10).total)
        assertNull(library.next())
    }

    @Test fun whatWasDecidedSurvivesABackup() = runBlocking {
        val (a, b) = add("+919800000001" to "Gate code is 0912", "VM-SHOPZY-S" to "Hello")
        fx.index.setStarred(listOf(a), true)
        fx.index.setPinned(listOf(chatOf(a)), true)
        library.moveChats(listOf(chatOf(b)), Category.PROMOTIONAL.id)
        library.addSearch("gate")
        val keep = LibraryKeep({ fx.db }, { fx.index })
        val saved = keep.save().toString()

        fx.db.clearAllTables()
        val (a2, b2) = add("+919800000001" to "Gate code is 0912", "VM-SHOPZY-S" to "Hello")
        keep.restore(org.json.JSONObject(saved))
        keep.restore(org.json.JSONObject(saved))

        assertTrue(message(a2)!!.starred)
        assertTrue(fx.db.chats().byId(chatOf(a2))!!.pinned)
        assertEquals(Category.PROMOTIONAL.id, message(b2)!!.category)
        assertEquals(listOf("gate"), library.searchHistory())
    }

    @Test fun searchAnswersInTimeOnTwentyThousandMessages() = runBlocking {
        val rows = (1..20_000).map {
            fx.row(it.toLong(), "+9198000${10_000 + it % 200}", "message $it about Rs.${it % 9000} at BlueKart", 1_700_000_000_000 + it * 1000L)
        }
        rows.chunked(2000).forEach { fx.index.add(it) }
        library.search(query("blue"), null, 30)
        for (q in listOf(query("blue"), query("mess 19999"), query(from = 100.0, to = 200.0))) {
            val start = System.nanoTime()
            val found = library.search(q, null, 30)
            val ms = (System.nanoTime() - start) / 1_000_000
            println("search '${q.text}' ${q.amountFrom}: $ms ms, ${found.total}")
            assertTrue("$ms ms", ms < 1000)
        }
    }

    private companion object {
        val MMS = setOf("date", "date_sent", "msg_box", "read", "seen", "sub_id", "m_type", "sub", "sub_cs", "m_size", "exp", "thread_id")
        val PART = setOf("mid", "ct", "text", "cl", "name")
    }
}
