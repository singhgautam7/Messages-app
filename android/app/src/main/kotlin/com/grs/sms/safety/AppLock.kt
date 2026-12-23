package com.grs.sms.safety

import android.app.Activity
import android.app.Application
import android.app.KeyguardManager
import android.content.Context
import android.hardware.biometrics.BiometricManager
import android.hardware.biometrics.BiometricPrompt
import android.os.Build
import android.os.Bundle
import android.os.CancellationSignal
import android.os.SystemClock
import android.util.TypedValue
import android.view.View
import android.view.ViewGroup
import com.grs.sms.MainActivity
import com.grs.sms.system.Prompts
import kotlin.coroutines.resume
import kotlinx.coroutines.suspendCancellableCoroutine

/** [stoppedAt] null: the process is new. */
fun mustLock(enabled: Boolean, stoppedAt: Long?, now: Long, afterMinutes: Int): Boolean =
    enabled && (stoppedAt == null || now - stoppedAt >= afterMinutes * 60_000L)

/**
 * The lock over the app's screens. Flutter draws it; this decides when, shows Android's prompt, and lays a
 * plain cover over the activity while it is away, so the first frame back shows nothing.
 */
class AppLock(private val enabled: () -> Boolean, private val afterMinutes: () -> Int) : Application.ActivityLifecycleCallbacks {
    var locked = false
        private set
    private var seen = false
    private var stoppedAt: Long? = null
    private var asking = false
    private var cover: View? = null

    fun secure(context: Context): Boolean = context.getSystemService(KeyguardManager::class.java).isDeviceSecure

    /** Also for the first call of a process, which can come before the activity starts. */
    fun check(context: Context) {
        if (!enabled() || !secure(context)) locked = false
        else if (!seen) locked = true
        seen = true
    }

    override fun onActivityStarted(activity: Activity) {
        // The alert and the notification buttons' activities are not the app being used.
        if (activity !is MainActivity || asking) return
        if (mustLock(enabled(), stoppedAt, SystemClock.elapsedRealtime(), afterMinutes()) && secure(activity)) locked = true
        stoppedAt = null
        seen = true
    }

    override fun onActivityStopped(activity: Activity) {
        if (activity !is MainActivity || activity.isChangingConfigurations || asking) return
        stoppedAt = SystemClock.elapsedRealtime()
        val on = enabled()
        // Recents must not show what the lock hides.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) activity.setRecentsScreenshotEnabled(!on)
        if (!on || cover != null) return
        cover = View(activity).also {
            val colour = TypedValue().apply { activity.theme.resolveAttribute(android.R.attr.colorBackground, this, true) }
            it.setBackgroundColor(colour.data)
            (activity.window.decorView as ViewGroup).addView(it, ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT)
        }
    }

    fun uncover() {
        cover?.let { (it.parent as? ViewGroup)?.removeView(it) }
        cover = null
    }

    fun off() {
        locked = false
        uncover()
    }

    /** Android's prompt, with the screen lock allowed. True without a screen lock: there is nothing to ask. */
    suspend fun ask(prompts: Prompts): Boolean {
        val activity = prompts.activity
        if (!secure(activity)) return true.also { locked = false }
        if (asking) return false
        asking = true
        val passed = try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) biometric(activity) else credential(prompts)
        } finally {
            asking = false
        }
        if (passed) locked = false
        return passed
    }

    /** Android 10 has no prompt with the screen lock that is worth having, so the screen lock itself. */
    @Suppress("DEPRECATION")
    private suspend fun credential(prompts: Prompts): Boolean {
        val intent = prompts.activity.getSystemService(KeyguardManager::class.java)
            .createConfirmDeviceCredentialIntent(TITLE, null) ?: return true
        return prompts.result(intent) != null
    }

    @androidx.annotation.RequiresApi(Build.VERSION_CODES.R)
    private suspend fun biometric(activity: Activity): Boolean = suspendCancellableCoroutine { done ->
        val cancel = CancellationSignal()
        done.invokeOnCancellation { cancel.cancel() }
        val callback = object : BiometricPrompt.AuthenticationCallback() {
            override fun onAuthenticationSucceeded(result: BiometricPrompt.AuthenticationResult) = done.resume(true)
            override fun onAuthenticationError(code: Int, message: CharSequence) = done.resume(false)
        }
        BiometricPrompt.Builder(activity)
            .setTitle(TITLE)
            .setAllowedAuthenticators(
                BiometricManager.Authenticators.BIOMETRIC_WEAK or BiometricManager.Authenticators.DEVICE_CREDENTIAL,
            )
            .build()
            .authenticate(cancel, activity.mainExecutor, callback)
    }

    override fun onActivityCreated(activity: Activity, state: Bundle?) = Unit
    /** The screens take the cover away themselves. This is for when they can't, so it never stays. */
    override fun onActivityResumed(activity: Activity) {
        cover?.postDelayed({ if (!locked) uncover() }, 2_000)
    }

    override fun onActivityPaused(activity: Activity) = Unit
    override fun onActivitySaveInstanceState(activity: Activity, state: Bundle) = Unit
    override fun onActivityDestroyed(activity: Activity) {
        if (cover?.context === activity) cover = null
    }

    private companion object {
        const val TITLE = "Unlock Messages"
    }
}
