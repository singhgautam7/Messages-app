package com.grs.sms.safety

import android.content.ContentProvider
import android.content.ContentValues
import android.content.pm.ProviderInfo
import android.database.Cursor
import android.database.MatrixCursor
import android.net.Uri
import android.os.ParcelFileDescriptor
import com.grs.sms.Category
import com.grs.sms.data.Fixture
import com.grs.sms.data.Kind
import com.grs.sms.data.Place
import com.grs.sms.sim.SimInfo
import com.grs.sms.store.FakeTelephony
import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.PushbackInputStream
import java.util.zip.ZipEntry
import java.util.zip.ZipOutputStream
import kotlinx.coroutines.runBlocking
import org.json.JSONObject
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.shadows.ShadowContentResolver

/** [FakeTelephony] that can also drop a row without saying so, as Android 16 does. */
private class Phone(private val fake: FakeTelephony) : ContentProvider() {
    var refuse: (ContentValues) -> Boolean = { false }
    val batches = mutableListOf<Int>()
    override fun onCreate() = true
    override fun bulkInsert(uri: Uri, values: Array<out ContentValues>): Int {
        batches += values.size
        return values.count { insert(uri, it) != null }
    }
    override fun query(uri: Uri, p: Array<String>?, s: String?, a: Array<String>?, o: String?): Cursor? = fake.query(uri, p, s, a, o)
    override fun insert(uri: Uri, values: ContentValues?): Uri? = if (refuse(values!!)) null else fake.insert(uri, values)
    override fun update(uri: Uri, v: ContentValues?, s: String?, a: Array<String>?) = fake.update(uri, v, s, a)
    override fun delete(uri: Uri, s: String?, a: Array<String>?) = fake.delete(uri, s, a)
    override fun openFile(uri: Uri, mode: String): ParcelFileDescriptor = fake.openFile(uri, mode)
    override fun getType(uri: Uri): String? = null
}

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class BackupTest {
    private val sim = listOf(SimInfo(7, 1, "SIM 1", null))

    private class World(val f: Fixture, val phone: Phone, val backup: Backup)

    /** [writable]: with the columns a restore writes. A phone filled by the fake itself does without. */
    private fun world(writable: Boolean = true): World {
        val f = Fixture()
        if (writable) f.fake.addSendColumns()
        val phone = Phone(f.fake)
        phone.attachInfo(f.context, ProviderInfo().apply { authority = "sms;mms" })
        ShadowContentResolver.registerProviderInternal("sms", phone)
        ShadowContentResolver.registerProviderInternal("mms", phone)
        val core = CoreKeep(f.db, f.index, f.changes)
        val backup = Backup(
            f.context, f.store, f.contacts.keyOf, { listOf(core) }, { emptyMap() }, { _, _ -> }, { sim },
            indexAgain = { if (!f.importer().done()) f.importer().run() else f.sync.reconcile() },
            iterations = 1_000,
        )
        return World(f, phone, backup)
    }

    private fun filled(): World = world(writable = false).apply {
        f.seed(120, senders = 6)
        f.fake.sms("VM-HDFCBK", "123456 is your OTP. Do not share it.", 1_700_000_500_000)
        val image = File(f.context.cacheDir, "cat.png").apply { writeBytes(ByteArray(5000) { it.toByte() }) }
        f.fake.mms("+919800012345", listOf("+919000000000"), "look", seconds = 1_700_000_900, image = image)
        runBlocking {
            f.importer().run()
            val ids = f.db.messages().lights(Kind.SMS).map { it.id }
            f.index.setStarred(ids.take(3), true)
            f.index.setCategory(listOf(ids[4]), Category.of(6))
            val chats = f.db.chats().all()
            f.index.setPinned(listOf(chats[0].id), true)
            f.db.state().put(com.grs.sms.data.SenderFlagEntity(chats[1].senderKey, blocked = true, changedAt = 5))
            f.db.safety().block()
        }
    }

    private fun export(w: World, password: String = "", otp: Boolean = false): ByteArray = runBlocking {
        val out = ByteArrayOutputStream()
        w.backup.export(out, password, "{\"ui.theme\":\"dark\"}", Choice(otp, media = true, settings = true))
        out.toByteArray()
    }

    private fun restore(w: World, file: ByteArray, password: String = ""): Restored = runBlocking {
        val open = { ByteArrayInputStream(file) }
        w.backup.scan(open, password)
        w.backup.restore(open, password, 0)
    }

    private fun counts(w: World): List<Int> {
        val messages = listOf(Kind.SMS, Kind.MMS).flatMap { w.f.db.messages().lights(it) }.map { w.f.db.messages().byId(it.id)!! }
        val chats = w.f.db.chats().all()
        return listOf(
            messages.size, messages.count { it.starred }, messages.count { it.category == 6 },
            chats.count { it.pinned }, chats.count { it.place == Place.BLOCKED },
        )
    }

    @Test
    fun exportWipeRestoreKeepsMessagesStarsAndCorrections() {
        val old = filled()
        val before = counts(old)
        val file = export(old, password = "secret", otp = true)
        val new = world()
        val result = restore(new, file, "secret")
        assertEquals(before[0], result.added)
        assertEquals(0, result.failed)
        assertEquals("{\"ui.theme\":\"dark\"}", result.uiSettings)
        assertEquals(before, counts(new))
        // The picture came along byte for byte.
        val part = new.f.fake.files.values.single { it.length() == 5000L }
        assertArrayEquals(ByteArray(5000) { it.toByte() }, part.readBytes())
        // Again: everything is there, nothing twice.
        val again = restore(new, file, "secret")
        assertEquals(0, again.added)
        assertEquals(before, counts(new))
        val scan = new.backup.scan({ ByteArrayInputStream(file) }, "secret")
        assertEquals(scan.messages, scan.already)
    }

    @Test
    fun aBackupWithoutPicturesDoesNotDuplicateThem() = runBlocking {
        val old = filled()
        val out = ByteArrayOutputStream()
        old.backup.export(out, "", "{}", Choice(otp = true, media = false, settings = false))
        val file = out.toByteArray()
        val scan = old.backup.scan({ ByteArrayInputStream(file) }, "")
        assertEquals(scan.messages, scan.already)
        val new = world()
        restore(new, file)
        assertEquals(0, restore(new, file).added)
    }

    @Test
    fun aPictureNotYetDownloadedRestoresReadable() {
        val old = filled()
        old.f.fake.db.execSQL("UPDATE mms SET m_type = 130")
        old.f.fake.db.execSQL("DELETE FROM part")
        val file = export(old, otp = true)
        val scan = old.backup.scan({ ByteArrayInputStream(file) }, "")
        assertEquals(scan.messages, scan.already)
        val new = world()
        restore(new, file)
        val texts = new.f.fake.db.rawQuery("SELECT text FROM part", null).use { c -> buildList { while (c.moveToNext()) add(c.getString(0)) } }
        assertEquals(setOf("Picture message. Couldn't download."), texts.toSet())
    }

    @Test
    fun otpTextsStayOutUnlessAsked() {
        val w = filled()
        val all = w.backup.scan({ ByteArrayInputStream(export(w, otp = true)) }, "").messages
        assertEquals(all - 1, w.backup.scan({ ByteArrayInputStream(export(w)) }, "").messages)
    }

    @Test
    fun wrongPasswordAndDamagedFilesChangeNothing() {
        val old = filled()
        val file = export(old, password = "secret")
        val new = world()
        assertThrows(WrongPassword::class.java) { restore(new, file, "secres") }
        for (bad in listOf(file.copyOf(file.size - 5), file.copyOf(file.size / 2), file.copyOf().also { it[it.size - 40]++ }, ByteArray(10), "PK junk".toByteArray())) {
            assertTrue(runCatching { restore(new, bad, "secret") }.isFailure)
        }
        val plain = export(old)
        assertTrue(runCatching { restore(new, plain.copyOf(plain.size / 2), "") }.isFailure)
        assertEquals(listOf(0, 0, 0, 0, 0), counts(new))
        assertTrue(File(new.f.context.cacheDir, "restore").list().orEmpty().isEmpty())
    }

    private fun zip(vararg entries: Pair<String, String>): ByteArray {
        val out = ByteArrayOutputStream()
        ZipOutputStream(out).use { z ->
            entries.forEach { (name, text) -> z.putNextEntry(ZipEntry(name)); z.write(text.toByteArray()); z.closeEntry() }
        }
        return out.toByteArray()
    }

    @Test
    fun hostileZips() {
        val w = world()
        val manifest = "manifest.json" to JSONObject().put("app", "com.grs.sms").put("format", 1).toString()
        fun read(file: ByteArray) = w.backup.scan({ ByteArrayInputStream(file) }, "")
        assertThrows(BadFile::class.java) { read(zip(manifest, "../../shared_prefs/x" to "1")) }
        assertThrows(BadFile::class.java) { read(zip(manifest, "sms.jsonl" to "x".repeat(2_000_000))) }
        assertThrows(BadFile::class.java) { read(zip("end.json" to "{}")) }
        assertThrows(NewerFile::class.java) { read(zip("manifest.json" to "{\"app\":\"com.grs.sms\",\"format\":9}")) }
        assertTrue(runCatching { read(zip(manifest, "keeps.json" to "[".repeat(100_000))) }.isFailure)
    }

    private val xml = """<?xml version='1.0' encoding='UTF-8' standalone='yes' ?>
<smses count="3">
  <sms protocol="0" address="+919800000001" date="1700000000000" type="1" body="hi &amp; bye &#55357;&#56832;" read="1" date_sent="0" sub_id="3" />
  <sms address="+919800000001" date="1700000001000" type="2" body="ok" read="1" />
  <sms address="+919800000001" date="1700000002000" type="3" body="a draft" />
  <mms date="1700000003000" msg_box="1" read="0" m_type="132" sub="null" address="+919800000002">
    <parts>
      <part seq="-1" ct="application/smil" text="x" />
      <part seq="0" ct="text/plain" text="see this" />
      <part seq="0" ct="image/jpeg" name="null" cl="a.jpg" data="AQIDBA==" />
    </parts>
    <addrs><addr address="+919800000002" type="137" /><addr address="insert-address-token" type="151" /></addrs>
  </mms>
</smses>"""

    @Test
    fun smsBackupAndRestoreXml() {
        val w = world()
        val file = xml.toByteArray()
        val scan = w.backup.scan({ ByteArrayInputStream(file) }, "")
        assertTrue(scan.fromXml)
        assertEquals(3, scan.messages)
        assertEquals(1, scan.files)
        assertEquals(1, scan.asSlot)
        assertEquals(3, restore(w, file).added)
        assertEquals(0, restore(w, file).added)
        val bodies = listOf(Kind.SMS, Kind.MMS).flatMap { w.f.db.messages().lights(it) }.map { w.f.db.messages().body(it.id) }
        assertEquals(setOf("hi & bye 😀", "ok", "see this"), bodies.toSet())
    }

    @Test
    fun xmlWithADocumentTypeOrCutShortIsRefused() {
        val w = world()
        val entity = """<?xml version="1.0"?><!DOCTYPE smses [<!ENTITY a "aaaa">]><smses><sms address="1" body="&a;" date="1" /></smses>"""
        for (bad in listOf(entity, xml.substring(0, xml.length / 2), "<html></html>", "hello")) {
            assertTrue(bad, runCatching { restore(w, bad.toByteArray()) }.isFailure)
        }
        assertEquals(0, counts(w)[0])
    }

    @Test
    fun rowsAndroidDoesNotTakeAreCounted() {
        val w = world()
        w.phone.refuse = { it.getAsString("body") == "ok" }
        val result = restore(w, xml.toByteArray())
        assertEquals(2, result.added)
        assertEquals(1, result.failed)
    }

    /** One at a time, Android tells every app about each. A batch it takes only part of is finished one by one, none twice. */
    @Test
    fun textsGoInTogetherAndNoneIsLostOrDoubled() {
        val w = world()
        w.phone.refuse = { it.containsKey("sub_id") && it.getAsLong("date") % 10 == 3L }
        val rows = List(250) { "<sms address=\"+91980000000${it % 3}\" date=\"${1_700_000_000_000 + it}\" type=\"1\" body=\"it's $it\"/>" }
        val file = "<smses>${rows.joinToString("")}</smses>".toByteArray()
        val result = restore(w, file)
        assertEquals(250 to 0, result.added to result.failed)
        assertEquals(listOf(100, 100, 50), w.phone.batches)
        val bodies = w.f.db.messages().lights(Kind.SMS).map { w.f.db.messages().body(it.id) }
        assertEquals(List(250) { "it's $it" }.sorted(), bodies.map { it!! }.sorted())
        assertEquals(0, restore(w, file).added)
    }

    /** Android searches all its addresses for a chat, so a big file asks once an address, not once a message. */
    @Test
    fun aChatIsLookedUpOncePerAddress() {
        val w = world()
        val asked = mutableListOf<String>()
        val threads = object : ContentProvider() {
            override fun onCreate() = true
            override fun query(uri: Uri, p: Array<String>?, s: String?, a: Array<String>?, o: String?): Cursor {
                asked += uri.getQueryParameter("recipient")!!
                return MatrixCursor(arrayOf("_id")).apply { addRow(arrayOf(40L + asked.size)) }
            }
            override fun insert(uri: Uri, values: ContentValues?): Uri? = null
            override fun update(uri: Uri, v: ContentValues?, s: String?, a: Array<String>?) = 0
            override fun delete(uri: Uri, s: String?, a: Array<String>?) = 0
            override fun getType(uri: Uri): String? = null
        }
        threads.attachInfo(w.f.context, ProviderInfo().apply { authority = "mms-sms" })
        ShadowContentResolver.registerProviderInternal("mms-sms", threads)
        val given = mutableListOf<Pair<String, Long?>>()
        w.phone.refuse = { given += it.getAsString("address") to it.getAsLong("thread_id"); false }
        val rows = List(6) { "<sms address=\"+9198000000${it % 2}0\" date=\"${1_700_000_000_000 + it}\" type=\"1\" body=\"t$it\"/>" }
        assertEquals(6, restore(w, "<smses>${rows.joinToString("")}</smses>".toByteArray()).added)
        assertEquals(listOf("+919800000000", "+919800000010"), asked)
        assertEquals(setOf("+919800000000" to 41L, "+919800000010" to 42L), given.toSet())
    }

    @Test
    fun sealedStreamSpansChunks() {
        val data = ByteArray(200_000) { (it * 31).toByte() }
        val out = ByteArrayOutputStream()
        ArchiveWriter(out, "pw", JSONObject(), null, iterations = 1_000).use {
            it.mms(
                BMsg(true, "1", "", 1000, 0, 1, true, -1, 0),
                listOf(Triple("image/png", "a", { s: java.io.OutputStream -> s.write(data) })),
            )
            it.finish()
        }
        var got: ByteArray? = null
        val input = open(PushbackInputStream(ByteArrayInputStream(out.toByteArray()), 8), "pw")
        readArchive(input, File(world().f.context.cacheDir, "s")) { got = it.parts.single().file.readBytes() }
        assertArrayEquals(data, got)
    }
}
