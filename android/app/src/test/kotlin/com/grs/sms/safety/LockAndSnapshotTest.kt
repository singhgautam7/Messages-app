package com.grs.sms.safety

import com.grs.sms.Keep
import java.io.File
import kotlinx.coroutines.runBlocking
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class LockAndSnapshotTest {
    @Test fun withoutAScreenLockItSaysWhyTheLockCantBeOn() {
        val context = androidx.test.core.app.ApplicationProvider.getApplicationContext<android.content.Context>()
        val channel = SafetyChannelImpl(context, AppLock({ false }, { 0 }), Jobs(context)) { null }
        assertEquals(false, channel.lockState().deviceSecure)
        org.junit.Assert.assertNotNull(channel.lockState().reason)
    }

    @Test
    fun onlyTheMainScreenCountsForTheLock() {
        val activity = org.robolectric.Robolectric.buildActivity(android.app.Activity::class.java).get()
        org.robolectric.Shadows.shadowOf(activity.getSystemService(android.app.KeyguardManager::class.java)).setIsDeviceSecure(true)
        val lock = AppLock({ true }, { 0 })
        lock.onActivityStarted(activity)
        assertFalse(lock.locked)
    }

    @Test
    fun locksAfterAColdStartAndAfterTheTimeout() {
        assertTrue(mustLock(true, null, 0, 5))
        assertFalse(mustLock(false, null, 0, 0))
        assertFalse(mustLock(true, 1_000, 60_000, 1))
        assertTrue(mustLock(true, 1_000, 61_000, 1))
        assertTrue(mustLock(true, 1_000, 1_000, 0))
    }

    private class Stars : Keep {
        var value = 0
        override val name = "stars"
        override suspend fun save() = JSONObject().put("n", value)
        override suspend fun restore(saved: JSONObject) {
            value = maxOf(value, saved.getInt("n"))
        }
    }

    @Test
    fun aNewDatabaseIsFilledFromTheSnapshotBeforeItIsOverwritten() = runBlocking {
        val file = File(RuntimeEnvironment.getApplication().filesDir, "snap.json")
        var marked = false
        var imported = true
        val stars = Stars()
        val snapshot = Snapshot(file, { listOf(stars) }, { marked }, { marked = true }, { imported })
        stars.value = 3
        snapshot.sync()
        // The database is lost and made new, and the import is still running.
        stars.value = 0
        marked = false
        imported = false
        snapshot.sync()
        assertEquals(3, stars.value)
        assertFalse(marked)
        stars.value = 0
        imported = true
        snapshot.sync()
        assertEquals(3, stars.value)
        assertTrue(marked)
        stars.value = 5
        snapshot.sync()
        assertEquals("{\"stars\":{\"n\":5}}", file.readText())
    }
}
