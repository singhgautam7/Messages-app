package com.grs.sms.system

import android.Manifest
import android.app.Activity
import android.app.Application
import android.telephony.SubscriptionManager
import android.telephony.TelephonyManager
import androidx.test.core.app.ApplicationProvider
import com.grs.sms.channel.Permission
import com.grs.sms.channel.SystemApiImpl
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.robolectric.shadows.ShadowSubscriptionManager

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class ConsentTest {
    private val app: Application = ApplicationProvider.getApplicationContext()
    private val activity = Robolectric.buildActivity(Activity::class.java).setup().get()
    private val prompts = Prompts(activity)
    private var refreshed = 0
    private val api = SystemApiImpl(app, Role(app), Sims(app), Timings(app), { prompts }, onAllowed = { refreshed++ })

    private val contacts = Manifest.permission.READ_CONTACTS
    private val notifications = Manifest.permission.POST_NOTIFICATIONS

    private fun grant(name: String) = shadowOf(app).grantPermissions(name)

    /** Asks, and answers the dialog: [grant] it, or leave the rationale at [rationale] as a "Don't allow" does. */
    private fun ask(permission: Permission, name: String, allow: Boolean = false, rationale: Boolean = false) = runBlocking {
        val asked = async(Dispatchers.Unconfined, CoroutineStart.UNDISPATCHED) { api.requestPermission(permission) }
        if (allow) grant(name)
        shadowOf(app.packageManager).setShouldShowRequestPermissionRationale(name, rationale)
        prompts.onPermissionResult(7102)
        asked.await()
    }

    @Test fun onlyAnExplicitNoIsKeptAndAGrantEndsIt() {
        // Back or a tap outside: no answer, so nothing is kept.
        assertFalse(ask(Permission.NOTIFICATIONS, notifications))
        assertFalse(Consent.declined(app, notifications))
        assertFalse(ask(Permission.NOTIFICATIONS, notifications, rationale = true))
        assertTrue(Consent.declined(app, notifications))
        // Android grants it with the role all the same.
        grant(notifications)
        assertFalse(Consent.allowed(app, notifications))
        assertFalse(runBlocking { api.status() }.notifications)
        // Our Allow button then works, without a dialog.
        assertTrue(runBlocking { api.requestPermission(Permission.NOTIFICATIONS) })
        assertTrue(runBlocking { api.status() }.notifications)
    }

    @Test fun allowedInAndroidsSettingsIsAllowed() {
        api.declinePermission(Permission.CONTACTS)
        ask(Permission.CONTACTS, contacts) // Dismissed: the mark stays as it was.
        assertTrue(Consent.declined(app, contacts))
        // Asked before and no dialog: Android's page. A blocked answer alone declines nothing and clears nothing.
        assertFalse(ask(Permission.CONTACTS, contacts))
        assertTrue(Consent.declined(app, contacts))
        assertFalse(runBlocking { api.status() }.contacts)
        grant(contacts)
        assertTrue(runBlocking { api.status() }.contacts)
        assertEquals(1, refreshed)
    }

    @Test fun whatWasSkippedIsNotAllowedUntilAskedFor() = runBlocking {
        api.declinePermission(Permission.PHONE)
        grant(Manifest.permission.READ_PHONE_STATE)
        grant(contacts)
        assertFalse(api.status().phone)
        assertTrue(api.status().contacts) // No mark: as before.
        assertEquals(0, refreshed)
        assertTrue(api.requestPermission(Permission.PHONE))
        assertTrue(api.status().phone)
        assertEquals(1, refreshed)
    }

    private fun sim(id: Int, slot: Int) =
        ShadowSubscriptionManager.SubscriptionInfoBuilder.newBuilder().setId(id).setSimSlotIndex(slot).buildSubscriptionInfo()

    @Test fun withoutPhoneTheDefaultSimStillSends() {
        val sims = Sims(app)
        val phone = shadowOf(app.getSystemService(TelephonyManager::class.java))
        ShadowSubscriptionManager.setDefaultSmsSubscriptionId(7)
        shadowOf(app.getSystemService(SubscriptionManager::class.java)).setActiveSubscriptionInfos(sim(6, 0), sim(7, 1))
        phone.setSimState(1, TelephonyManager.SIM_STATE_READY)
        api.declinePermission(Permission.PHONE)
        grant(Manifest.permission.READ_PHONE_STATE)
        assertEquals(listOf(7 to 2), sims.active().map { it.subId to it.slot })
        assertFalse(sims.missing(8))
        Consent.set(app, Manifest.permission.READ_PHONE_STATE, declined = false)
        assertEquals(2, sims.active().size)
        assertTrue(sims.missing(8))
        api.declinePermission(Permission.PHONE)
        phone.setSimState(1, TelephonyManager.SIM_STATE_ABSENT)
        assertTrue(sims.active().isEmpty())
    }

    @Test @Config(sdk = [32]) fun beforeAndroid13NotificationsAreNeverDeclined() {
        api.declinePermission(Permission.NOTIFICATIONS)
        assertFalse(Consent.declined(app, notifications))
    }
}
