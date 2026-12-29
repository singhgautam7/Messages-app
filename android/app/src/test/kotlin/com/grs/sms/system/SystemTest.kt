package com.grs.sms.system

import android.Manifest
import android.app.Application
import android.app.role.RoleManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import androidx.test.core.app.ApplicationProvider
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.flow.take
import kotlinx.coroutines.flow.toList
import kotlinx.coroutines.async
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.Shadows.shadowOf

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34]) // Robolectric needs Java 21 for SDK 36, the build runs 17.
class SystemTest {
    private val app: Application = ApplicationProvider.getApplicationContext()

    private fun prefs() = app.getSharedPreferences("engine_settings", Context.MODE_PRIVATE)

    @Test fun settingsReadTheTable() {
        val started = System.nanoTime()
        val all = Settings(app).getAll()
        println("settings: ${all.size} rows in ${(System.nanoTime() - started) / 1_000_000} ms")
        assertTrue(all.size > 30)
        assertFalse("ui.theme" in all)
        val s = Settings(app)
        assertTrue(s.bool("notify.otp"))
        assertEquals(600, s.int("money.reminderTime"))
        assertEquals(4, s.int("delivery.hideFood"))
        assertEquals("system", s.string("send.simNewChats"))
        // Every row's default is a value the row allows.
        all.forEach { (key, value) -> assertTrue(key, s.set(key, value)) }
    }

    @Test fun settingsRefuseWhatDoesNotFit() {
        val s = Settings(app)
        assertFalse(s.set("notify.otp", "yes"))
        assertFalse(s.set("notify.otp", null))
        assertFalse(s.set("ui.theme", "dark")) // a Flutter row
        assertFalse(s.set("no.such", true))
        assertFalse(s.set("send.simNewChats", "sim3"))
        assertFalse(s.set("delivery.hideFood", 3))
        assertFalse(s.set("money.reminderTime", 1440))
        assertFalse(s.set("money.reminderTime", -1))
        assertFalse(s.set("money.reminderTime", Long.MAX_VALUE))
        assertFalse(s.set("send.signature", "x".repeat(81)))
        assertTrue(s.set("delivery.hideFood", 8L))
        assertEquals(8, s.int("delivery.hideFood"))
    }

    @Test fun settingsKeepAnOrder() {
        val s = Settings(app)
        val all = listOf("copy", "reply", "details", "delivered", "read", "delete", "block")
        assertEquals(all, s.order("notify.buttons"))
        val mine = listOf("delete", "-reply", "copy", "details", "delivered", "read", "block")
        for (bad in listOf(all - "copy", all + "copy", all - "copy" + "read", all - "copy" + "open", all.map { "-$it" }, "copy")) {
            assertFalse("$bad", s.set("notify.buttons", bad))
        }
        assertTrue(s.set("notify.buttons", mine))
        assertEquals(mine, Settings(app).getAll()["notify.buttons"])
        assertEquals(mine - "-reply", Settings(app).order("notify.buttons"))
        assertTrue(s.set("notify.buttons", org.json.JSONArray(all.reversed())))
        assertEquals(all.reversed(), s.order("notify.buttons"))
        prefs().edit().putString("notify.buttons", "copy,nonsense").commit()
        assertEquals(all, s.order("notify.buttons"))
    }

    @Test fun settingsSurviveDamageAndReset() = runBlocking {
        val s = Settings(app)
        prefs().edit().putString("money.reminderTime", "noon").putString("send.late", "never").commit()
        assertEquals(600, s.int("money.reminderTime"))
        assertEquals("askOverHour", s.string("send.late"))
        val seen = async(start = CoroutineStart.UNDISPATCHED) { s.changes.take(2).toList() }
        assertTrue(s.set("otp.autoCopy", true))
        s.set("otp.autoCopy", false)
        assertEquals(listOf("otp.autoCopy", "otp.autoCopy"), seen.await())
        s.resetAll()
        assertTrue(prefs().all.isEmpty())
    }

    @Test fun unknownKeyThrowsInDebug() {
        assertThrows(IllegalArgumentException::class.java) { Settings(app).bool("no.such") }
        assertThrows(IllegalArgumentException::class.java) { Settings(app).int("notify.otp") }
    }

    @Test fun roleRemembersItWasHeld() {
        val role = Role(app)
        assertFalse(role.held())
        assertFalse(role.wasHeld)
        val roles = shadowOf(app.getSystemService(RoleManager::class.java))
        @Suppress("DEPRECATION") roles.addHeldRole(RoleManager.ROLE_SMS)
        assertTrue(role.held())
        @Suppress("DEPRECATION") roles.removeHeldRole(RoleManager.ROLE_SMS)
        assertFalse(Role(app).held())
        assertTrue(Role(app).wasHeld)
    }

    @Test fun withoutASimTheCountryIsTheTimeZones() {
        val before = java.util.TimeZone.getDefault()
        fun at(zone: String) = java.util.TimeZone.setDefault(java.util.TimeZone.getTimeZone(zone)).let { Sims(app).countryIso(1) }
        try {
            assertEquals("IN", at("Asia/Kolkata"))
            assertEquals("GB", at("Europe/London"))
            assertEquals("", at("UTC"))
            shadowOf(app.getSystemService(android.telephony.TelephonyManager::class.java)).setSimCountryIso("ae")
            assertEquals("AE", at("Asia/Kolkata"))
        } finally {
            java.util.TimeZone.setDefault(before)
        }
    }

    @Test fun simsWithoutPermissionAreNone() {
        shadowOf(app).denyPermissions(Manifest.permission.READ_PHONE_STATE)
        assertTrue(Sims(app).active().isEmpty())
        Sims(app).smsManager(1)
    }

    @Test fun timingsKeepTheLastTwenty() {
        (1L..25L).forEach { Timings(app).add("receive", it) }
        Timings(app).add("start", 7)
        val (receive, start) = Timings(app).all()
        assertEquals(Timings.Stat("receive", 25, 15, 20), receive)
        assertEquals(Timings.Stat("start", 7, 7, 1), start)
    }

    private var asked: List<String>? = null
    private val parser = LaunchParser { asked = it; 42 }

    private fun parse(link: String, block: Intent.() -> Unit = {}) = runBlocking {
        asked = null
        parser.parse(Intent(Intent.ACTION_SENDTO, Uri.parse(link)).apply(block))
    }

    @Test fun smsLinks() {
        parse("smsto:%2B919800000000,9800000001?body=hi%20there%26%3F&x=1")!!.let {
            assertEquals(listOf("+919800000000", "9800000001"), asked)
            assertEquals(42L, it.chatId)
            assertEquals("hi there&?", it.text)
        }
        assertEquals("a+b", parse("SMS://12345?BODY=a+b")!!.text)
        assertEquals(listOf("12345"), asked)
        assertEquals("from extra", parse("mms:12345") { putExtra("sms_body", "from extra") }!!.text)
        parse("sms:?body=only")!!.let {
            assertNull(it.chatId)
            assertNull(asked)
        }
    }

    @Test fun hostileLinks() {
        listOf("sms:", "smsto:,,,;;", "sms:%00%0A", "sms:${"9".repeat(100)}", "http://x", "sms:?body=")
            .forEach { assertNull(it, parse(it)) }
        parse("sms:%zz%,%2?body=%E0%A4%&&&=")
        parse("sms:" + (1..5000).joinToString(",") + "?body=" + "a".repeat(100_000))!!.let {
            assertEquals(100, asked!!.size)
            assertTrue((it.text?.length ?: 0) <= 5000)
        }
        val failing = LaunchParser { error("store") }
        assertNull(runBlocking { failing.parse(Intent(Intent.ACTION_SENDTO, Uri.parse("sms:1"))) })
    }

    @Test fun ownExtras() = runBlocking {
        val launch = parser.parse(Intent().putExtra("chatId", 3L).putExtra("messageId", 9L))!!
        assertEquals(3L, launch.chatId)
        assertEquals(9L, launch.messageId)
        assertNull(parser.parse(Intent().putExtra("chatId", "3")))
        assertNull(parser.parse(Intent(Intent.ACTION_MAIN)))
        assertNull(parser.parse(null))
    }

    @Test
    fun aTimedSettingSetsTheAlarmAgain() = runBlocking {
        val settings = com.grs.sms.system.Settings(androidx.test.core.app.ApplicationProvider.getApplicationContext()).also { it.resetAll() }
        var planned = 0
        val api = com.grs.sms.channel.SettingsApiImpl(settings) { planned++ }
        api.set("money.reminderTime", 540L)
        api.set("send.late", "ask")
        api.set("otp.autoCopy", true)
        assertEquals(2, planned)
    }
}
