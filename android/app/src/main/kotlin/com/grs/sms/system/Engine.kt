package com.grs.sms.system

import com.grs.sms.Graph
import com.grs.sms.channel.ImportEvent
import java.util.concurrent.atomic.AtomicBoolean
import kotlinx.coroutines.flow.filterIsInstance
import kotlinx.coroutines.launch

/** Brings the index up to date: when the app opens or comes back, after a boot, and when the role returns. */
class Engine {
    @Volatile
    var importProgress = 0L to 0L
        private set

    private val watching = AtomicBoolean()
    private val running = AtomicBoolean()

    /** Returns at once and is harmless to repeat. */
    fun wake() {
        if (!Graph.role.held()) return
        if (watching.compareAndSet(false, true)) watch()
        if (!running.compareAndSet(false, true)) return
        Graph.scope.launch {
            try {
                Graph.importer.run()
                Graph.sync.quickCheck()
                Graph.sender.settle()
            } finally {
                running.set(false)
            }
        }
    }

    private fun watch() {
        Graph.scope.launch { Graph.changes.events.filterIsInstance<ImportEvent>().collect { importProgress = it.done to it.total } }
        Graph.sync.watch(Graph.app.contentResolver, Graph.scope)
        Graph.contacts.watch { Graph.scope.launch { Graph.index.refreshContacts() } }
    }
}
