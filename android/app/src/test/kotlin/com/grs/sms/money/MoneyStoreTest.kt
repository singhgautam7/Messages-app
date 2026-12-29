package com.grs.sms.money

import androidx.room.Room
import androidx.test.core.app.ApplicationProvider
import com.grs.sms.Category
import com.grs.sms.data.ChatEntity
import com.grs.sms.data.Db
import com.grs.sms.data.DerivedRow
import com.grs.sms.data.MessageEntity
import com.grs.sms.data.Place
import java.time.LocalDate
import java.time.ZoneId
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

private val ZONE = ZoneId.of("Asia/Kolkata")
private fun at(month: Int, day: Int, hour: Int = 12) = LocalDate.of(2027, month, day).atTime(hour, 0).atZone(ZONE).toInstant().toEpochMilli()

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class MoneyStoreTest {
    private val db = Room.inMemoryDatabaseBuilder(ApplicationProvider.getApplicationContext(), Db::class.java).allowMainThreadQueries().build()
    private var clock = at(1, 8)
    private val store = MoneyStore(db, { clock }, { ZONE })
    private var changes = 0
    private val api = MoneyApiImpl(ApplicationProvider.getApplicationContext(), store, db, { changes++ }, Dispatchers.Unconfined)
    private val chat = db.chats().insert(ChatEntity(senderKey = "NRWBNK", address = "VM-HDFCBK-S", type = 2))

    @After
    fun close() = db.close()

    private fun add(body: String, time: Long, address: String = "VM-HDFCBK-S", category: Category = Category.TRANSACTIONS, print: Long = body.hashCode() + time): DerivedRow {
        val m = MessageEntity(
            kind = 0, providerId = db.messages().count() + 1L, chatId = chat, dateMs = time, sentMs = 0, incoming = true, subId = 1, read = true,
            category = category.id, rule = 0, sortVersion = 1, isOtp = false, scam = false, fingerprint = print, state = 0,
        )
        val row = DerivedRow(m.copy(id = db.messages().insert(m)), address, "NRWBNK", body, false, "IN")
        db.runInTransaction { store.update(listOf(row)) }
        store.settle()
        return row
    }

    private fun debit(amount: String, to: String, time: Long, ref: Int = amount.hashCode()) =
        add("Rs.$amount debited from A/c XX4821 to $to by UPI. Ref 7008$ref. Avl Bal Rs.46,210.00", time)

    private fun home() = runBlocking { api.home(0) }

    @Test
    fun totalsBanksAndOrdinaryNumbers() = runBlocking {
        debit("2,450.00", "Blue Lotus Cafe", at(1, 8, 9))
        add("Rs.85,000.00 credited to A/c XX4821 by salary.", at(1, 1))
        // A friend's text is not money.
        add("Rs.500.00 debited from A/c XX4821 to you", at(1, 8, 10), address = "+919800000001")
        val h = home()
        assertEquals(245_000L, h.totals.single().out)
        assertEquals(8_500_000L, h.totals.single().inn)
        val bank = h.banks.single()
        assertEquals("HDFC Bank", bank.name)
        assertEquals("4821", bank.accounts.single().ending)
        assertEquals(4_621_000L, bank.accounts.single().balance!!.amount)
        val page = api.rows("HDFC Bank", "4821", true, com.grs.sms.channel.money.MoneyFilter.ALL, null)
        assertEquals(listOf("Blue Lotus Cafe"), page.rows.take(1).map { it.merchant })
        assertEquals(2, page.rows.size)
        assertEquals(245_000L, page.rows.first().monthTotals.single().out)
    }

    @Test
    fun editsExcludeAndUndoSurviveReadingAgain() = runBlocking {
        val row = debit("2,450.00", "Blue Lotus Cafe", at(1, 8, 9))
        val id = row.message.id
        assertTrue(api.setExcluded(id, true))
        assertTrue(home().totals.isEmpty())
        api.undo()
        assertEquals(245_000L, home().totals.single().out)
        api.setExcluded(id, true)
        db.runInTransaction { store.update(listOf(row)) }
        store.settle()
        assertTrue(home().totals.isEmpty())
        api.setExcluded(id, false)
        api.edit(id, com.grs.sms.channel.money.MoneyEdit(amount = 62_000, renameAll = true, merchant = "Corner Store"))
        val d = api.details(id)!!
        assertEquals(62_000L, d.row.amount)
        assertEquals("Corner Store", d.row.merchant)
        api.undo()
        assertEquals("Blue Lotus Cafe", api.details(id)!!.row.merchant)
        assertEquals(245_000L, api.details(id)!!.row.amount)
        assertTrue(changes > 0)
    }

    @Test
    fun blockedChatsLeaveAndTheBinKeeps() = runBlocking {
        val row = debit("100.00", "Cafe", at(1, 8, 9))
        db.chats().update(db.chats().byId(chat)!!.copy(place = Place.BLOCKED))
        assertTrue(home().empty)
        db.chats().update(db.chats().byId(chat)!!.copy(place = Place.NORMAL))
        assertNotNull(api.label(row.message.id))
        // Deleted to the Recycle bin: still counted. Gone for good: gone.
        db.library().insert(com.grs.sms.library.BinEntity(0, 1, 0, "{}", "NRWBNK", "", 2, null, false, "Rs.100", false, row.message.dateMs, 0))
        db.messages().delete(row.message.id)
        db.runInTransaction { store.prune() }
        store.settle()
        val d = api.details(row.message.id)!!
        assertTrue(d.row.inBin)
        assertEquals("Rs.100", d.body)
        db.openHelper.writableDatabase.execSQL("DELETE FROM bin")
        db.runInTransaction { store.prune() }
        store.settle()
        assertNull(api.details(row.message.id))
    }

    @Test
    fun aCardBillLeftOutCanBeCounted() = runBlocking {
        val paid = add("Rs.9,200.00 debited from A/c XX4821 towards credit card XX2291.", at(1, 2))
        assertTrue(home().totals.isEmpty())
        api.setExcluded(paid.message.id, false)
        assertEquals(920_000L, home().totals.single().out)
        api.undo()
        assertTrue(home().totals.isEmpty())
    }

    @Test
    fun severalRowsMoveTogetherAndOneUndoBringsThemBack() = runBlocking {
        val a = debit("100.00", "Cafe", at(1, 8, 9))
        val b = add("Rs.200.00 debited from A/c XX4821 to Shop by UPI. Ref 111222333.", at(1, 7))
        api.moveRows(listOf(a.message.id, b.message.id), "7777")
        assertEquals(listOf("7777"), home().banks.single().accounts.map { it.ending })
        api.undo()
        assertEquals(listOf("4821"), home().banks.single().accounts.map { it.ending })
    }

    @Test
    fun eitherSideCanLinkAPairAgain() = runBlocking {
        val out = add("Rs.9,200.00 debited from A/c XX4821 towards credit card XX2291.", at(1, 2))
        val into = add("Payment of Rs.9,200.00 received on your HDFC Bank credit card XX2291.", at(1, 2, 13))
        val (x, y) = out.message.id to into.message.id
        assertEquals(y, api.details(x)!!.links.single().id)
        api.setUnlinked(x, y, true)
        // The side that did not unlink offers it too.
        assertTrue(api.details(y)!!.links.single { it.id == x }.unlinked)
        api.setUnlinked(y, x, false)
        assertTrue(api.details(x)!!.links.none { it.unlinked })
        assertTrue(api.details(y)!!.links.none { it.unlinked })
        api.undo()
        assertTrue(api.details(x)!!.links.single().unlinked)
    }

    @Test
    fun accountFixesAndBackup() = runBlocking {
        debit("100.00", "Cafe", at(1, 8, 9))
        add("Rs.200.00 debited from A/c XX9999 to Shop by UPI. Ref 111222333.", at(1, 7))
        api.mergeAccounts("HDFC Bank", "9999", "4821")
        assertEquals(listOf("4821"), home().banks.single().accounts.map { it.ending })
        assertEquals(listOf("9999"), home().banks.single().accounts.single().merged)
        api.unmergeAccounts("HDFC Bank", "4821")
        assertEquals(2, home().banks.single().accounts.size)
        api.hideAccount("HDFC Bank", "9999", true)
        assertEquals(10_000L, home().totals.single().out)
        val saved = store.save()
        db.openHelper.writableDatabase.execSQL("DELETE FROM money_set")
        store.changed()
        assertEquals(30_000L, home().totals.single().out)
        store.restore(saved)
        assertEquals(10_000L, home().totals.single().out)
    }

    @Test
    fun aBillIsRemindedOnceTheDayBeforeAndNeverWhenPast() {
        val due = { clock = at(1, 8); add("City Power bill of Rs.1,240 is due on 14-Jan-27. Pay now.", at(1, 8), "VM-CTYPWR-S", Category.OTHERS) }
        due()
        fun pending() = store.reminders(bills = true, travel = true, dueMinute = 600)
        val one = pending().single()
        assertEquals(at(1, 13, 10), one.atMs)
        assertTrue(one.title, one.title.endsWith("due tomorrow") || one.title.endsWith("due today"))
        assertTrue(store.reminders(bills = false, travel = true, dueMinute = 600).isEmpty())
        clock = at(1, 13, 11)
        store.reminded(pending().single().key)
        assertTrue(pending().isEmpty())
        db.openHelper.writableDatabase.execSQL("DELETE FROM money_set")
        store.changed()
        // Read for the first time long after: nothing.
        clock = at(2, 1)
        assertTrue(pending().isEmpty())
    }

    @Test
    fun settingUpDoesNotRemindOfWhatTheHistoryAlreadyHeld() {
        fun bill(name: String, day: Int, sent: Long, amount: String = "1,240") =
            add("$name bill of Rs.$amount is due on $day-Jan-27. Pay now.", sent, "VM-CTYPWR-S", Category.OTHERS)
        bill("City Power", 14, at(1, 8))
        bill("City Water", 20, at(1, 8))
        add("PNR 4512345678, Train 12952 NDLS-BCT, DOJ 14-01-27, dep 16:25. Ticket confirmed.", at(1, 8), "VM-IRCTCI-S", Category.OTHERS)
        // Set up at 7 PM the day before: both moments, 10 AM and 6 PM, have passed.
        val setUp = at(1, 13, 19)
        clock = setUp
        fun due() = store.reminders(bills = true, travel = true, dueMinute = 600, readAt = setUp).filter { it.atMs <= clock }
        assertTrue(due().isEmpty())
        // A bill that comes after setting up still reminds at once, and one from before it on its day.
        clock = at(1, 13, 20)
        bill("City Gas", 14, clock, "615")
        assertEquals(1, due().size)
        store.reminded(due().single().key)
        clock = at(1, 19, 10)
        assertTrue(due().single().text, "20 Jan" in due().single().text)
    }

    @Test
    fun aTripIsRemindedTheEveningBefore() {
        add("PNR 4512345678, Train 12952 NDLS-BCT, DOJ 15-01-27, dep 16:25. Ticket confirmed.", at(1, 8), "VM-IRCTCI-S", Category.OTHERS)
        val one = store.reminders(bills = true, travel = true, dueMinute = 600).single()
        assertEquals(at(1, 14, 18), one.atMs)
        assertTrue(one.text, "12952" in one.text && "4:25 PM" in one.text)
    }

    @Test
    fun lineWithoutTheDatabaseIsQuick() {
        val body = "Rs.1,85,799.50 debited from A/c XX4821 to Blue Lotus Cafe by UPI. Ref 700812450913."
        val line = MoneyLines.line("VM-HDFCBK-S", body, at(1, 8), "IN")!!
        assertEquals("₹1,85,799.50", line.amount)
        assertEquals("XX4821", line.account)
        assertEquals("UPI", line.means)
        repeat(200) { MoneyLines.line("VM-HDFCBK-S", body, at(1, 8), "IN") }
        val start = System.nanoTime()
        repeat(100) { MoneyLines.line("VM-HDFCBK-S", body, at(1, 8), "IN") }
        val each = (System.nanoTime() - start) / 100 / 1_000_000.0
        println("line: $each ms")
        assertTrue("$each ms", each < 5)
        assertNull(MoneyLines.line("VM-HDFCBK-S", "Your OTP is 123456", at(1, 8), "IN"))
    }

    @Test
    fun eightThousandTransactionsUnder300Ms() {
        val names = listOf("Blue Lotus Cafe", "BlueKart", "City Power", "Corner Store", "StreamBox")
        db.runInTransaction {
            val rows = (0 until 8000).map { i ->
                val time = at(1, 8) - i * 3_600_000L
                val body = if (i % 9 == 0) "Refund of Rs.${100 + i % 400}.00 from ${names[i % 5]} credited to A/c XX4821."
                else "Rs.${100 + i % 400}.00 debited from A/c XX${4821 + i % 3} to ${names[i % 5]} by UPI. Ref ${7_000_000_000 + i}. Avl Bal Rs.${50_000 - i}.00"
                val m = MessageEntity(
                    kind = 0, providerId = i + 1L, chatId = chat, dateMs = time, sentMs = 0, incoming = true, subId = 1, read = true,
                    category = Category.TRANSACTIONS.id, rule = 0, sortVersion = 1, isOtp = false, scam = false, fingerprint = i.toLong(), state = 0,
                )
                DerivedRow(m.copy(id = db.messages().insert(m)), "VM-HDFCBK-S", "NRWBNK", body, false, "IN")
            }
            store.update(rows)
        }
        store.settle()
        assertEquals(8000, store.snap().rows.size)
        // Warm, as in an app that has been running: the best of three.
        val best = (1..3).minOf {
            store.changed()
            val start = System.nanoTime()
            store.snap()
            (System.nanoTime() - start) / 1_000_000
        }
        println("snapshot of 8,000: $best ms")
        var start = System.nanoTime()
        home()
        println("home: ${(System.nanoTime() - start) / 1_000_000} ms")
        assertTrue("$best ms", best < 300)
    }
}
