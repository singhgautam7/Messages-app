package com.grs.sms.mms

import android.Manifest
import android.app.Activity
import android.app.PendingIntent
import android.content.ContentProvider
import android.content.ContentValues
import android.content.pm.ProviderInfo
import android.database.Cursor
import android.net.Uri
import android.os.ParcelFileDescriptor
import android.telephony.SubscriptionManager
import com.grs.sms.data.Kind
import com.grs.sms.data.MmsState
import com.grs.sms.receive.Harness
import com.grs.sms.store.FakeTelephony
import com.grs.sms.system.Sims
import java.io.ByteArrayOutputStream
import java.io.File
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import kotlin.random.Random
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.robolectric.shadows.ShadowContentResolver
import org.robolectric.shadows.ShadowSubscriptionManager.SubscriptionInfoBuilder

/** The parts of Android's MMS provider that a download writes to, over the same tables as [FakeTelephony]. */
class FakeMms(private val fake: FakeTelephony, private val dir: File) : ContentProvider() {
    override fun onCreate() = true

    init {
        for (column in listOf("ct_l TEXT", "tr_id TEXT", "m_cls TEXT", "v INTEGER", "ct_t TEXT", "m_id TEXT")) fake.db.execSQL("ALTER TABLE mms ADD $column")
        for (column in listOf("seq INTEGER", "cid TEXT", "chset INTEGER")) fake.db.execSQL("ALTER TABLE part ADD $column")
        fake.db.execSQL("ALTER TABLE addr ADD charset INTEGER")
    }

    override fun insert(uri: Uri, values: ContentValues?): Uri {
        fake.fail?.let { throw it }
        val path = uri.pathSegments
        return when (path.last()) {
            "addr" -> uri.also { fake.db.insertOrThrow("addr", null, ContentValues(values).apply { put("msg_id", path[0].toLong()) }) }
            "part" -> Uri.parse("content://mms/part/" + fake.db.insertOrThrow("part", null, ContentValues(values).apply { put("mid", path[0].toLong()) }))
            else -> Uri.parse("content://mms/" + fake.db.insertOrThrow("mms", null, values))
        }
    }

    override fun delete(uri: Uri, selection: String?, args: Array<String>?): Int {
        val path = uri.pathSegments
        return if (path.getOrNull(1) == "part") fake.db.delete("part", "mid = ${path[0]}", null) else fake.delete(uri, selection, args)
    }

    override fun openFile(uri: Uri, mode: String): ParcelFileDescriptor {
        val id = uri.lastPathSegment!!.toLong()
        if (!mode.startsWith("w")) return fake.openFile(uri, mode)
        val file = File(dir, "part$id").also { fake.files[id] = it }
        return ParcelFileDescriptor.open(file, ParcelFileDescriptor.MODE_WRITE_ONLY or ParcelFileDescriptor.MODE_CREATE or ParcelFileDescriptor.MODE_TRUNCATE)
    }

    override fun query(uri: Uri, p: Array<String>?, s: String?, a: Array<String>?, o: String?): Cursor? = fake.query(uri, p, s, a, o)
    override fun update(uri: Uri, v: ContentValues?, s: String?, a: Array<String>?) = fake.update(uri, v, s, a)
    override fun getType(uri: Uri): String? = null
}

private class Wsp {
    private val out = ByteArrayOutputStream()
    fun b(vararg v: Int) = apply { v.forEach { out.write(it) } }
    fun text(s: String) = apply { out.write(s.toByteArray()); out.write(0) }
    fun raw(v: ByteArray) = apply { out.write(v) }
    fun uint(v: Int) = apply {
        for (shift in 28 downTo 7 step 7) if (v ushr shift != 0) out.write((v ushr shift and 0x7f) or 0x80)
        out.write(v and 0x7f)
    }
    fun sized(v: ByteArray) = apply { if (v.size < 31) out.write(v.size) else b(31).uint(v.size); raw(v) }
    fun part(type: ByteArray, data: ByteArray) = apply {
        val headers = Wsp().sized(type).bytes()
        uint(headers.size).uint(data.size).raw(headers).raw(data)
    }
    fun bytes(): ByteArray = out.toByteArray()
}

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class DownloaderTest {
    private val h = Harness()
    private val context = h.context
    private val fetched = mutableListOf<Int>()
    private val replies = mutableListOf<ByteArray>()
    private var roaming = false
    private val kept = mutableListOf<String>()

    init {
        // FileProvider remembers the first cache folder, and every test has its own.
        androidx.core.content.FileProvider::class.java.getDeclaredField("sCache")
            .apply { isAccessible = true }.let { (it.get(null) as MutableMap<*, *>).clear() }
        val mms = FakeMms(h.f.fake, context.cacheDir)
        mms.attachInfo(context, ProviderInfo().apply { authority = "mms" })
        ShadowContentResolver.registerProviderInternal("mms", mms)
        h.f.clock = 1_700_000_000_000
    }

    private val downloader = Downloader(
        context, h.f.store, h.f.db, h.f.index, h.notifier, h.settings, Sims(context),
        roaming = { roaming },
        fetch = { subId, _, _, _: PendingIntent -> fetched += subId },
        transmit = { _, uri -> replies += context.cacheDir.resolve("mms/${uri.lastPathSegment}").readBytes() },
        io = Dispatchers.Unconfined,
        now = { h.f.clock },
        keepText = { m, done -> kept += m.body; done() },
        plan = {},
    )

    private fun from(number: String) = Wsp().b(0x80).text("$number/TYPE=PLMN").bytes()

    private fun notice(id: String = "abc", expiry: Int = 0x70) = Wsp()
        .b(0x8C, 0x82, 0x98).text("T1").b(0x8D, 0x92)
        .b(0x89).sized(from("+919800000000"))
        .b(0x8A, 0x80).b(0x8E, 2, 0x30, 0x39)
        .b(0x88, 6, 0x80, 4, expiry, 0, 0, 0)
        .b(0x83).text("http://mmsc.example/$id").bytes()

    private val image = ByteArray(300) { it.toByte() }

    private fun retrieved(to: List<String> = listOf("+919811111111"), text: String? = "hello there"): ByteArray {
        val w = Wsp().b(0x8C, 0x84, 0x98).text("T2").b(0x8D, 0x92).b(0x85, 4, 0x65, 0, 0, 0)
            .b(0x89).sized(from("+919800000000"))
        to.forEach { w.b(0x97).text("$it/TYPE=PLMN") }
        w.b(0x84, 0xB3).uint(if (text == null) 1 else 2)
        text?.let { w.part(Wsp().b(0x83, 0x81, 0xEA, 0x85).text("t.txt").bytes(), it.toByteArray()) }
        w.part(Wsp().b(0x9E, 0x85).text("p.jpg").bytes(), image)
        return w.bytes()
    }

    private fun push(pdu: ByteArray, subId: Int = 1) {
        val done = CountDownLatch(1)
        downloader.received(pdu, subId) { done.countDown() }
        assertTrue(done.await(10, TimeUnit.SECONDS))
    }

    private fun rows() = h.f.fake.db.rawQuery("SELECT * FROM mms", null).use { it.count }
    private fun message() = h.f.db.messages().lights(Kind.MMS).single().let { h.f.db.messages().byId(it.id)!! }

    private fun finish(pdu: ByteArray?, result: Int = Activity.RESULT_OK, http: Int = 0, attempt: Int = 0, auto: Boolean = true) = runBlocking {
        val id = message().providerId
        pdu?.let { context.cacheDir.resolve("mms").apply { mkdirs() }.resolve("$id.pdu").writeBytes(it) }
        downloader.finished(id, result, http, auto, attempt)
    }

    @Test fun noticeIsStoredAnnouncedAndFetched() {
        push(notice())
        assertEquals(1, rows())
        assertEquals("Picture message", h.text(h.only))
        assertEquals(MmsState.DOWNLOADING, message().mmsState)
        assertEquals(listOf(1), fetched)
    }

    @Test fun downloadKeepsTheMessageAndAcknowledges() {
        push(notice())
        val id = message().id
        finish(retrieved())
        assertEquals(id, message().id)
        assertEquals(MmsState.READY, message().mmsState)
        assertEquals("hello there", h.f.db.messages().body(id))
        assertEquals(listOf("hello there"), h.lines)
        assertEquals(1, rows())
        val part = h.f.fake.db.rawQuery("SELECT _id FROM part WHERE ct = 'image/jpeg'", null).use { it.moveToFirst(); it.getLong(0) }
        assertArrayEquals(image, h.f.fake.files.getValue(part).readBytes())
        // NotifyResp, retrieved.
        assertEquals(0x83.toByte(), replies.single()[1])
    }

    @Test fun aGroupMovesToItsOwnChat() {
        push(notice())
        val before = message().chatId
        finish(retrieved(to = listOf("+919811111111", "+919822222222")))
        assertTrue(message().chatId != before)
        assertEquals("+919800000000", message().author)
        assertEquals(1, h.shown.size)
        assertEquals(1, h.f.db.chats().summaries().count { it.category == 0 })
    }

    @Test fun pictureOnly() {
        push(notice())
        finish(retrieved(text = null))
        assertEquals(MmsState.READY, message().mmsState)
        assertEquals("Picture message", h.text(h.only))
    }

    @Test fun failureRetriesOnceThenKeepsTheRow() {
        push(notice())
        finish(null, result = 4)
        assertEquals(2, fetched.size)
        finish(null, result = 4, attempt = 1)
        assertEquals(MmsState.FAILED, message().mmsState)
        assertEquals(39, message().error)
        assertEquals("Picture message. Couldn't download.", h.text(h.only))
        assertEquals(1, rows())
        assertTrue(replies.isEmpty())
    }

    @Test fun downloadButtonAfterFailureAndPressedTwice() = runBlocking {
        h.settings.set("mms.autoDownload", false)
        push(notice())
        assertEquals(0, fetched.size)
        // Deferred, so the carrier keeps it.
        assertEquals(1, replies.size)
        val id = message().id
        assertTrue(downloader.download(id).ok)
        assertTrue(downloader.download(id).ok)
        assertEquals(1, fetched.size)
        finish(retrieved(), auto = false)
        // Acknowledge.
        assertEquals(0x85.toByte(), replies.last()[1])
        assertTrue(downloader.download(id).ok)
        assertEquals(1, fetched.size)
    }

    @Test fun roamingWaits() {
        roaming = true
        push(notice())
        assertEquals(0, fetched.size)
        assertEquals(MmsState.WAITING, message().mmsState)
    }

    @Test fun expired() = runBlocking {
        push(notice(expiry = 0x10))
        assertEquals(MmsState.EXPIRED, message().mmsState)
        assertEquals(0, fetched.size)
        assertEquals("E-45", downloader.download(message().id).errorId)
        assertEquals(1, rows())
    }

    @Test fun unreadableAndNoSpace() {
        push(notice())
        finish(byteArrayOf(1, 2, 3))
        assertEquals(46, message().error)
        h.f.fake.fail = RuntimeException("disk")
        // Reads fail too, so nothing changes and nothing is acknowledged.
        runCatching { finish(retrieved()) }
        h.f.fake.fail = null
        assertEquals(1, rows())
        assertTrue(replies.isEmpty())
    }

    @Test fun aDownloadWithNoResultFails() = runBlocking {
        push(notice())
        downloader.run(h.f.clock)
        assertEquals(MmsState.DOWNLOADING, message().mmsState)
        h.f.clock += 5 * 60_000
        downloader.run(h.f.clock)
        assertEquals(MmsState.FAILED, message().mmsState)
        assertEquals(null, downloader.next())
    }

    @Test fun anUnreadableNoticeIsKeptAsAMessage() {
        push(byteArrayOf(0x8C.toByte(), 0x82.toByte(), 1))
        assertEquals(listOf("This message couldn't be opened."), kept)
    }

    @Test fun theSameNoticeTwiceIsOneRow() {
        push(notice())
        push(notice())
        assertEquals(1, rows())
        assertEquals(1, h.f.db.messages().count())
        assertEquals(1, fetched.size)
        assertEquals(1, h.shown.size)
    }

    @Test fun blockedSenderIsDownloadedQuietly() {
        h.block("+919800000000")
        push(notice())
        finish(retrieved())
        assertEquals(0, h.shown.size)
        assertEquals(MmsState.READY, message().mmsState)
    }

    @Test fun aSimThatIsNotInThePhone() {
        shadowOf(context).grantPermissions(Manifest.permission.READ_PHONE_STATE)
        shadowOf(context.getSystemService(SubscriptionManager::class.java))
            .setActiveSubscriptionInfos(SubscriptionInfoBuilder.newBuilder().setId(1).setSimSlotIndex(0).buildSubscriptionInfo())
        push(notice(), subId = 9)
        assertEquals(0, fetched.size)
        assertEquals(42, message().error)
    }

    @Test(timeout = 60_000) fun hostileBytesNeverCrash() {
        val random = Random(1)
        repeat(60) { i ->
            val b = if (i % 2 == 0) random.nextBytes(1 + random.nextInt(200)) else notice("x$i").copyOf(1 + random.nextInt(60))
            push(b)
        }
    }

    @Test fun reportsAreNotMessages() {
        push(Wsp().b(0x8C, 0x86, 0x8D, 0x92, 0x8B).text("m1").b(0x97).text("+91980").b(0x85, 4, 0x65, 0, 0, 0, 0x95, 0x81).bytes())
        assertEquals(0, rows())
        assertEquals(0, h.shown.size)
    }

    @Test fun withoutTheRoleNothingIsTouched() {
        h.f.role = false
        push(notice())
        assertEquals(0, rows())
        assertEquals(0, fetched.size)
    }
}
