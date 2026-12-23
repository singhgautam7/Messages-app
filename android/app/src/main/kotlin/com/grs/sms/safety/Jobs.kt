package com.grs.sms.safety

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.net.Uri
import android.provider.DocumentsContract
import android.util.Log
import com.grs.sms.Graph
import com.grs.sms.channel.DataEvent
import com.grs.sms.channel.safety.SafetyBackupStatus
import com.grs.sms.channel.safety.SafetyError
import com.grs.sms.channel.safety.SafetyPhase
import com.grs.sms.channel.safety.SafetyPreview
import com.grs.sms.store.SmsStore
import java.io.FileNotFoundException
import java.io.InputStream
import kotlin.coroutines.coroutineContext
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.launch

private class CantOpen : RuntimeException()

/** The one backup job of the process, and what the screen is told about it. It goes on when the page is left. */
class Jobs(private val context: Context) {
    private val prefs = context.getSharedPreferences("safety", Context.MODE_PRIVATE)
    private var job: Job? = null
    private var file: Uri? = null
    private var password = ""
    private var told = 0L

    @Volatile
    private var state = State()

    private data class State(
        val phase: SafetyPhase = SafetyPhase.IDLE,
        val done: Int = 0,
        val total: Int = 0,
        val error: SafetyError = SafetyError.NONE,
        val preview: SafetyPreview? = null,
        val added: Int = 0,
        val failed: Int = 0,
        val uiSettings: String? = null,
    ) {
        override fun toString() = "State"
    }

    private val backup by lazy {
        Backup(
            // Reading needs only the permission, so a backup can still be made after the role is lost.
            context, SmsStore(context, held = { context.checkSelfPermission(Manifest.permission.READ_SMS) == PackageManager.PERMISSION_GRANTED }),
            Graph.contacts.keyOf, { Graph.features.mapNotNull { it.keep } },
            Graph.settings::getAll, { key, value -> Graph.settings.set(key, value) }, Graph.sims::active, Graph.sims::countryIso,
            indexAgain = {
                if (Graph.importer.done()) {
                    Graph.sync.reconcile()
                    Graph.derive()
                } else Graph.engine.wake()
            },
        )
    }

    fun status() = state.let {
        SafetyBackupStatus(
            it.phase, it.done.toLong(), it.total.toLong(), it.error, it.preview, it.added.toLong(), it.failed.toLong(),
            prefs.getLong("lastExport", 0), it.uiSettings,
        )
    }

    private fun set(next: State) {
        state = next
        told = 0
        Graph.events.tryEmit(DataEvent("backup"))
    }

    private fun progress(done: Int, total: Int) {
        state = state.copy(done = done, total = total)
        val now = System.currentTimeMillis()
        if (now - told < 250) return
        told = now
        Graph.events.tryEmit(DataEvent("backup"))
    }

    val busy get() = job?.isActive == true

    private fun input(uri: Uri): InputStream = try {
        context.contentResolver.openInputStream(uri) ?: throw CantOpen()
    } catch (e: FileNotFoundException) {
        throw CantOpen()
    } catch (e: SecurityException) {
        throw CantOpen()
    }

    private fun run(start: State, block: suspend () -> Unit) {
        if (busy) return
        set(start)
        job = Graph.scope.launch(Dispatchers.IO) {
            try {
                block()
            } catch (e: CancellationException) {
                throw e
            } catch (e: Throwable) {
                // OutOfMemoryError and a too deeply nested file included: a file can't crash the app. The class only is logged.
                Log.w("Safety", "backup job: ${e.javaClass.simpleName}")
                when (e) {
                    is WrongPassword -> set(State(SafetyPhase.NEED_PASSWORD, error = SafetyError.WRONG_PASSWORD))
                    is NewerFile -> set(State(SafetyPhase.FAILED, error = SafetyError.NEWER_VERSION))
                    is CantOpen -> set(State(SafetyPhase.FAILED, error = SafetyError.CANT_OPEN))
                    else -> set(State(SafetyPhase.FAILED, error = if (start.phase == SafetyPhase.WRITING) SafetyError.NOT_SAVED else SafetyError.CANT_READ))
                }
            }
        }
    }

    fun export(to: Uri, password: String, uiSettings: String) = run(State(SafetyPhase.WRITING)) {
        val choice = Choice(Graph.settings.bool("backup.otp"), Graph.settings.bool("backup.media"), Graph.settings.bool("backup.settings"))
        val scope = coroutineContext
        try {
            val count = (context.contentResolver.openOutputStream(to, "wt") ?: throw CantOpen()).use {
                backup.export(it, password, uiSettings, choice, { scope.ensureActive() }, ::progress)
            }
            prefs.edit().putLong("lastExport", System.currentTimeMillis()).apply()
            set(State(SafetyPhase.SAVED, done = count, total = count))
        } catch (e: Throwable) {
            // No half written file is left behind.
            runCatching { DocumentsContract.deleteDocument(context.contentResolver, to) }
            throw e
        }
    }

    fun picked(uri: Uri) {
        cancel()
        file = uri
        password = ""
        run(State(SafetyPhase.READING)) {
            if (backup.needsPassword(input(uri))) set(State(SafetyPhase.NEED_PASSWORD)) else scan()
        }
    }

    fun open(password: String) {
        this.password = password
        run(State(SafetyPhase.READING)) { scan() }
    }

    private suspend fun scan() {
        val uri = file ?: return
        val scope = coroutineContext
        val s = backup.scan({ input(uri) }, password, { scope.ensureActive() }) { progress(it, 0) }
        val preview = SafetyPreview(
            s.fromXml, s.messages.toLong(), s.oldestMs, s.newestMs, s.already.toLong(), s.files.toLong(),
            s.unknownSim.toLong(), s.asSlot.toLong(),
        )
        set(State(SafetyPhase.PREVIEW, total = s.messages, preview = preview))
    }

    fun restore() {
        val uri = file ?: return
        val preview = state.preview ?: return
        val total = preview.messages.toInt()
        if (!Graph.role.held()) return set(state.copy(error = SafetyError.NO_ROLE))
        if (context.filesDir.usableSpace < LOW_SPACE) return set(state.copy(error = SafetyError.STORAGE_FULL))
        run(State(SafetyPhase.RESTORING, total = total, preview = preview)) {
            val scope = coroutineContext
            val result = backup.restore({ input(uri) }, password, total, { scope.ensureActive() }, ::progress)
            set(State(SafetyPhase.RESTORED, total, total, preview = preview, added = result.added, failed = result.failed, uiSettings = result.uiSettings))
        }
    }

    fun cancel() {
        job?.cancel()
        job = null
        set(State())
    }

    private companion object {
        const val LOW_SPACE = 50L * 1024 * 1024
    }
}
