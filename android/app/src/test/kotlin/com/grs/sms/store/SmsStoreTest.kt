package com.grs.sms.store

import android.database.sqlite.SQLiteException
import androidx.test.core.app.ApplicationProvider
import com.grs.sms.data.Kind
import com.grs.sms.data.MmsState
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34]) // Robolectric needs Java 21 for SDK 36, the build runs 17.
class SmsStoreTest {
    private var role = true
    private lateinit var fake: FakeTelephony
    private lateinit var store: SmsStore

    @Before
    fun setUp() {
        val context = ApplicationProvider.getApplicationContext<android.content.Context>()
        fake = FakeTelephony.install(context)
        store = SmsStore(context, held = { role }, own = { listOf("+91 90000 00000") })
    }

    private val incoming = IncomingSms("VM-TEST", "hello", 1, 2, 3)

    private fun <T> Stored<T>.error() = (this as Stored.Failed).error

    @Test
    fun insertIsRetriedWithoutTheSimId() {
        fake.refuseSubId = true
        assertNotNull(store.insertReceived(incoming))
        assertEquals(-1, store.rows(Kind.SMS, listOf(1)).orNull()!!.single().subId)
    }

    @Test
    fun failuresAreValuesAndNeverASave() {
        for (failure in listOf(SecurityException(), SQLiteException(), IllegalStateException())) {
            fake.fail = failure
            assertNull(store.insertReceived(incoming))
            val expected = if (failure is SecurityException) StoreError.DENIED else StoreError.FAILED
            assertEquals(expected, store.insertOutgoing("1", "a", 1, 0).error())
            assertEquals(expected, store.page(Kind.SMS, Long.MAX_VALUE, Long.MAX_VALUE, 5).error())
            assertEquals(expected, store.stats(Kind.MMS).error())
            assertEquals(expected, store.delete(Kind.SMS, listOf(1)).error())
        }
        fake.fail = null
        fake.nullCursor = true
        assertEquals(StoreError.FAILED, store.lights(Kind.SMS).error())
    }

    @Test
    fun noRoleNoCall() {
        role = false
        assertNull(store.insertReceived(incoming))
        assertEquals(StoreError.NO_ROLE, store.setRead(Kind.SMS, listOf(1), true).error())
        assertEquals(StoreError.NO_ROLE, store.lights(Kind.SMS).error())
    }

    @Test
    fun roleLostDuringAReadIsNotAnEmptyStore() {
        fake.sms("1", "a", 1)
        fake.onQuery = { role = false }
        assertEquals(StoreError.NO_ROLE, store.lights(Kind.SMS).error())
    }

    @Test
    fun mmsSecondsAddressTextAndGroups() {
        val one = fake.mms("+919811111111", listOf("+919000000000"), "नमस्ते", seconds = 1_700_000_000)
        val group = fake.mms("+919811111111", listOf("+919000000000", "+919822222222"), null, seconds = 1_700_000_001, mType = 130)
        fake.mms("+919811111111", emptyList(), "report", seconds = 1_700_000_002, mType = 134)

        val rows = store.page(Kind.MMS, Long.MAX_VALUE, Long.MAX_VALUE, 10).orNull()!!
        assertEquals(listOf(group, one), rows.map { it.id })
        assertEquals(1_700_000_000_000, rows[1].dateMs)
        assertEquals("+919811111111", rows[1].address)
        assertEquals("नमस्ते", rows[1].body)
        assertTrue(rows[1].members.isEmpty())
        assertEquals(listOf("+919811111111", "+919822222222"), rows[0].members)
        assertEquals(MmsState.WAITING, rows[0].mmsState)
        // The keyset works in seconds too.
        assertEquals(listOf(one), store.page(Kind.MMS, rows[0].dateMs, rows[0].id, 10).orNull()!!.map { it.id })
    }
}
