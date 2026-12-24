package com.grs.sms.data

import android.Manifest
import android.app.Application
import android.content.ContentProvider
import android.content.ContentValues
import android.content.pm.ProviderInfo
import android.database.Cursor
import android.database.MatrixCursor
import android.net.Uri
import androidx.room.Room
import androidx.test.core.app.ApplicationProvider
import com.grs.sms.channel.ChatsApiImpl
import com.grs.sms.channel.Result
import com.grs.sms.channel.SimChoice
import com.grs.sms.channel.ThreadApiImpl
import com.grs.sms.store.FakeTelephony
import com.grs.sms.store.SmsStore
import com.grs.sms.store.StoreRow
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import org.robolectric.Shadows.shadowOf
import org.robolectric.shadows.ShadowContentResolver

class FakeContacts : ContentProvider() {
    val people = HashMap<String, String>()
    val starred = HashSet<String>()
    override fun onCreate() = true
    override fun query(uri: Uri, p: Array<String>?, s: String?, a: Array<String>?, o: String?): Cursor =
        MatrixCursor(p).apply { people.forEach { (number, name) -> addRow(listOf(number, name, null, if (number in starred) 1 else 0).take(p!!.size)) } }
    override fun getType(uri: Uri): String? = null
    override fun insert(uri: Uri, values: ContentValues?): Uri? = null
    override fun delete(uri: Uri, s: String?, a: Array<String>?) = 0
    override fun update(uri: Uri, v: ContentValues?, s: String?, a: Array<String>?) = 0
}

/** The whole index over the fake store, with the real sorter. */
class Fixture {
    val context: Application = ApplicationProvider.getApplicationContext()
    val fake = FakeTelephony.install(context)
    val people = FakeContacts().also {
        it.attachInfo(context, ProviderInfo().apply { authority = "com.android.contacts" })
        ShadowContentResolver.registerProviderInternal("com.android.contacts", it)
        shadowOf(context).grantPermissions(Manifest.permission.READ_CONTACTS)
    }
    var role = true
    var clock = 1_800_000_000_000
    var keepArchived = false
    val db = Room.inMemoryDatabaseBuilder(context, Db::class.java).allowMainThreadQueries().build()
    val changes = Changes(CoroutineScope(Dispatchers.Default), gatherMs = 1)
    val store = SmsStore(context, held = { role }, own = { emptyList() })
    val contacts = Contacts(context)
    val index = Index(db, changes, contacts, keepArchived = { keepArchived }, country = { "IN" }, now = { clock })
    val sync = Sync(db, store, index, Dispatchers.Unconfined, now = { clock })
    val chats = ChatsApiImpl(db, index, store, slots = { mapOf(1 to 1, 2 to 2) }, io = Dispatchers.Unconfined, now = { clock })
    val threads = ThreadApiImpl(
        context, db, index, store, contacts,
        simChoice = { SimChoice(locked = false, ask = false) },
        download = { Result(true) },
        slots = { emptyMap() },
        io = Dispatchers.Unconfined,
    )

    fun importer(batch: Int = 500) = Importer(db, store, index, changes, Dispatchers.Unconfined, batch, now = { clock })

    fun row(id: Long, address: String, body: String, date: Long, box: Int = 1, read: Boolean = false) =
        StoreRow(Kind.SMS, id, address, body, date, box = box, read = read)

    /** [count] texts from [senders] senders, one MMS in every fifty. */
    fun seed(count: Int, senders: Int = 40) {
        fake.db.beginTransaction()
        for (i in 0 until count) {
            val sender = if (i % 3 == 0) "VM-SHOP${'A' + i % senders % 26}" else "+9198000${10000 + i % senders}"
            // Ties in time, on purpose.
            if (i % 50 == 7) fake.mms(sender, listOf("+919000000000"), "picture $i", seconds = 1_700_000_000L + i / 2)
            else fake.sms(sender, "message $i", 1_700_000_000_000 + (i / 2) * 1000L, type = if (i % 7 == 0) 2 else 1, read = i % 5 != 0)
        }
        fake.db.setTransactionSuccessful()
        fake.db.endTransaction()
    }

    /** What is indexed, without the ids, to compare two ways of getting there. */
    fun snapshot(): List<String> = listOf(Kind.SMS, Kind.MMS).flatMap { kind ->
        db.messages().lights(kind).map { light ->
            val m = db.messages().byId(light.id)!!
            "$kind/${m.providerId}/${m.dateMs}/${m.category}/${m.read}/${m.state}/${m.fingerprint}/${db.messages().body(m.id)}"
        }
    }.sorted()

    /** `chat_summary` worked out from `message` alone. */
    fun fromScratch(): List<String> {
        val all = listOf(Kind.SMS, Kind.MMS).flatMap { db.messages().lights(it) }.map { db.messages().byId(it.id)!! }
        return all.groupBy { it.chatId }.flatMap { (chat, list) ->
            (list.groupBy { it.category } + (0 to list)).map { (category, rows) ->
                val last = rows.maxWith(compareBy<MessageEntity> { it.dateMs }.thenBy { it.id })
                "$chat/$category/${last.id}/${last.dateMs}/${Index.preview(db.messages().body(last.id)!!)}/${rows.count { !it.read && it.incoming }}"
            }
        }.sorted()
    }

    fun summaries() = db.chats().summaries()
        .map { "${it.chatId}/${it.category}/${it.lastMessageId}/${it.lastDate}/${it.preview}/${it.unread}" }.sorted()
}
