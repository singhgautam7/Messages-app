package com.grs.sms

import android.content.Context
import androidx.room.withTransaction
import com.grs.sms.channel.ChatsApi
import com.grs.sms.channel.ChatsApiImpl
import com.grs.sms.channel.EngineEvent
import com.grs.sms.channel.SendApi
import com.grs.sms.channel.SendApiImpl
import com.grs.sms.channel.ThreadApi
import com.grs.sms.channel.ThreadApiImpl
import com.grs.sms.data.Changes
import com.grs.sms.data.Contacts
import com.grs.sms.data.Db
import com.grs.sms.data.Deriver
import com.grs.sms.data.Importer
import com.grs.sms.data.Index
import com.grs.sms.data.Sync
import com.grs.sms.data.SyncStateEntity
import com.grs.sms.mms.Downloader
import com.grs.sms.notify.Notifier
import com.grs.sms.receive.Receiver
import com.grs.sms.send.Sender
import com.grs.sms.store.SmsStore
import com.grs.sms.system.Alarms
import com.grs.sms.system.Engine
import com.grs.sms.system.Prompts
import com.grs.sms.system.Role
import com.grs.sms.system.Settings
import com.grs.sms.system.ShareTargets
import com.grs.sms.system.Sims
import com.grs.sms.system.Timings
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.channels.BufferOverflow
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.merge

/** The singletons, each made on first use. */
object Graph {
    /** Set by [App] before any component runs. */
    lateinit var app: Context

    val scope by lazy { CoroutineScope(SupervisorJob() + Dispatchers.Default) }
    val settings by lazy { Settings(app) }
    val role by lazy { Role(app) }
    val sims by lazy { Sims(app) }
    val timings by lazy { Timings(app) }

    /** What the UI listens to. Emit with `tryEmit`. */
    val events by lazy { MutableSharedFlow<EngineEvent>(extraBufferCapacity = 64, onBufferOverflow = BufferOverflow.DROP_OLDEST) }

    val changes by lazy { Changes(scope) }
    val store by lazy { SmsStore(app) }
    val db by lazy { Db.open(app) }
    val contacts by lazy { Contacts(app) }
    val index by lazy {
        Index(db, changes, contacts, { settings.bool("home.keepArchived") }, sims::countryIso)
            .also {
                it.onGone = notifier::cancelRead
                com.grs.sms.safety.SafetyFeature.snapshots()
                shareTargets
            }
    }
    /** Keeps the share sheet's chats current, on its own coroutine. */
    val shareTargets by lazy { ShareTargets(app, settings, db).also { it.watch(scope, allEvents) } }
    val importer by lazy { Importer(db, store, index, changes) }
    val sync by lazy { Sync(db, store, index) }
    val notifier by lazy { Notifier(app, settings) }
    val sender by lazy { Sender(app) }
    val downloader by lazy { Downloader(app) }
    val receiver by lazy { Receiver(app) }

    /** subId to slot. Empty with one SIM, so nothing shows a SIM badge. */
    fun slots(): Map<Int, Int> = sims.active().takeIf { it.size > 1 }.orEmpty().associate { it.subId to it.slot }

    val chatsApi: ChatsApi by lazy { ChatsApiImpl(db, index, store, ::slots, mark = timings::sinceStart) }
    val threadApi: ThreadApi by lazy {
        ThreadApiImpl(app, db, index, store, contacts, { sender.simChoice(it) }, { downloader.download(it) }, ::slots)
    }
    val sendApi: SendApi by lazy { SendApiImpl(sender, sims) }

    val features: List<Feature> = listOf(
        com.grs.sms.money.MoneyFeature, com.grs.sms.parcels.ParcelsFeature, com.grs.sms.rules.RulesFeature,
        com.grs.sms.compose.ComposeFeature, com.grs.sms.library.LibraryFeature, com.grs.sms.safety.SafetyFeature,
    )
    val deriver by lazy { Deriver(db, { features.mapNotNull { it.derived } }, sims::countryIso) }
    /** After new or changed messages. Reads everything again when a parser changed. */
    suspend fun derive() {
        val state = db.state()
        if (state.value("derive_version") != Deriver.VERSION) db.withTransaction {
            db.messages().deriveAgain()
            state.put(SyncStateEntity("derive_version", Deriver.VERSION))
        }
        deriver.run()
    }

    val alarms by lazy { Alarms(app, role::held, { features.mapNotNull { it.due } + sender + downloader }) }

    /** Android's dialogs and pickers, while the app is on screen. */
    @Volatile var prompts: Prompts? = null

    /** Everything the UI is told. */
    val allEvents: Flow<EngineEvent> get() = merge(events, changes.events)

    val engine by lazy { Engine() }
}
