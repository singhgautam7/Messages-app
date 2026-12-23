package com.grs.sms

import android.content.Intent
import android.os.Bundle
import android.os.Process
import android.os.SystemClock
import android.view.WindowManager
import com.grs.sms.channel.Channels
import com.grs.sms.channel.EventsApiImpl
import com.grs.sms.channel.LaunchEvent
import com.grs.sms.channel.SettingsApiImpl
import com.grs.sms.channel.Status
import com.grs.sms.channel.StatusEvent
import com.grs.sms.channel.SystemApiImpl
import com.grs.sms.notify.OnScreen
import com.grs.sms.system.LaunchParser
import com.grs.sms.system.Prompts
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.async
import kotlinx.coroutines.launch

class MainActivity : FlutterActivity() {
    private val prompts = Prompts(this)
    private val system by lazy {
        SystemApiImpl(
            applicationContext, Graph.role, Graph.sims, Graph.timings, { prompts }, { Graph.engine.importProgress },
            Graph.engine::listShown,
        )
    }
    private val channels by lazy {
        Channels(
            system, SettingsApiImpl(Graph.settings), EventsApiImpl(Graph.allEvents),
            Graph.chatsApi, Graph.threadApi, Graph.sendApi,
        )
    }
    private val parser = LaunchParser { Graph.threadApi.chatFor(it) }
    private var lastStatus: Status? = null
    private var secureWatch: Job? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        val now = SystemClock.elapsedRealtime()
        super.onCreate(savedInstanceState)
        applySecure()
        secureWatch = Graph.scope.launch(Dispatchers.Main) {
            Graph.settings.changes.collect { if (it == SECURE) applySecure() }
        }
        // A recreated activity, or one reopened from recents, has had its intent already.
        if (savedInstanceState != null) return
        // A process that is only seconds old was started for this screen, so its start counts.
        val born = Process.getStartElapsedRealtime()
        system.startedAt = if (now - born < COLD_MS) born else now
        if (intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY == 0) open(intent, announce = false)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        open(intent, announce = true)
    }

    private fun open(intent: Intent, announce: Boolean) {
        if (intent.action == Intent.ACTION_MAIN && intent.data == null && !intent.hasExtra(LaunchParser.EXTRA_CHAT_ID)) return
        val launch = Graph.scope.async { parser.parse(intent) }
        system.launch = launch
        if (announce) Graph.scope.launch {
            if (launch.await() != null) Graph.events.tryEmit(LaunchEvent(System.currentTimeMillis()))
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channels.setUp(flutterEngine.dartExecutor.binaryMessenger)
        Graph.features.forEach { it.connect(flutterEngine.dartExecutor.binaryMessenger, true) }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        channels.tearDown(flutterEngine.dartExecutor.binaryMessenger)
        Graph.features.forEach { it.connect(flutterEngine.dartExecutor.binaryMessenger, false) }
        OnScreen.chat = 0
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onResume() {
        super.onResume()
        OnScreen.foreground = true
        Graph.prompts = prompts
        Graph.engine.wake()
        Graph.scope.launch(Dispatchers.Main) {
            val status = system.status().copy(importDone = 0, importTotal = 0)
            val last = lastStatus
            lastStatus = status
            if (last != null && last != status) Graph.events.tryEmit(StatusEvent(reason(last, status)))
        }
    }

    private fun reason(a: Status, b: Status) = when {
        a.isDefault != b.isDefault -> "role"
        a.sims != b.sims -> "sim"
        a.storageFull != b.storageFull -> "storage"
        else -> "permission"
    }

    override fun onPause() {
        OnScreen.foreground = false
        super.onPause()
    }

    override fun onDestroy() {
        secureWatch?.cancel()
        if (Graph.prompts === prompts) Graph.prompts = null
        super.onDestroy()
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        prompts.onActivityResult(requestCode, resultCode, data)
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        prompts.onPermissionResult(requestCode)
    }

    private fun applySecure() {
        if (Graph.settings.bool(SECURE)) window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
        else window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
    }

    private companion object {
        const val SECURE = "privacy.secure"
        const val COLD_MS = 10_000
    }
}
