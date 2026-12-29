package com.grs.sms.system

import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import kotlinx.coroutines.CompletableDeferred

/**
 * Android's dialogs for one activity. The activity passes its two result callbacks on.
 * Main thread only. A new request ends the one before it.
 */
class Prompts(val activity: Activity) {
    /** DISMISSED: the dialog went away without an answer. */
    enum class Outcome { GRANTED, DENIED, DISMISSED, BLOCKED }

    private var intent: CompletableDeferred<Unit>? = null
    private var permission: CompletableDeferred<Unit>? = null

    private var answer: Intent? = null

    /** Null when the user backed out. */
    suspend fun result(request: Intent): Intent? {
        show(request)
        return answer
    }

    /** Returns when the screen closes. */
    suspend fun show(request: Intent) {
        answer = null
        intent?.complete(Unit)
        val done = CompletableDeferred<Unit>().also { intent = it }
        activity.startActivityForResult(request, INTENT)
        done.await()
    }

    /**
     * BLOCKED: Android answered without showing its dialog, so only the settings page can change it.
     * A yes and an explicit no are kept in [Consent], whoever asked.
     */
    suspend fun ask(name: String): Outcome {
        if (granted(name)) return allowed(name)
        val prefs = activity.getSharedPreferences("engine_system", Activity.MODE_PRIVATE)
        val askedBefore = prefs.getBoolean(name, false)
        val rationale = activity.shouldShowRequestPermissionRationale(name)
        permission?.complete(Unit)
        val done = CompletableDeferred<Unit>().also { permission = it }
        activity.requestPermissions(arrayOf(name), PERMISSION)
        done.await()
        prefs.edit().putBoolean(name, true).apply()
        val after = activity.shouldShowRequestPermissionRationale(name)
        return when {
            granted(name) -> allowed(name)
            askedBefore && !rationale && !after -> Outcome.BLOCKED
            // "Don't allow" turns the rationale on, and the second one turns it off. Back or a tap outside does neither.
            rationale || after -> Outcome.DENIED.also { Consent.set(activity, name, declined = true) }
            else -> Outcome.DISMISSED
        }
    }

    private fun allowed(name: String) = Outcome.GRANTED.also { Consent.set(activity, name, declined = false) }

    private fun granted(name: String) = activity.checkSelfPermission(name) == PackageManager.PERMISSION_GRANTED

    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != INTENT) return
        answer = if (resultCode == Activity.RESULT_OK) data ?: Intent() else null
        intent?.complete(Unit)
    }

    fun onPermissionResult(requestCode: Int) {
        if (requestCode == PERMISSION) permission?.complete(Unit)
    }

    private companion object {
        const val INTENT = 7101
        const val PERMISSION = 7102
    }
}
