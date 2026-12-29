package com.grs.sms.data

import android.net.Uri
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class ContactPhotoTest {
    private val f = Fixture()
    private fun put(uri: String, text: String) =
        shadowOf(f.context.contentResolver).registerInputStreamSupplier(Uri.parse(uri)) { text.byteInputStream() }

    @Test
    fun theFullPictureElseTheThumbnailAndOnlyFromContacts() {
        val base = "content://com.android.contacts/contacts"
        put("$base/7/photo", "small")
        put("$base/7/display_photo", "large")
        put("$base/8/photo", "small 8")
        shadowOf(f.context.contentResolver).registerInputStreamSupplier(Uri.parse("$base/8/display_photo")) { throw java.io.FileNotFoundException() }
        put("content://sms/1", "a message")
        assertArrayEquals("small".toByteArray(), f.contacts.photo("$base/7/photo", false))
        assertArrayEquals("large".toByteArray(), f.contacts.photo("$base/7/photo", true))
        assertArrayEquals("small 8".toByteArray(), f.contacts.photo("$base/8/photo", true))
        assertNull(f.contacts.photo("content://sms/1", true))
    }

    @Test
    fun noNamesAfterANo() {
        f.people.people["+919000000012"] = "Asha"
        com.grs.sms.system.Consent.set(f.context, android.Manifest.permission.READ_CONTACTS, declined = true)
        assertEquals(emptyMap<String, Contact>(), f.contacts.find(listOf("+919000000012")))
        com.grs.sms.system.Consent.set(f.context, android.Manifest.permission.READ_CONTACTS, declined = false)
        assertEquals(1, f.contacts.find(listOf("+919000000012")).size)
    }
}
