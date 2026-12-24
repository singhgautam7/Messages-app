package com.grs.sms.safety

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import com.grs.sms.Graph
import com.grs.sms.channel.safety.SafetyApi
import com.grs.sms.channel.safety.SafetyAppInfo
import com.grs.sms.channel.safety.SafetyLock
import com.grs.sms.system.Prompts
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

private const val SUPPORT = "singhgautam.dev@gmail.com"

class SafetyChannelImpl(
    private val context: Context,
    private val lock: AppLock,
    private val jobs: Jobs,
    private val prompts: () -> Prompts?,
) : SafetyApi {
    private val prefs = context.getSharedPreferences("safety", Context.MODE_PRIVATE)

    override fun lockState(): SafetyLock {
        lock.check(context)
        val secure = lock.secure(context)
        return SafetyLock(
            Graph.settings.bool("privacy.appLock"), lock.locked, secure,
            if (secure) null else NO_SCREEN_LOCK,
        )
    }

    override suspend fun unlock(): Boolean = withContext(Dispatchers.Main) { prompts()?.let { lock.ask(it) } ?: false }

    override suspend fun confirmLock(): Boolean {
        if (prefs.getBoolean(CONFIRMED, false)) return true
        val passed = lock.secure(context) && unlock()
        if (passed) prefs.edit().putBoolean(CONFIRMED, true).apply()
        return passed
    }

    override fun lockOff() {
        prefs.edit().remove(CONFIRMED).apply()
        lock.off()
    }

    override fun coverDone() = lock.uncover()

    override fun backupStatus() = jobs.status()

    private suspend fun pick(intent: Intent): Uri? = withContext(Dispatchers.Main) {
        prompts()?.let { runCatching { it.result(intent) }.getOrNull()?.data }
    }

    override suspend fun exportInfo() = withContext(Dispatchers.IO) { exportInfo(Graph.db, Graph.store) }

    override suspend fun maskedMessage(chatId: Long) = withContext(Dispatchers.IO) { maskedMessage(Graph.db, chatId) }

    override suspend fun export(password: String, uiSettings: String): Boolean {
        if (jobs.busy) return false
        val name = "Messages-${SimpleDateFormat("yyyy-MM-dd", Locale.ROOT).format(Date())}.smsbackup"
        val to = pick(
            Intent(Intent.ACTION_CREATE_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE)
                .setType("application/octet-stream").putExtra(Intent.EXTRA_TITLE, name),
        ) ?: return false
        jobs.export(to, password, uiSettings)
        return true
    }

    override suspend fun pickBackup(): Boolean {
        if (jobs.busy) return false
        // Any type: files from other apps come with all sorts of types.
        val from = pick(Intent(Intent.ACTION_OPEN_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType("*/*")) ?: return false
        jobs.picked(from)
        return true
    }

    override fun openBackup(password: String) = jobs.open(password)
    override fun confirmRestore() = jobs.restore()
    override fun cancelBackup() = jobs.cancel()

    override fun appInfo() = SafetyAppInfo(
        runCatching { context.packageManager.getPackageInfo(context.packageName, 0).versionName }.getOrNull().orEmpty(),
        listOf(Build.MANUFACTURER.replaceFirstChar(Char::uppercase), Build.MODEL).joinToString(" "),
        "${Build.VERSION.RELEASE}",
    )

    override fun sendMail(subject: String, body: String): Boolean {
        val intent = Intent(Intent.ACTION_SENDTO, Uri.parse("mailto:$SUPPORT"))
            .putExtra(Intent.EXTRA_EMAIL, arrayOf(SUPPORT))
            .putExtra(Intent.EXTRA_SUBJECT, subject)
            .putExtra(Intent.EXTRA_TEXT, body)
        return runCatching {
            val activity = prompts()?.activity
            if (activity != null) activity.startActivity(intent) else context.startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        }.isSuccess
    }

    private companion object {
        const val CONFIRMED = "lockConfirmed"
        const val NO_SCREEN_LOCK = "Set up a screen lock on your phone first."
    }
}
