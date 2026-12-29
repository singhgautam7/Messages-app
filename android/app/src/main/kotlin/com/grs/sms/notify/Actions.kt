package com.grs.sms.notify

import android.app.Activity
import android.app.KeyguardManager
import android.content.BroadcastReceiver
import android.content.ClipData
import android.content.ClipDescription
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.os.PersistableBundle
import androidx.core.app.RemoteInput
import com.grs.sms.Category
import com.grs.sms.Graph
import com.grs.sms.MainActivity
import com.grs.sms.R
import com.grs.sms.channel.Result
import com.grs.sms.compose.ComposeFeature
import com.grs.sms.data.Db
import com.grs.sms.data.Index
import com.grs.sms.library.Library
import com.grs.sms.rules.RulesFeature
import com.grs.sms.store.SmsStore
import com.grs.sms.system.LaunchParser
import com.grs.sms.system.Settings
import kotlin.coroutines.cancellation.CancellationException
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withTimeoutOrNull

/** What the buttons of a notification do. None of them needs Flutter. */
class Actions(
    private val context: Context,
    private val store: SmsStore,
    private val db: Db,
    private val index: Index,
    private val notifier: Notifier,
    private val bin: suspend (ids: List<Long>, batch: Long) -> Result = binMessages,
    private val unbin: suspend (batch: Long) -> List<Long>? = unbinMessages,
    private val enrich: suspend (ref: Long) -> Unit = RulesFeature::enrich,
    private val send: suspend (chatId: Long, text: String) -> Boolean,
) {
    suspend fun markRead(tag: String) {
        val refs = notifier.refs(tag)
        read(refs)
        notifier.cancelRead(refs)
        // Also a message that isn't in the index yet.
        notifier.withdrawRead(tag, refs)
    }

    /** To the recycle bin. The notification says so at once, with Undo. */
    suspend fun delete(tag: String) = deleting.withLock {
        val found = notifier.refs(tag).mapNotNull { ref -> db.messages().byProvider((ref and 1).toInt(), ref shr 1)?.let { ref to it.id } }
        if (found.isEmpty()) return@withLock
        val ids = found.map { it.second }
        val batch = System.currentTimeMillis()
        val kept = Settings(context).int(Library.BIN_DAYS) != 0
        val under = notifier.deleted(tag, found.map { it.first }, batch, kept)
        val deleted = try {
            bin(ids, batch).ok
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            false
        }
        // What went before it failed comes back, all of it is announced again, and nothing says it was deleted.
        if (!deleted) putBack(ids + unbin(batch).orEmpty(), under, batch)
    }

    suspend fun undo(tag: String, batch: Long) = deleting.withLock {
        // Null: "Message deleted" stays up, so it can be tried again.
        val ids = unbin(batch) ?: return@withLock
        putBack(ids, tag, batch)
    }

    private suspend fun putBack(ids: List<Long>, tag: String, batch: Long) {
        val posts = ids.mapNotNull { postOf(context, db, it) }
        notifier.again(posts, batch)
        notifier.undone(tag, batch)
        // A parcel gets its own notification back.
        posts.filter { it.category == Category.DELIVERY }.forEach { runCatching { enrich(it.ref) } }
    }

    private suspend fun read(refs: List<Long>) {
        for ((kind, group) in refs.groupBy { (it and 1).toInt() }) {
            val ids = group.map { it shr 1 }
            store.setRead(kind, ids, true)
            index.setRead(ids.mapNotNull { db.messages().byProvider(kind, it)?.id }, true)
        }
    }

    suspend fun reply(tag: String, chatId: Long, text: String) {
        if (text.isBlank()) return
        val refs = notifier.refs(tag)
        val sent = try {
            send(chatId, text)
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            // It may have gone, so the text isn't offered for sending again.
            return failed(chatId, text, R.string.notify_not_confirmed)
        }
        if (sent) {
            read(refs)
            // Android keeps a notification that was replied to, with dead buttons, unless it is updated before it goes.
            said(chatId, text)
            delay(REPLY_SHOWN_MS)
            notifier.cancelRead(refs)
            notifier.withdrawRead(tag, refs)
        } else {
            // The sender has kept the text, as the chat's draft or as a failed message.
            // Allowed from a button before Android 12. Later, the notification below is the way in.
            runCatching { context.startActivity(openChat(context, chatId)) }
            failed(chatId, text, R.string.notify_not_sent)
        }
    }

    /** Also ends the spinner Android shows after a reply. */
    private fun failed(chatId: Long, text: String, why: Int) {
        said(chatId, "${context.getString(why)} $text")
    }

    /** The user's own [line] in the chat's notification. */
    private fun said(chatId: Long, line: String) {
        val chat = db.chats().byId(chatId) ?: return
        notifier.post(
            Post(Category.PERSONAL, chat.contactName ?: chat.address, chat.address, line, System.currentTimeMillis(), chatId = chatId, mine = true),
            silent = true,
        )
    }
}

private const val REPLY_SHOWN_MS = 1_000L

/** [Actions] is made per broadcast, so deleting and undoing take turns through this. */
private val deleting = Mutex()

fun copyCode(context: Context, code: String) {
    val clip = ClipData.newPlainText("", code)
    // ClipDescription.EXTRA_IS_SENSITIVE, which older versions ignore.
    clip.description.extras = PersistableBundle().apply { putBoolean("android.content.extra.IS_SENSITIVE", true) }
    context.getSystemService(ClipboardManager::class.java).setPrimaryClip(clip)
}

class ActionReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val tag = intent.getStringExtra(TAG) ?: return
        if (intent.action == COPY) {
            intent.getStringExtra(CODE)?.let { copyCode(context, it) }
            return
        }
        val pending = goAsync()
        val work = Graph.scope.launch {
            runCatching { act(context.applicationContext, intent, tag) }
        }
        // Android gives a receiver 10 s. The work is never cancelled: a send must not be cut in half.
        Graph.scope.launch {
            withTimeoutOrNull(9_000) { work.join() }
            pending.finish()
        }
    }

    private suspend fun act(context: Context, intent: Intent, tag: String) {
        val notifier = Graph.notifier
        val actions = Actions(context, Graph.store, Graph.db, Graph.index, notifier) { chatId, text -> Graph.sender.reply(chatId, text) }
        val parcel = intent.getStringExtra(PARCEL)?.toLongOrNull()
        when (intent.action) {
            READ -> actions.markRead(tag)
            REPLY -> actions.reply(
                tag,
                intent.getLongExtra(LaunchParser.EXTRA_CHAT_ID, 0),
                RemoteInput.getResultsFromIntent(intent)?.getCharSequence(TEXT)?.toString().orEmpty(),
            )
            DELETE -> actions.delete(tag)
            UNDO -> intent.getStringExtra(BATCH)?.toLongOrNull()?.let { actions.undo(tag, it) }
            BLOCK -> intent.getStringExtra(ADDRESS)?.let { blockSender?.invoke(it) }.also { notifier.withdraw(tag) }
            DELIVERED -> parcel?.let { markDelivered(it) }.also { notifier.withdraw(tag) }
            NOT_YET -> parcel?.let { notArrivedYet(it) }.also { notifier.withdraw(tag) }
            CLOSE -> parcel?.let { closeParcel(it) }.also { notifier.withdraw(tag) }
            DISMISS -> notifier.withdraw(tag)
            // The one send a button does, asked for by a tap. The sender refuses a second.
            // The sender takes this notification down, and puts it up again if it fails at once.
            RETRY -> intent.getStringExtra(MESSAGE)?.toLongOrNull()?.let { Graph.sender.retry(it, -1) }
            SEND_NOW -> intent.getStringExtra(MESSAGE)?.toLongOrNull()?.let { ComposeFeature.sendNow(it) }
        }
    }

    companion object {
        const val READ = "com.grs.sms.READ"
        const val REPLY = "com.grs.sms.REPLY"
        const val COPY = "com.grs.sms.COPY"
        const val DELETE = "com.grs.sms.DELETE"
        const val UNDO = "com.grs.sms.UNDO"
        const val BLOCK = "com.grs.sms.BLOCK"
        const val DELIVERED = "com.grs.sms.DELIVERED"
        const val NOT_YET = "com.grs.sms.NOT_YET"
        const val CLOSE = "com.grs.sms.CLOSE"
        const val DISMISS = "com.grs.sms.DISMISS"
        const val RETRY = "com.grs.sms.RETRY"
        /** A missed scheduled text; [MESSAGE] is its scheduled row. */
        const val SEND_NOW = "com.grs.sms.SEND_NOW"
        /** Only for [CopyActivity]: opens a chat. */
        const val OPEN = "com.grs.sms.OPEN"
        const val TAG = "tag"
        const val CODE = "code"
        const val TEXT = "text"
        const val WHAT = "what"
        const val CHAT = "chat"
        const val PARCEL = "parcel"
        const val MESSAGE = "message"
        const val ADDRESS = "address"
        const val BATCH = "batch"
    }
}

/** Android 10 and 11: a button that needs an unlock asks here, then does its work. */
class CopyActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val what = intent.getStringExtra(ActionReceiver.WHAT) ?: return finish()
        val keyguard = getSystemService(KeyguardManager::class.java)
        if (!keyguard.isKeyguardLocked) return done(what)
        keyguard.requestDismissKeyguard(
            this,
            object : KeyguardManager.KeyguardDismissCallback() {
                override fun onDismissSucceeded() = done(what)
                override fun onDismissCancelled() = finish()
                override fun onDismissError() = finish()
            },
        )
    }

    private fun done(what: String) {
        if (what == ActionReceiver.OPEN) {
            val chat = intent.getStringExtra(ActionReceiver.CHAT)?.toLongOrNull() ?: 0
            startActivity(openChat(this, chat))
        } else {
            sendBroadcast(Intent(this, ActionReceiver::class.java).setAction(what).putExtras(intent))
        }
        finish()
    }
}

fun openChat(context: Context, chatId: Long): Intent = Intent(context, MainActivity::class.java)
    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
    .apply { if (chatId > 0) putExtra(LaunchParser.EXTRA_CHAT_ID, chatId).data = Uri.fromParts("open", "$chatId", null) }
