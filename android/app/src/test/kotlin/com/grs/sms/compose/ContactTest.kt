package com.grs.sms.compose

import android.content.ContentProvider
import android.content.ContentValues
import android.database.Cursor
import android.database.MatrixCursor
import android.net.Uri
import android.provider.ContactsContract
import android.provider.ContactsContract.CommonDataKinds.Phone
import com.grs.sms.data.Fixture
import com.grs.sms.data.senderKeys
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import org.robolectric.shadows.ShadowContentResolver

private class Book : ContentProvider() {
    override fun onCreate() = true
    override fun query(uri: Uri, projection: Array<String>?, selection: String?, args: Array<String>?, sort: String?): Cursor {
        val c = MatrixCursor(projection)
        if (uri.path!!.startsWith("/data/phones")) {
            assertEquals("7", args!!.single())
            c.addRow(arrayOf<Any?>("+91 90000 00156", Phone.TYPE_MOBILE, null))
            c.addRow(arrayOf<Any?>("+919000000156", Phone.TYPE_HOME, null))
            c.addRow(arrayOf<Any?>("080 4000 0101", Phone.TYPE_CUSTOM, "Desk"))
        } else if (uri.lastPathSegment == "7") {
            c.addRow(arrayOf<Any?>("7", "Meera"))
        }
        return c
    }

    override fun getType(uri: Uri): String? = null
    override fun insert(uri: Uri, values: ContentValues?): Uri? = null
    override fun delete(uri: Uri, selection: String?, args: Array<String>?) = 0
    override fun update(uri: Uri, values: ContentValues?, selection: String?, args: Array<String>?) = 0
}

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class ContactTest {
    private val context = RuntimeEnvironment.getApplication()

    @Test
    fun numbersAreReadWithLabelsAndTheSameOneShowsOnce() {
        val f = Fixture()
        // After the fixture, which puts its own contacts there.
        ShadowContentResolver.registerProviderInternal(ContactsContract.AUTHORITY, Book())
        val media = Media(context, f.db, f.store)
        val contact = media.contact(Uri.withAppendedPath(ContactsContract.Contacts.CONTENT_URI, "7"), senderKeys(context))!!
        assertEquals("Meera", contact.name)
        assertEquals(listOf("+91 90000 00156", "080 4000 0101"), contact.numbers.map { it.number })
        assertEquals(listOf("Mobile", "Desk"), contact.numbers.map { it.label })
        assertNull(media.contact(Uri.withAppendedPath(ContactsContract.Contacts.CONTENT_URI, "8"), senderKeys(context)))
    }
}
