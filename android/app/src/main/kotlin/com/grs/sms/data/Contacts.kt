package com.grs.sms.data

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.database.ContentObserver
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.provider.ContactsContract
import android.provider.ContactsContract.CommonDataKinds.Phone
import android.telephony.PhoneNumberUtils
import android.telephony.TelephonyManager
import com.grs.sms.sorting.Senders

class Contact(val name: String, val photoUri: String?) {
    override fun toString() = "Contact"
}

/** The chat key of an address: numbers in E.164 by the SIM's country, so `098…` and `+9198…` are one chat. */
fun senderKeys(context: Context): (String) -> String {
    val country by lazy {
        runCatching { context.getSystemService(TelephonyManager::class.java).simCountryIso.uppercase() }.getOrNull().orEmpty()
    }
    return { address ->
        val number = if (country.isNotEmpty() && Senders.type(address) == Senders.Type.NUMBER) {
            PhoneNumberUtils.formatNumberToE164(address, country)
        } else {
            null
        }
        Senders.key(address, number)
    }
}

/** Number to name and photo. Empty without the permission. */
class Contacts(private val context: Context, val keyOf: (String) -> String = senderKeys(context)) {
    private var cache: Map<String, Contact>? = null

    /** By sender key, for those of [addresses] that are saved. */
    @Synchronized
    fun find(addresses: Collection<String>): Map<String, Contact> {
        if (context.checkSelfPermission(Manifest.permission.READ_CONTACTS) != PackageManager.PERMISSION_GRANTED) {
            cache = null
            return emptyMap()
        }
        val all = cache ?: load()?.also { cache = it } ?: return emptyMap()
        return buildMap { for (a in addresses) keyOf(a).let { key -> all[key]?.let { put(key, it) } } }
    }

    // ponytail: every number is read once and kept. Look them up one by one if a phone book is ever too big for that.
    private fun load(): Map<String, Contact>? = runCatching {
        context.contentResolver.query(
            Phone.CONTENT_URI, arrayOf(Phone.NUMBER, Phone.DISPLAY_NAME, Phone.PHOTO_THUMBNAIL_URI), null, null, null,
        )?.use { c ->
            buildMap {
                while (c.moveToNext()) {
                    val number = c.getString(0) ?: continue
                    val name = c.getString(1) ?: continue
                    put(keyOf(number), Contact(name, c.getString(2)))
                }
            }
        }
    }.getOrNull()

    /** The bytes behind a [Contact.photoUri]: the thumbnail, or the full picture when there is one. */
    fun photo(uri: String, large: Boolean): ByteArray? {
        val thumb = Uri.parse(uri)
        if (thumb.authority != ContactsContract.AUTHORITY) return null
        fun read(u: Uri) = runCatching { context.contentResolver.openInputStream(u)?.use { it.readBytes() } }.getOrNull()
        // contacts/7/photo is the thumbnail, contacts/7/display_photo the picture itself.
        val full = if (large && thumb.lastPathSegment == "photo") Uri.parse(uri.removeSuffix("photo") + "display_photo") else null
        return full?.let(::read) ?: read(thumb)
    }

    @Synchronized
    fun invalidate() {
        cache = null
    }

    /** Calls [onChange] after the cache is dropped. Null without the permission. */
    fun watch(onChange: () -> Unit): ContentObserver? = runCatching {
        object : ContentObserver(Handler(Looper.getMainLooper())) {
            override fun onChange(selfChange: Boolean) {
                invalidate()
                onChange()
            }
        }.also { context.contentResolver.registerContentObserver(ContactsContract.AUTHORITY_URI, true, it) }
    }.getOrNull()
}
