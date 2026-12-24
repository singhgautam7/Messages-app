package com.grs.sms.notify

import android.app.Activity
import android.app.KeyguardManager
import android.content.Context
import android.content.Intent
import android.media.AudioManager
import android.net.Uri
import android.os.Bundle
import android.text.format.DateFormat
import android.view.View
import android.widget.TextView
import com.grs.sms.Category
import com.grs.sms.Graph
import com.grs.sms.R
import java.lang.ref.WeakReference
import java.util.Date

/** Never over a call: ringing or talking. */
internal fun inCall(context: Context): Boolean =
    context.getSystemService(AudioManager::class.java).mode.let { it != AudioManager.MODE_NORMAL }

/**
 * A rule's full screen alert (boards R10 and R11). Native and small. One at a time: more matching messages update this
 * screen, with a count. The note is the user's own, the message follows the lock screen setting.
 */
class AlertActivity : Activity() {
    private val tags = LinkedHashSet<String>()
    private val seen = HashSet<String>()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (inCall(this)) return finish()
        setContentView(R.layout.alert)
        open = WeakReference(this)
        findViewById<View>(R.id.dismiss).setOnClickListener { finish() }
        findViewById<View>(R.id.read).setOnClickListener {
            tags.forEach {
                sendBroadcast(Intent(this, ActionReceiver::class.java).setAction(ActionReceiver.READ).putExtra(ActionReceiver.TAG, it))
            }
            finish()
        }
        findViewById<View>(R.id.open).setOnClickListener { openMessage() }
        add(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        add(intent)
    }

    override fun onResume() {
        super.onResume()
        show()
    }

    override fun onDestroy() {
        if (open?.get() === this) open = null
        super.onDestroy()
    }

    private fun add(next: Intent) {
        // The same alert can come both ways, from Android and from the notifier.
        if (!seen.add("${next.getStringExtra(TAG)} ${next.getLongExtra(REF, 0)} ${next.getLongExtra(TIME, 0)}")) return
        intent = next
        next.getStringExtra(TAG)?.let(tags::add)
        show()
    }

    private fun show() {
        if (findViewById<View>(R.id.note) == null) return
        val e = intent
        val settings = Graph.settings
        val locked = getSystemService(KeyguardManager::class.java).isKeyguardLocked
        val full = runCatching { settings.string("notify.lockScreen") }.getOrDefault("nothing") == "full"
        // The same words as the notification's locked version.
        val words = if (!locked) null else Notifier.lockWords(
            this, settings, Category.entries.firstOrNull { it.id == e.getIntExtra(CATEGORY, 0) },
            e.getStringExtra(SENDER).orEmpty(), e.getStringExtra(BODY).orEmpty(), e.getBooleanExtra(OTP, false),
        )
        val note = e.getStringExtra(NOTE)
        findViewById<View>(R.id.note_label).visibility = if (note == null) View.GONE else View.VISIBLE
        text(R.id.note, note)
        // Locked with the sender only: the heading says what came, and the name of a bank or shop stays off it.
        val heading = words?.first?.takeIf { it != e.getStringExtra(SENDER) && it != getString(R.string.notify_app) }
        val sender = if (heading != null) getString(R.string.notify_app) else words?.first ?: e.getStringExtra(SENDER).orEmpty()
        text(R.id.sender, sender)
        findViewById<TextView>(R.id.initial).text = sender.firstOrNull(Char::isLetter)?.uppercase() ?: "#"
        val time = DateFormat.getTimeFormat(this).format(Date(e.getLongExtra(TIME, 0)))
        val slot = e.getIntExtra(SLOT, 0)
        text(R.id.time, if (slot > 0) getString(R.string.alert_sim, time, slot) else time)
        val amount = e.getStringExtra(AMOUNT)
        text(R.id.amount, heading ?: if (!locked) amount else amount?.takeIf { full }?.let { Notifier.mask(it, null) })
        text(R.id.body, words?.second ?: e.getStringExtra(BODY))
        text(R.id.count, if (seen.size > 1) getString(R.string.alert_count, seen.size) else null)
    }

    private fun text(id: Int, value: String?) = findViewById<TextView>(id).run {
        text = value
        visibility = if (value.isNullOrEmpty()) View.GONE else View.VISIBLE
    }

    private fun openMessage() {
        val go = {
            startActivity(openChat(this, intent.getLongExtra(CHAT, 0)))
            finish()
        }
        val keyguard = getSystemService(KeyguardManager::class.java)
        if (!keyguard.isKeyguardLocked) return go()
        keyguard.requestDismissKeyguard(
            this,
            object : KeyguardManager.KeyguardDismissCallback() {
                override fun onDismissSucceeded() = go()
            },
        )
    }

    companion object {
        private const val TAG = "tag"
        private const val REF = "ref"
        private const val NOTE = "note"
        private const val SENDER = "sender"
        private const val TIME = "time"
        private const val SLOT = "slot"
        private const val AMOUNT = "amount"
        private const val BODY = "body"
        private const val OTP = "otp"
        private const val CHAT = "chat"
        private const val CATEGORY = "category"

        /** The one on screen. */
        @Volatile private var open: WeakReference<AlertActivity>? = null

        fun intent(context: Context, p: Post, tag: String, amount: String?): Intent =
            Intent(context, AlertActivity::class.java)
                .setData(Uri.fromParts("alert", tag, null))
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_NO_USER_ACTION)
                .putExtra(TAG, tag)
                .putExtra(REF, p.ref)
                .putExtra(NOTE, p.rule?.note)
                .putExtra(SENDER, p.title)
                .putExtra(TIME, p.timeMs)
                .putExtra(SLOT, runCatching { Graph.slots()[p.subId] }.getOrNull() ?: 0)
                .putExtra(AMOUNT, amount)
                .putExtra(BODY, p.body)
                .putExtra(OTP, p.isOtp)
                .putExtra(CHAT, p.chatId)
                .putExtra(CATEGORY, p.category?.id ?: 0)

        /** A screen that is already up takes the next message: Android won't start it again while it is on. */
        fun update(intent: Intent) {
            val activity = open?.get() ?: return
            activity.runOnUiThread { activity.add(intent) }
        }
    }
}
