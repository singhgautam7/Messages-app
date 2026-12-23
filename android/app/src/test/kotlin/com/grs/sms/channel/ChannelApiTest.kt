package com.grs.sms.channel

import android.app.Application
import android.content.ActivityNotFoundException
import android.content.ClipboardManager
import android.content.ContextWrapper
import android.content.Intent
import android.provider.Settings.ACTION_APPLICATION_DETAILS_SETTINGS
import androidx.test.core.app.ApplicationProvider
import com.grs.sms.system.Role
import com.grs.sms.system.Settings
import com.grs.sms.system.Sims
import com.grs.sms.system.Timings
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.flowOf
import kotlinx.coroutines.flow.toList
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
import org.robolectric.Shadows.shadowOf

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34]) // Robolectric needs Java 21 for SDK 36, the build runs 17.
class ChannelApiTest {
    private val app: Application = ApplicationProvider.getApplicationContext()
    private fun api(context: android.content.Context = app) =
        SystemApiImpl(context, Role(app), Sims(app), Timings(app), { null })

    @Test fun everyPageOpensSomething() {
        SystemPage.entries.forEach {
            api().openPage(it, "personal")
            assertNotNull(it.name, shadowOf(app).nextStartedActivity)
        }
    }

    @Test fun missingPageFallsBackToAppDetails() {
        val started = mutableListOf<Intent>()
        val context = object : ContextWrapper(app) {
            override fun startActivity(intent: Intent) {
                if (intent.action != ACTION_APPLICATION_DETAILS_SETTINGS) throw ActivityNotFoundException()
                started += intent
            }
        }
        api(context).openPage(SystemPage.BATTERY, null)
        assertEquals(1, started.size)
    }

    @Test fun linksAreHttpOnly() = runBlocking {
        listOf("file:///x", "intent://x", "javascript:1", "tel:1", "", "market://x").forEach { assertFalse(it, api().openLink(it)) }
        assertNull(shadowOf(app).nextStartedActivity)
        assertTrue(api().openLink("HTTPS://example.com/a"))
        assertEquals("https", shadowOf(app).nextStartedActivity.data?.scheme)
    }

    @Test fun dialOnlyFillsTheDialer() {
        api().dial("*123#")
        val intent = shadowOf(app).nextStartedActivity
        assertEquals(Intent.ACTION_DIAL, intent.action)
        assertEquals("*123#", intent.data?.schemeSpecificPart)
    }

    @Test fun copyMarksSensitive() {
        val clipboard = app.getSystemService(ClipboardManager::class.java)
        api().copy("123456", true)
        assertTrue(clipboard.primaryClip!!.description.extras!!.getBoolean("android.content.extra.IS_SENSITIVE"))
        api().copy("hello", false)
        assertNull(clipboard.primaryClip!!.description.extras)
    }

    @Test fun launchIsTakenOnceAndStartTimedOnce() = runBlocking {
        val api = api()
        api.launch = CompletableDeferred(Launch(chatId = 1))
        assertEquals(1L, api.takeLaunch()?.chatId)
        assertNull(api.takeLaunch())
        api.startedAt = 0
        api.listShown()
        api.listShown()
        assertEquals(1L, api.timings().single().count)
    }

    @Test fun statusWithoutTheRole() = runBlocking {
        val status = api().status()
        assertFalse(status.isDefault)
        assertFalse(status.wasDefault)
        assertEquals(0L, status.sims)
        assertFalse(api().requestRole())
    }

    @Test fun eventsStartWithStatus() = runBlocking {
        assertEquals("start", (EventsApiImpl(MutableSharedFlow()).events().first() as StatusEvent).reason)
        assertEquals(2, EventsApiImpl(flowOf(ImportEvent(1, 2))).events().toList().size)
    }

    @Test fun settingsTakeDartIntegers() = runBlocking {
        val api = SettingsApiImpl(Settings(app))
        assertTrue(api.set("cleanup.binDays", 7L))
        assertEquals(7, api.getAll()["cleanup.binDays"])
        api.resetAll()
        assertEquals(30, api.getAll()["cleanup.binDays"])
    }
}
