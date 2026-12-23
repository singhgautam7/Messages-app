package com.grs.sms.safety

import android.app.Application
import com.grs.sms.Feature
import com.grs.sms.Graph
import com.grs.sms.Keep
import com.grs.sms.channel.safety.SafetyApi
import com.grs.sms.data.Importer
import com.grs.sms.data.SyncStateEntity
import io.flutter.plugin.common.BinaryMessenger
import java.io.File
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.FlowPreview
import kotlinx.coroutines.flow.debounce
import kotlinx.coroutines.launch

/** Backup, app lock, reports. */
object SafetyFeature : Feature {
    private val core by lazy { CoreKeep(Graph.db, Graph.index, Graph.changes) }
    override val keep: Keep get() = core

    val lock by lazy { AppLock({ Graph.settings.bool("privacy.appLock") }, { Graph.settings.int("privacy.lockAfter") }) }
    private val jobs by lazy { Jobs(Graph.app) }
    private var watching = false

    override fun connect(messenger: BinaryMessenger, on: Boolean) {
        SafetyApi.setUp(messenger, if (on) SafetyChannelImpl(Graph.app, lock, jobs) { Graph.prompts } else null)
        if (on && !watching) watch()
    }

    /** Once a process, from the first screen on. */
    private fun watch() {
        watching = true
        (Graph.app as Application).registerActivityLifecycleCallbacks(lock)
        snapshots()
        Graph.scope.launch(Dispatchers.IO) { runCatching { snapshot.sync() } }
    }

    private val snapshot by lazy {
        Snapshot(
            File(Graph.app.filesDir, "snapshot.json"),
            { Graph.features.mapNotNull { it.keep } },
            marked = { Graph.db.state().value(MARK) == 1L },
            mark = { Graph.db.state().put(SyncStateEntity(MARK, 1)) },
            imported = { Graph.db.state().value(Importer.DONE) == 1L },
        )
    }

    /**
     * Writes the snapshot three seconds after changes. Started with the index, so also in a process that only a
     * receiver or a notification button started. It runs beside them and delays nothing.
     */
    fun snapshots() {
        writer
    }

    @OptIn(FlowPreview::class)
    private val writer by lazy {
        // ponytail: one writer, so no lock.
        Graph.scope.launch(Dispatchers.IO, CoroutineStart.UNDISPATCHED) {
            Graph.allEvents.debounce(3_000).collect { runCatching { snapshot.sync() } }
        }
    }

    private const val MARK = "snapshot.mark"
}
