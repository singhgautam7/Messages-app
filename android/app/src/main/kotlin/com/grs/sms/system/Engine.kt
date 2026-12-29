package com.grs.sms.system

import android.Manifest
import android.content.Context
import android.database.ContentObserver
import com.grs.sms.Graph
import com.grs.sms.channel.ImportEvent
import java.util.concurrent.atomic.AtomicBoolean
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Job
import kotlinx.coroutines.flow.filterIsInstance
import kotlinx.coroutines.launch
import kotlinx.coroutines.withTimeoutOrNull

/** Brings the index up to date: when the app opens or comes back, after a boot, and when the role returns. */
class Engine {
    @Volatile
    var importProgress = 0L to 0L
        private set

    private val watching = AtomicBoolean()
    private val running = AtomicBoolean()
    private val listShown = CompletableDeferred<Unit>()

    /** The first chats are on screen, so checking the store no longer competes with reading them. */
    fun listShown() {
        listShown.complete(Unit)
    }

    @Volatile
    private var work: Job? = null

    /** Returns at once and is harmless to repeat. The job of the run going on, for a receiver to wait for. */
    fun wake(): Job? {
        if (!Graph.role.held()) return null
        if (watching.compareAndSet(false, true)) watch()
        if (!running.compareAndSet(false, true)) return work
        return Graph.scope.launch {
            try {
                // First: it needs only the index, and a receiver has little time.
                Graph.sender.settle()
                // Nothing to import: let the list come first. A boot or a receiver has no list, so not for long.
                if (Graph.importer.done()) withTimeoutOrNull(LIST_MS) { listShown.await() }
                Graph.importer.run()
                Graph.sync.quickCheck()
                Graph.derive()
                Graph.alarms.run()
            } finally {
                running.set(false)
            }
        }.also { work = it }
    }

    private fun watch() {
        Graph.scope.launch { Graph.changes.events.filterIsInstance<ImportEvent>().collect { importProgress = it.done to it.total } }
        Graph.sync.watch(Graph.app.contentResolver, Graph.scope)
        watchContacts()
        // Android ends the process when a permission is turned off, so what the names were last read with is kept.
        val prefs = Graph.app.getSharedPreferences("engine_system", Context.MODE_PRIVATE)
        val allowed = Consent.allowed(Graph.app, Manifest.permission.READ_CONTACTS)
        if (allowed != prefs.getBoolean(NAMED, true)) {
            Graph.scope.launch {
                Graph.index.refreshContacts()
                prefs.edit().putBoolean(NAMED, allowed).apply()
            }
        }
    }

    /** Null without Android's permission, and tried again by [allowed]. */
    private var contactsWatch: ContentObserver? = null

    @Synchronized
    private fun watchContacts() {
        if (contactsWatch == null) contactsWatch = Graph.contacts.watch { Graph.scope.launch { Graph.index.refreshContacts() } }
    }

    /** Contacts or phone became allowed: names, photos and SIMs show without a restart. */
    fun allowed() {
        if (!watching.get()) return // Nothing is read yet. The first run of [wake] reads with it.
        watchContacts()
        Graph.scope.launch {
            Graph.index.refreshContacts()
            // Also for the SIMs, which the list reads as it loads.
            Graph.changes.chats(emptyList(), emptyList())
        }
    }

    private companion object {
        const val LIST_MS = 3_000L
        const val NAMED = "contacts_named"
    }
}
