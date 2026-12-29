package com.grs.sms.library

import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.async
import android.content.ContentProvider
import android.content.ContentValues
import android.content.pm.ProviderInfo
import android.net.Uri
import android.os.ParcelFileDescriptor
import com.grs.sms.Category
import com.grs.sms.delivery.ParcelStatus
import com.grs.sms.compose.ScheduledEntity
import com.grs.sms.data.DerivedRow
import com.grs.sms.money.MoneyStore
import com.grs.sms.safety.CoreKeep
import com.grs.sms.channel.Chip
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

    private fun readMoney() = MoneyStore(fx.db).update(
        fx.db.messages().underived(100_000).map {
            val chat = fx.db.chats().byId(it.chatId)!!
            DerivedRow(it, chat.address, chat.senderKey, fx.db.messages().body(it.id)!!, false, "IN")
        },
    )

    @Test fun withTheBinOffAnUndoBatchIsKeptForAMinute() = runBlocking {
        val (old, a, b) = add("+919800000001" to "older", "+919800000001" to "one", "+919800000002" to "two")
        library.deleteMessages(listOf(old))
        settings["cleanup.binDays"] = 0

        fx.clock += 1000
        val batch = fx.clock
        assertTrue(library.deleteForUndo(listOf(a), batch).ok)
        assertEquals(2, fx.db.library().count())
        assertEquals(1, library.undoForNotification(batch)!!.size)
        assertEquals(2, inStore())

        val again = fx.clock + 1
        library.deleteForUndo(listOf(b), again)
        assertEquals("the undone one is still noted", batch + 60_000 + 1, library.next()!!.atMs)
        library.run(again + 59_000)
        assertEquals(1, fx.db.library().batch(again).size)
        library.run(again + 60_000)
        assertTrue(fx.db.library().batch(again).isEmpty())
        assertEquals("the older row stays", 1, fx.db.library().count())
        assertNull(library.next())
    }

    @Test fun aDeletedChatTakesItsScheduledTextsAndUndoBringsThemBack() = runBlocking {
        val (a) = add("+919800000001" to "Reached")
        val scheduled = fx.db.scheduled()
        val row = scheduled.insert(ScheduledEntity(chatId = chatOf(a), text = "later", atMs = fx.clock + 60_000, zone = "", subId = 1, createdAt = 1))

        library.setBlocked(listOf(chatOf(a)), true)
        assertEquals(fx.clock + 60_000, scheduled.nextAt())
        assertEquals("what the profile sheet says", 1L, library.counts().scheduled)

        val done = library.deleteChats(listOf(chatOf(a)), 0)
        assertNull(scheduled.nextAt())
        assertTrue(scheduled.list(0).isEmpty())

        library.undoDelete(done.id!!)
        assertEquals(listOf(row), scheduled.list(0).map { it.id })
        assertEquals(fx.clock + 60_000, scheduled.nextAt())

        library.deleteChats(listOf(scheduled.byId(row)!!.chatId), 0)
        scheduled.purge()
        assertTrue("in the bin, so kept", scheduled.byId(row) != null)
        library.emptyBin()
        scheduled.purge()
        assertNull(scheduled.byId(row))
    }

    @Test fun searchByAmountCoversEveryText() = runBlocking {
        val ids = add(
            "+919800000001" to "Send me Rs 500 for the cab", "+919800000002" to "I owe you 1,250 rupees",
            "VM-SHOPZY-S" to "Flat ₹500 off today", "+919800000003" to "Room 500, call 98000 00500",
            "VM-HDFCBK-S" to "Rs.300.00 debited from A/c XX4821 at BlueKart. Avl Bal Rs.500.00",
        )
        readMoney()
        fun found(from: Double, to: Double = from) = runBlocking { library.search(query(from = from, to = to), null, 30).total }
        assertEquals("a friend and an offer, not the room or the balance", 2L, found(500.0))
        assertEquals(1L, found(1250.0))
        assertEquals(1L, found(300.0))
        library.deleteMessages(ids.take(1))
        assertEquals("gone with its message", 1L, found(500.0))
    }

    @Test fun searchByAmountKnowsEachCurrencysDecimals() = runBlocking {
        val (yen, dinar) = add("VM-HDFCBK-S" to "Rs.10.00 debited from A/c XX4821 at BlueKart", "VM-HDFCBK-S" to "Rs.20.00 debited from A/c XX4821 at BlueKart")
        readMoney()
        val sql = fx.db.openHelper.writableDatabase
        sql.execSQL("UPDATE money_txn SET amount = 5000, currency = 'JPY' WHERE message_id = $yen")
        sql.execSQL("UPDATE money_txn SET amount = 70125, currency = 'KWD' WHERE message_id = $dinar")
        assertEquals(1L, library.search(query(from = 5000.0, to = 5000.0), null, 30).total)
        assertEquals(1L, library.search(query(from = 70.0, to = 71.0), null, 30).total)
        assertEquals(0L, library.search(query(from = 49.0, to = 51.0), null, 30).total)
    }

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

    @Test fun undoAfterADeleteThatNeverReachedTheStoreMakesNoSecondCopy() = runBlocking {
        val (a) = add("+919800000001" to "Reached, call you")
        val print = message(a)!!.fingerprint
        fx.fake.db.execSQL("CREATE TABLE still AS SELECT * FROM sms")
        val stopped = library.deleteMessages(listOf(a))
        // The app was ended after the copy went into the bin: the message is still in the store.
        fx.fake.db.execSQL("INSERT INTO sms SELECT * FROM still")

        assertTrue(library.undoDelete(stopped.id!!).ok)

        assertEquals(1, inStore())
        assertEquals(0L, library.binPage(null, 10).total)

        // Another message under the same id is not the one deleted.
        val done = library.deleteMessages(listOf(fx.db.messages().byPrints(listOf(print)).single().id))
        fx.fake.db.execSQL("INSERT INTO sms SELECT * FROM still")
        fx.fake.db.execSQL("UPDATE sms SET body = 'Bring curd'")
        library.undoDelete(done.id!!)
        assertEquals(2, inStore())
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

    @Test fun twoRestoresOfTheSameItemsWriteOneCopy() = runBlocking {
        val ids = add("+919800000001" to "one")
        assertTrue(library.deleteMessages(ids).ok)
        val binned = library.binPage(null, 10).rows.map { it.binId }
        List(2) { async(Dispatchers.IO) { library.restore(binned) } }.awaitAll()
        assertEquals(1, inStore())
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

    @Test fun thePhoneBookIsByNameOnceANumberWithItsStars() {
        fx.people.people += mapOf("+919000000118" to "Amma", "090000 00118" to "Amma", "+919000000155" to "meera", "+919000000146" to "Asha")
        fx.people.starred += "+919000000155"
        val book = library.phoneBook()
        assertEquals(listOf("Amma", "Asha", "meera"), book.map { it.name }.distinct())
        assertEquals(listOf("meera"), book.filter { it.favourite }.map { it.name })
        // The chat's own colour, however the number is written in the phone book.
        assertEquals("+919000000155".hashCode().toLong(), book.single { it.name == "meera" }.colorSeed)
        assertEquals(listOf("meera"), library.searchContacts("MEE").map { it.name })
        assertEquals(listOf("Asha"), library.searchContacts("00146").map { it.name })
    }

    @Test fun someoneBlockedWithoutAChatCanBeUnblocked() = runBlocking {
        fx.db.state().put(com.grs.sms.data.SenderFlagEntity("+919000000177", blocked = true, changedAt = 1))
        assertEquals(1L, library.counts().blocked)
        assertEquals(0L, library.counts().spam)
        assertEquals(0L, library.blockedSenders().single().chatId)
        assertTrue(library.unblock("+919000000177").ok)
        assertEquals(0L, library.counts().blocked)
    }

    @Test fun anExportSaysWhatItWouldHoldAndAReportHidesWhoAndHowMuch() = runBlocking {
        add("VM-NRWYBK-S" to "Rs.2,450.00 debited from A/c XX4821 to Blue Lotus Cafe", "VM-NRWYBK-S" to "482913 is your OTP. Do not share it.", date = 5000)
        add("+919000000118" to "Reached home", date = 9000)
        val info = com.grs.sms.safety.exportInfo(fx.db, fx.store)
        assertEquals(listOf(2L, 1L, 5000L, 9000L), listOf(info.messages, info.otp, info.oldestMs, info.newestMs))

        val bank = fx.db.chats().all().first { it.address == "VM-NRWYBK-S" }.id
        assertEquals("Sender: VM-NRWYBK-S\n###### is your OTP. Do not share it.", com.grs.sms.safety.maskedMessage(fx.db, bank))
        val person = fx.db.chats().all().first { it.address == "+919000000118" }
        assertEquals("Sender: a phone number\nReached home", com.grs.sms.safety.maskedMessage(fx.db, person.id))
        fx.db.chats().update(person.copy(contactName = "Amma"))
        assertNull(com.grs.sms.safety.maskedMessage(fx.db, person.id))
    }

    @Test fun searchMatchesPrefixesFiltersAndPages() = runBlocking {
        val (bank, shop, friend) = add(
            "VM-NRTHWY-S" to "Rs.2,450.00 debited from A/c XX4821 at BlueKart",
            "VM-BLUKRT-S" to "BlueKart sale at www.bluekart.example",
            "+919800000001" to "Send the address or call me",
        )
        readMoney()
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
        fx.index.setSimLock(chatOf(a), 2)
        val keeps = listOf(CoreKeep(fx.db, fx.index, fx.changes), LibraryKeep { fx.db })
        val saved = keeps.map { it.save().toString() }

        fx.db.clearAllTables()
        val (a2, b2) = add("+919800000001" to "Gate code is 0912", "VM-SHOPZY-S" to "Hello")
        repeat(2) { keeps.zip(saved).forEach { (keep, json) -> keep.restore(org.json.JSONObject(json)) } }

        assertTrue(message(a2)!!.starred)
        assertTrue(fx.db.chats().byId(chatOf(a2))!!.pinned)
        assertEquals(Category.PROMOTIONAL.id, message(b2)!!.category)
        assertEquals(2, fx.db.chats().byId(chatOf(a2))!!.simLock)
        assertEquals(listOf("gate"), library.searchHistory())
    }

    @Test fun analyticsCountsParcelsReceivedAndLate() = runBlocking {
        val day = 24 * 60 * 60 * 1000L
        val today = java.time.Instant.ofEpochMilli(fx.clock).atZone(java.time.ZoneId.systemDefault()).toLocalDate().toEpochDay()
        val sql = fx.db.openHelper.writableDatabase
        fun add(id: Long, state: Int, expected: Long?, arrived: Long?) {
            parcel(id, "SW$id")
            val steps = arrived?.let { "7:$it:1" }.orEmpty()
            sql.execSQL("UPDATE parcel SET state = $state, expected_day = ${expected ?: "NULL"}, steps = '$steps' WHERE id = $id")
        }
        add(1, 2, today - 2, fx.clock - day) // came a day late
        add(2, 2, today, fx.clock) // on time
        add(3, 0, today - 1, null) // still on the way
        add(4, 0, today, null) // due today
        add(5, 3, today - 30, null) // went quiet long ago
        add(6, 2, today - 41, fx.clock - 40 * day) // before the period
        add(7, 2, today, null) // marked as delivered by the user, no text says so
        sql.execSQL("UPDATE parcel SET status = ${ParcelStatus.DELIVERED.id}, status_ms = ${fx.clock} WHERE id = 7")
        add(8, 0, today - 1, null) // cancelled, still shown until the end of the day
        sql.execSQL("UPDATE parcel SET status = ${ParcelStatus.CANCELLED.id} WHERE id = 8")
        val data = library.analytics(fx.clock - 7 * day, "day", 0, 0, null, null)
        assertEquals(3L, data.parcels)
        assertEquals(2L, data.late)
    }

    private fun at(month: Int, day: Int, hour: Int) =
        java.time.LocalDateTime.of(2027, month, day, hour, 30).atZone(java.time.ZoneId.systemDefault()).toInstant().toEpochMilli()

    private fun change(id: Long, set: String) = fx.db.openHelper.writableDatabase.execSQL("UPDATE message SET $set WHERE id = $id")

    private fun numbers(chip: Chip? = null, sim: Int? = null, previousFrom: Long = at(2, 1, 0)) =
        Library(fx.context, fx.db, fx.index, fx.store, fx.contacts, { 0 }, { false }, now = { fx.clock }, slots = { mapOf(7 to 1, 9 to 2) })
            .analytics(at(3, 1, 0), "day", previousFrom, at(2, 9, 0), chip, sim)

    @Test fun analyticsCountsThePeriodByCategoryAndSim() = runBlocking {
        val (old) = add("+919800000001" to "before", date = at(1, 20, 9))
        val (last) = add("+919800000001" to "last month", date = at(2, 3, 9))
        // 1 March 2027 is a Monday, 7 March a Sunday.
        val (a) = add("+919800000001" to "monday", date = at(3, 1, 10))
        val (b) = add("VM-SHOPZY-P" to "sunday", date = at(3, 7, 23))
        val (c) = add("+919800000001" to "my reply", date = at(3, 7, 12))
        listOf(old, last, a, c).forEach { change(it, "category = ${Category.PERSONAL.id}, sub_id = 7, is_otp = 0, scam = 0, read = 1") }
        change(b, "category = ${Category.PROMOTIONAL.id}, sub_id = 9, read = 0, scam = 1, kind = 1, is_otp = 1")
        change(c, "incoming = 0, state = 3")

        val all = numbers()
        assertEquals(listOf(2L, 1L, 1L, 1L, 1L, 1L), listOf(all.received, all.sent, all.unread, all.scams, all.media, all.codes))
        assertEquals(1L, all.previous)
        assertEquals(1L, all.hours[10])
        assertEquals(1L, all.hours[23])
        assertEquals(2L, all.hours.sum())
        assertEquals(listOf(1L, 0L, 0L, 0L, 0L, 0L, 1L), all.weekdays)
        assertEquals(2, all.days.size)

        val personal = numbers(chip = Chip.PERSONAL)
        assertEquals(listOf(1L, 1L, 0L), listOf(personal.received, personal.sent, personal.scams))
        assertEquals(setOf(Chip.PERSONAL, Chip.PROMOTIONAL), personal.chips.map { it.chip }.toSet())
        assertEquals(1, personal.top.size)

        val second = numbers(sim = 2)
        assertEquals(listOf(1L, 0L), listOf(second.received, second.sent))
        assertEquals(0L, second.previous)
        assertEquals(listOf(Chip.PROMOTIONAL), second.chips.map { it.chip })

        assertNull(numbers(previousFrom = at(1, 1, 0)).previous)
    }

    @Test fun analyticsLeavesBlockedChatsOut() = runBlocking {
        add("+919800000001" to "long ago", date = at(1, 20, 9))
        add("+919800000001" to "kept", date = at(3, 1, 10))
        val (gone) = add("VM-SHOPZY-P" to "blocked", date = at(3, 1, 11))
        add("VM-SHOPZY-P" to "blocked before", date = at(2, 3, 11))
        fx.db.openHelper.writableDatabase.execSQL("UPDATE chat SET place = ${com.grs.sms.data.Place.BLOCKED} WHERE id = ${chatOf(gone)}")
        val all = numbers()
        assertEquals(listOf(1L, 1L, 1L), listOf(all.received, all.hours.sum(), all.chips.sumOf { it.count }))
        assertEquals(listOf(1L, 1L), listOf(all.days.sumOf { it.count }, all.top.size.toLong()))
        assertEquals(0L, all.previous)
    }

    @Test fun aWeekOverNewYearIsOneBar() = runBlocking {
        // 28 December 2026 is a Monday, 4 January 2027 the next one.
        val monday = at(1, 4, 9) - 7 * 24 * 60 * 60 * 1000L
        add("+919800000001" to "monday", date = monday)
        add("+919800000001" to "friday", date = at(1, 1, 9))
        add("+919800000001" to "next monday", date = at(1, 4, 0))
        val weeks = library.analytics(monday - 1, "week", 0, 0, null, null).days
        assertEquals(listOf(monday to 2L, at(1, 4, 0) to 1L), weeks.map { it.startMs to it.count })
    }

    @Test fun analyticsAnswersInTimeOnTwentyThousandMessages() = runBlocking {
        val rows = (1..20_000).map { fx.row(it.toLong(), "+9198000${10_000 + it % 200}", "hello $it", at(1, 1, 0) + it * 300_000L) }
        rows.chunked(2000).forEach { fx.index.add(it) }
        // A year, so that every row is in the period.
        fun year() = library.analytics(at(1, 1, 0), "month", at(1, 1, 0) - 1, at(1, 1, 0), null, null)
        year()
        val start = System.nanoTime()
        val data = year()
        val ms = (System.nanoTime() - start) / 1_000_000
        println("analytics: $ms ms, ${data.received}")
        assertTrue("$ms ms", ms < 500) // Loose for a busy machine; the print says what it takes.
    }

    @Test fun searchByBankTheWayTheMoneyScreensNameIt() = runBlocking {
        val (hdfc, other) = add(
            "VM-HDFCBK-S" to "Rs.300.00 debited from A/c XX4821 at BlueKart", "VM-ABCDEF-S" to "Rs.200.00 debited from A/c XX1111 at BlueKart",
        )
        add("+919800000001" to "My HDFC Bank card")
        readMoney()
        fun ids(bank: String) = library.search(query().copy(bank = bank), null, 10).messages.map { it.id }
        assertEquals(listOf("ABCDEF", "HDFC Bank"), library.searchBanks())
        assertEquals(listOf(hdfc), ids("HDFC Bank"))
        assertEquals(listOf(other), ids("ABCDEF"))
        // "Set bank" for an unknown header.
        fx.db.money().put(com.grs.sms.money.MoneySetEntity(com.grs.sms.money.MoneySetEntity.BANK, "ABCDEF", "HDFC Bank"))
        assertEquals(setOf(hdfc, other), ids("HDFC Bank").toSet())
        assertEquals(listOf("HDFC Bank"), library.searchBanks())
    }

    @Test fun searchByTrackingIdIgnoresCaseSpacesAndHyphens() = runBlocking {
        val (mine, _, loose) = add(
            "VM-SWFTEX-S" to "Your parcel has shipped", "VM-SWFTEX-S" to "Another parcel has shipped", "+919800000001" to "SW0009-8811",
        )
        parcel(1, "SW00098811", mine)
        fun ids(id: String) = library.search(query().copy(tracking = id), null, 10).messages.map { it.id }
        assertEquals(listOf(mine), ids("sw00 098-811"))
        assertEquals(listOf(mine), ids("98811"))
        assertTrue(ids("SW000988119").isEmpty())
        assertTrue(loose > 0)
    }

    private fun parcel(id: Long, tracking: String, vararg messages: Long) {
        val sql = fx.db.openHelper.writableDatabase
        sql.execSQL(
            "INSERT INTO parcel(id, state, status, status_ms, last_ms, closed_ms, food, return_pickup, linked_by, tracking, steps, maybe, asked) " +
                "VALUES($id, 0, 0, 0, 0, 0, 0, 0, 0, '$tracking', '', '', 0)",
        )
        messages.forEach { sql.execSQL("INSERT INTO parcel_text(message_id, address, country, is_contact, parcel_id, seen) VALUES($it, '', 'IN', 0, $id, 1)") }
    }

    @Test fun searchAnswersInTimeOnTwentyThousandMessages() = runBlocking {
        val rows = (1..20_000).map {
            fx.row(it.toLong(), "VM-BNK${'A' + it % 20}-S", "Rs.${it % 9000}.00 debited from A/c XX4821 at BlueKart message $it", 1_700_000_000_000 + it * 1000L)
        }
        rows.chunked(2000).forEach { fx.index.add(it) }
        readMoney()
        // The slowest mix: as many texts again that name an amount and are no transaction.
        val chatter = (1..20_000).map { fx.row(100_000L + it, "+9198000${10_000 + it % 50}", "Send me Rs ${it % 9000} please", 1_600_000_000_000 + it * 1000L) }
        chatter.chunked(2000).forEach { fx.index.add(it) }
        (1..2_000).forEach { parcel(it.toLong(), "SW${100_000 + it}", *LongArray(10) { n -> (it - 1) * 10L + n + 1 }) }
        library.search(query("blue"), null, 30)
        val filters = listOf(query().copy(bank = "BNKA"), query().copy(tracking = "sw10-0"))
        for (q in listOf(query("blue"), query("mess 19999"), query(from = 100.0, to = 200.0)) + filters) {
            val start = System.nanoTime()
            val found = library.search(q, null, 30)
            val ms = (System.nanoTime() - start) / 1_000_000
            println("search '${q.text}' ${q.amountFrom}: $ms ms, ${found.total}")
            assertTrue("$ms ms", ms < if (q.amountFrom != null || q.bank != null || q.tracking != null) 150 else 1000)
            assertTrue(found.total!! > 0)
        }
    }

    private companion object {
        val MMS = setOf("date", "date_sent", "msg_box", "read", "seen", "sub_id", "m_type", "sub", "sub_cs", "m_size", "exp", "thread_id")
        val PART = setOf("mid", "ct", "text", "cl", "name")
    }
}
