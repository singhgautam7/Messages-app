package com.grs.sms.channel

import android.Manifest
import android.app.ActivityManager
import android.app.AlarmManager
import android.app.NotificationManager
import android.content.ClipData
import android.content.ClipDescription
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.PersistableBundle
import android.os.SystemClock
import android.provider.Settings
import com.grs.sms.Graph
import com.grs.sms.system.Consent
import com.grs.sms.system.Prompts
import com.grs.sms.system.Role
import com.grs.sms.system.Sims
import com.grs.sms.system.Timings
import kotlinx.coroutines.Deferred

/**
 * [prompts] is null without an activity. [importProgress] is done and total.
 */
class SystemApiImpl(
    private val context: Context,
    private val role: Role,
    private val sims: Sims,
    private val timings: Timings,
    private val prompts: () -> Prompts?,
    private val importProgress: () -> Pair<Long, Long> = { 0L to 0L },
    private val onListShown: () -> Unit = {},
    /** Contacts or phone became allowed. */
    private val onAllowed: () -> Unit = { Graph.engine.allowed() },
) : SystemApi {
    private var contactsWere: Boolean? = null
    private var phoneWas: Boolean? = null

    /** What the app was opened with, not yet taken. */
    var launch: Deferred<Launch?>? = null

    /** `elapsedRealtime` of the start being timed, until the list shows. */
    var startedAt: Long? = null

    override suspend fun status(): Status {
        val notifications = context.getSystemService(NotificationManager::class.java)
        val (done, total) = importProgress()
        val contacts = Consent.allowed(context, Manifest.permission.READ_CONTACTS)
        val phone = Consent.allowed(context, Manifest.permission.READ_PHONE_STATE)
        // Here, so that it runs however it was allowed: our button, another of our dialogs, or Android's settings.
        if (contactsWere == false && contacts || phoneWas == false && phone) onAllowed()
        // Off in Android too, and we are the SMS app: from here Android's own switch decides, so turning it on there works.
        if (role.held() && !notifications.areNotificationsEnabled()) Consent.set(context, Manifest.permission.POST_NOTIFICATIONS, declined = false)
        contactsWere = contacts
        phoneWas = phone
        return Status(
            isDefault = role.held(),
            wasDefault = role.wasHeld,
            sms = granted(Manifest.permission.READ_SMS) && granted(Manifest.permission.SEND_SMS) &&
                granted(Manifest.permission.RECEIVE_SMS),
            contacts = contacts,
            phone = phone,
            microphone = Consent.allowed(context, Manifest.permission.RECORD_AUDIO),
            notifications = notifications.areNotificationsEnabled() &&
                !Consent.declined(context, Manifest.permission.POST_NOTIFICATIONS),
            exactAlarms = Build.VERSION.SDK_INT < Build.VERSION_CODES.S ||
                context.getSystemService(AlarmManager::class.java).canScheduleExactAlarms(),
            fullScreen = Build.VERSION.SDK_INT < Build.VERSION_CODES.UPSIDE_DOWN_CAKE ||
                notifications.canUseFullScreenIntent(),
            backgroundRestricted = context.getSystemService(ActivityManager::class.java).isBackgroundRestricted,
            // ponytail: a fixed floor. Store write failures (E-48) are the exact signal.
            storageFull = context.filesDir.usableSpace < LOW_SPACE,
            sims = sims.active().size.toLong(),
            importDone = done,
            importTotal = total,
            // AOSP's own key, readable by apps. A phone without it says nothing.
            lockScreenShows = runCatching {
                Settings.Secure.getInt(context.contentResolver, "lock_screen_allow_private_notifications") == 1
            }.getOrNull(),
        )
    }

    private fun granted(name: String) = context.checkSelfPermission(name) == PackageManager.PERMISSION_GRANTED

    override suspend fun requestRole(): Boolean {
        if (role.held()) return true
        val prompts = prompts() ?: return false
        val intent = role.requestIntent() ?: return false
        runCatching { prompts.show(intent) }
        return role.held()
    }

    private fun nameOf(permission: Permission) = when (permission) {
        Permission.CONTACTS -> Manifest.permission.READ_CONTACTS
        Permission.PHONE -> Manifest.permission.READ_PHONE_STATE
        Permission.MICROPHONE -> Manifest.permission.RECORD_AUDIO
        Permission.NOTIFICATIONS -> Manifest.permission.POST_NOTIFICATIONS
    }

    override fun declinePermission(permission: Permission) {
        // Before Android 13 there is nothing to say no to.
        if (permission == Permission.NOTIFICATIONS && Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return
        Consent.set(context, nameOf(permission), declined = true)
    }

    override suspend fun requestPermission(permission: Permission): Boolean {
        val name = nameOf(permission)
        // Before Android 13 notifications are only a switch in settings.
        if (permission == Permission.NOTIFICATIONS && Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
            val on = context.getSystemService(NotificationManager::class.java).areNotificationsEnabled()
            if (!on) openPage(SystemPage.NOTIFICATIONS, null)
            return on
        }
        // Prompts keeps the yes or the no.
        val outcome = prompts()?.ask(name) ?: return Consent.allowed(context, name)
        if (outcome == Prompts.Outcome.BLOCKED) {
            Consent.sentToSettings(context, name)
            openPage(if (permission == Permission.NOTIFICATIONS) SystemPage.NOTIFICATIONS else SystemPage.APP, null)
        }
        return outcome == Prompts.Outcome.GRANTED
    }

    override fun openPage(page: SystemPage, channel: String?) {
        if (!start(pageIntent(page, channel))) start(pageIntent(SystemPage.APP, null))
    }

    private fun pageIntent(page: SystemPage, channel: String?): Intent {
        val own = Uri.fromParts("package", context.packageName, null)
        fun details() = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, own)
        fun notifications(action: String) = Intent(action).putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName)
        return when (page) {
            SystemPage.APP -> details()
            SystemPage.NOTIFICATIONS -> notifications(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
            SystemPage.CHANNEL ->
                if (channel == null) notifications(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                else notifications(Settings.ACTION_CHANNEL_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_CHANNEL_ID, channel)
            // Android's page with "Sensitive notifications". No public constant.
            SystemPage.LOCK_SCREEN -> Intent("android.settings.NOTIFICATION_SETTINGS")
            SystemPage.EXACT_ALARMS ->
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM, own)
                else details()
            SystemPage.FULL_SCREEN ->
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                    Intent(Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT, own)
                } else details()
            SystemPage.SIM -> Intent(Settings.ACTION_NETWORK_OPERATOR_SETTINGS)
            SystemPage.NETWORK -> Intent(Settings.ACTION_WIRELESS_SETTINGS)
            SystemPage.DATA -> Intent(Settings.ACTION_DATA_ROAMING_SETTINGS)
            SystemPage.STORAGE -> Intent(Settings.ACTION_INTERNAL_STORAGE_SETTINGS)
            SystemPage.BATTERY -> Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)
        }
    }

    private fun start(intent: Intent): Boolean = runCatching {
        val activity = prompts()?.activity
        if (activity != null) activity.startActivity(intent)
        else context.startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
    }.isSuccess

    override fun copy(text: String, sensitive: Boolean) {
        val clip = ClipData.newPlainText("", text)
        // The constant is the literal key, which Android before 13 reads as well.
        if (sensitive) {
            clip.description.extras = PersistableBundle().apply { putBoolean(ClipDescription.EXTRA_IS_SENSITIVE, true) }
        }
        context.getSystemService(ClipboardManager::class.java).setPrimaryClip(clip)
    }

    override fun dial(number: String) {
        start(Intent(Intent.ACTION_DIAL, Uri.fromParts("tel", number, null)))
    }

    override suspend fun openLink(url: String): Boolean {
        val uri = Uri.parse(url.trim()).normalizeScheme()
        if (uri.scheme != "http" && uri.scheme != "https") return false
        return start(Intent(Intent.ACTION_VIEW, uri).addCategory(Intent.CATEGORY_BROWSABLE))
    }

    override suspend fun takeLaunch(): Launch? = launch.also { launch = null }?.await()

    override fun listShown() {
        onListShown()
        val from = startedAt ?: return
        startedAt = null
        timings.add("start", SystemClock.elapsedRealtime() - from)
    }

    override fun addTiming(name: String, ms: Long) = timings.add(name, ms)

    override suspend fun timings(): List<Timing> =
        timings.all().map { Timing(it.name, it.lastMs, it.medianMs, it.count.toLong()) }

    private companion object {
        const val LOW_SPACE = 50L * 1024 * 1024
    }
}
