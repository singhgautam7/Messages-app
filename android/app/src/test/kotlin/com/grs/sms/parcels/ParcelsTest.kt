package com.grs.sms.parcels

import androidx.room.Room
import androidx.test.core.app.ApplicationProvider
import com.grs.sms.Category
import com.grs.sms.channel.parcels.ParcelsAction
import com.grs.sms.channel.parcels.ParcelsState
import com.grs.sms.data.Db
import com.grs.sms.data.DerivedRow
import com.grs.sms.data.Kind
import com.grs.sms.data.MessageEntity
import com.grs.sms.data.MessageText
import com.grs.sms.data.SendState
import java.util.TimeZone
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

private const val HOUR = 3_600_000L
private const val DAY = 24 * HOUR
private const val NOW = 1_800_000_000_000

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class ParcelsTest {
    private val db = Room.inMemoryDatabaseBuilder(ApplicationProvider.getApplicationContext(), Db::class.java).allowMainThreadQueries().build()
    private var clock = NOW
    private var rules = ParcelRules(closeAtOnce = false, foodHours = 4, ask = true, cards = "all")
    private val parcels = Parcels({ db }, { rules }, now = { clock }, zone = { TimeZone.getTimeZone("Asia/Kolkata") })
    private val api = ParcelsApiImpl(db, parcels, settled = {}, withdraw = {}, rules = { rules.cards to rules.ask })
    private var next = 0L

    @After fun close() = db.close()

    private fun row(body: String, at: Long, sender: String = "VM-SWFTEX-S", category: Category = Category.DELIVERY): DerivedRow {
        val id = ++next
        val message = MessageEntity(
            id = id, kind = Kind.SMS, providerId = id, chatId = 1, dateMs = at, sentMs = at, incoming = true, subId = 1, read = false,
            category = category.id, rule = 10, sortVersion = 1, isOtp = false, scam = false, fingerprint = id * 31, state = SendState.RECEIVED,
        )
        db.messages().insert(message)
        db.messages().putText(MessageText(id, body, ""))
        return DerivedRow(message, sender, sender, body, false, "IN")
    }

    private fun feed(vararg rows: DerivedRow) = runBlocking {
        parcels.collect(rows.toList())
        parcels.recompute()
    }

    private fun open() = runBlocking { api.open() }

    private fun shipped(n: String, at: Long) = row("Your parcel with AWB $n has been shipped.", at)
    private fun out(n: String, at: Long) = row("Your parcel with AWB $n is out for delivery today.", at)

    @Test fun idStaysWhenATextIsAdded() {
        feed(shipped("SW000111222", NOW - 2 * DAY), shipped("SW000333444", NOW - 2 * DAY))
        val before = open().associate { it.tracking to it.id }
        feed(out("SW000111222", NOW - HOUR))
        assertEquals(before, open().associate { it.tracking to it.id })
        assertEquals("Out for delivery", open().first { it.tracking == "SW000111222" }.statusText)
    }

    @Test fun orderOfArrivalDoesNotMatter() {
        fun answer() = db.parcels().all().map { it.tracking to it.status }.sortedBy { it.first }
        val rows = listOf(shipped("SW000111222", NOW - 2 * DAY), out("SW000111222", NOW - HOUR), shipped("SW000333444", NOW - DAY))
        rows.forEach { feed(it) }
        val one = answer()
        db.parcels().delete(db.parcels().all())
        db.parcels().drop(rows.map { it.message.id })
        rows.reversed().forEach { feed(it) }
        assertEquals(one, answer())
    }

    @Test fun markedDeliveredAndUndone() = runBlocking {
        feed(out("SW000111222", NOW - HOUR))
        val id = open().single().id
        val token = api.act(id, ParcelsAction.DELIVERED)
        assertEquals(emptyList<Any>(), open())
        val closed = api.closed(null, null, 10).single()
        assertEquals("Delivered", closed.statusText)
        assertEquals(emptyList<Any>(), api.closed(closed.closedMs, closed.id, 10))
        api.undo(token)
        assertEquals(id, open().single().id)
    }

    @Test fun reopenShowsAnAutomaticallyClosedCardAgain() = runBlocking {
        feed(row("Your parcel with AWB SW000111222 has been delivered.", NOW - 3 * DAY))
        val id = api.closed(null, null, 10).single().id
        api.act(id, ParcelsAction.REOPEN)
        assertEquals(id, open().single().id)
    }

    @Test fun quietParcelAsksOnceThenGoesToHistory() = runBlocking {
        feed(shipped("SW000111222", NOW - DAY))
        val asked = ArrayList<Long>()
        parcels.run { id, _ -> asked += id }
        assertTrue(asked.isEmpty())
        clock = parcels.next()!!.also { assertTrue(it > NOW) }
        clock = NOW + 7 * DAY
        repeat(2) { parcels.run { id, _ -> asked += id } }
        assertEquals(1, asked.size)
        assertEquals(ParcelsState.ASKING, open().single().state)
        api.act(asked[0], ParcelsAction.NOT_YET)
        assertEquals(ParcelsState.OPEN, open().single().state)
        clock += 4 * DAY
        parcels.run { id, _ -> asked += id }
        assertEquals(2, asked.size)
        clock = NOW + 30 * DAY
        parcels.run { _, _ -> }
        assertTrue(open().isEmpty())
    }

    @Test fun oldParcelsOfAnImportGoToHistoryWithoutAsking() = runBlocking {
        feed(shipped("SW000111222", NOW - 200 * DAY), shipped("SW000333444", NOW - 40 * DAY), shipped("SW000555666", NOW - 10 * DAY))
        val asked = ArrayList<Long>()
        parcels.run { id, _ -> asked += id }
        assertTrue(asked.isEmpty())
        assertEquals(listOf("SW000555666"), open().map { it.tracking })
        assertEquals(2, api.closed(null, null, 10).size)
    }

    @Test fun aTextSaysItsOwnStepAndOnlyTheNewestIsNews() = runBlocking {
        val first = shipped("SW000111222", NOW - DAY)
        val last = out("SW000111222", NOW - HOUR)
        feed(first, last)
        assertEquals("Shipped", api.line(first.message.id)!!.statusText)
        val news = ParcelLines.read(db, parcels, last.message.id, NOW)!!
        assertTrue(news.isNew)
        assertEquals("Out for delivery", news.line.status)
        assertEquals("today", news.line.expected)
        assertEquals(false, ParcelLines.read(db, parcels, first.message.id, NOW)!!.isNew)
        api.act(news.line.parcelId, ParcelsAction.MUTE)
        assertEquals(null, ParcelLines.read(db, parcels, last.message.id, NOW))
    }

    @Test fun separateAndUndo() = runBlocking {
        feed(shipped("SW000111222", NOW - DAY), row("Your BlueKart order with AWB SW000111222 is out for delivery.", NOW - HOUR, "JD-BLUKRT-S"))
        val id = open().single().id
        val token = api.act(id, ParcelsAction.SEPARATE)
        assertEquals(2, open().size)
        api.undo(token)
        assertEquals(1, open().size)
    }

    @Test fun aDeletedMessageTakesItsParcel() {
        val r = shipped("SW000111222", NOW - DAY)
        feed(r)
        db.messages().delete(r.message.id)
        parcels.prune()
        runBlocking { parcels.recompute() }
        assertTrue(db.parcels().all().isEmpty())
    }

    @Test fun twoThousandTextsUnderASecond() {
        val rows = (0 until 2000).map { shipped("SW${100000000 + it / 4}", NOW - (it % 100) * HOUR) }
        runBlocking { parcels.collect(rows) }
        feed()
        val start = System.nanoTime()
        runBlocking { parcels.recompute() }
        val ms = (System.nanoTime() - start) / 1_000_000
        println("2,000 delivery texts: $ms ms")
        assertTrue("$ms ms", ms < 1000)
    }
}
