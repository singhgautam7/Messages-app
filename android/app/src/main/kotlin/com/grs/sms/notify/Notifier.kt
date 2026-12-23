package com.grs.sms.notify

import android.annotation.SuppressLint
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.SystemClock
import androidx.core.app.NotificationCompat
import androidx.core.app.Person
import androidx.core.app.RemoteInput
import com.grs.sms.Category
import com.grs.sms.MainActivity
import com.grs.sms.R
import com.grs.sms.sorting.Otp
import com.grs.sms.sorting.Senders
import com.grs.sms.store.IncomingSms
import com.grs.sms.system.LaunchParser
import com.grs.sms.system.Settings
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.atomic.AtomicLong

/** What one notification is about. */
class Post(
    /** Null: not known, the plain Personal channel. */
    val category: Category?,
    /** The contact's name, else the address. */
    val title: String,
    val address: String,
    val body: String,
    val timeMs: Long,
    /** [Notifier.ref] of the message, 0 when Android's store didn't take it. */
    val ref: Long = 0,
    /** 0: not known. */
    val chatId: Long = 0,
    val isOtp: Boolean = false,
    val scam: Boolean = false,
    val notSaved: Boolean = false,
    /** The line is about the user's own reply. */
    val mine: Boolean = false,
) {
    override fun toString() = "Post"
}

/**
 * Every message notification. What it shows is kept in the notification's own extras, so reading and deleting work
 * after the process has died.
 */
@SuppressLint("MissingPermission") // Without the permission Android drops it and the message is still stored.
class Notifier(private val context: Context, private val settings: Settings = Settings(context)) {
    private val manager = context.getSystemService(NotificationManager::class.java)

    /** One message inside a notification. [who] is null for the user's own reply. */
    private class Line(val ref: Long, val who: String?, text: String, val time: Long) {
        /** Kept twice in each notification, and Android refuses one that is too big. */
        val text = text.take(2000)
    }

    private class Recent(val post: Post, val lines: List<Line>, val at: Long)

    /** Android shows a posted notification a little later, so the next one can't read it back yet. */
    private val recent = ConcurrentHashMap<String, Recent>()

    // ── posting ──

    /**
     * The plain template, for when anything else failed or is late. It reads nothing but settings, and takes no lock.
     * The value is the tag it went up under.
     */
    fun plain(m: IncomingSms, category: Category? = null, ref: Long = 0, notSaved: Boolean = false): String {
        channels()
        val title = m.address.ifBlank { string(R.string.notify_unknown_sender) }
        val tag = "new:${SystemClock.elapsedRealtimeNanos()}:${unique.incrementAndGet()}"
        val post = Post(
            category, title, m.address, m.body, m.receivedAt, ref,
            isOtp = runCatching { Otp.isOtp(m.body) }.getOrDefault(true), notSaved = notSaved,
        )
        val builder = base(post, channel(category), title, m.body)
            .setStyle(NotificationCompat.BigTextStyle().bigText(m.body))
        put(tag, builder, post, listOf(Line(ref, title, m.body, m.receivedAt)))
        return tag
    }

    /**
     * The full notification. [plain] is asked at the last moment for the tag of a plain one already up for this message,
     * which this one then replaces without a second sound. [silent] for an update that isn't a new message.
     */
    fun post(p: Post, plain: () -> String? = { null }, silent: Boolean = false) {
        channels()
        when {
            p.category == Category.PERSONAL && p.chatId > 0 -> chat(p, plain, silent)
            p.category == Category.PROMOTIONAL -> promo(p, plain, silent)
            else -> single(p, plain, silent)
        }
    }

    private fun single(p: Post, plain: () -> String?, silent: Boolean) {
        val title = if (p.scam) string(R.string.notify_scam) else p.title
        val builder = base(p, channel(p.category), title, p.body)
            .setStyle(NotificationCompat.BigTextStyle().bigText(p.body))
        if (p.chatId > 0) builder.setGroup("chat:${p.chatId}")
        val old = plain()
        // In place when a plain one is up: one notification, one sound.
        val tag = old ?: "msg:${if (p.ref != 0L) p.ref else -unique.incrementAndGet()}"
        if (old != null) builder.setOnlyAlertOnce(true)
        if (silent) builder.setSilent(true)
        val code = if (p.isOtp && !p.scam) Otp.code(p.body) else null
        if (code != null) builder.addAction(copy(tag, code))
        if (p.ref != 0L) builder.addAction(read(tag, R.string.notify_mark_read))
        put(tag, builder, p, listOf(Line(p.ref, p.title, p.body, p.timeMs)))
    }

    @Synchronized
    private fun chat(p: Post, plain: () -> String?, silent: Boolean) {
        val tag = "chat:${p.chatId}"
        conversation(p, add(current(tag), Line(p.ref, p.title.takeUnless { p.mine }, p.body, p.timeMs)), plain, silent)
    }

    private fun conversation(p: Post, lines: List<Line>, plain: () -> String?, silent: Boolean) {
        val tag = "chat:${p.chatId}"
        val you = Person.Builder().setName(string(R.string.notify_you)).build()
        val style = NotificationCompat.MessagingStyle(you)
        for (line in lines) {
            val person = line.who?.let { Person.Builder().setName(it).setKey("chat:${p.chatId}").build() }
            style.addMessage(line.text, line.time, person)
        }
        val builder = base(p, channel(p.category), p.title, lines.last().text)
            .setStyle(style)
            .setCategory(NotificationCompat.CATEGORY_MESSAGE)
        // A letters sender can't be answered, and a group (one address a line) isn't answered from here.
        if (Senders.type(p.address) != Senders.Type.LETTERS && p.address.isNotBlank() && '\n' !in p.address) {
            builder.addAction(reply(tag, p.chatId))
        }
        lines.lastOrNull { it.who != null && it.ref != 0L }?.let { builder.addAction(read(tag, R.string.notify_mark_read)) }
        if (p.isOtp) Otp.code(p.body)?.let { builder.addAction(copy(tag, it)) }
        moved(tag, builder, p, lines, plain, silent)
    }

    @Synchronized
    private fun promo(p: Post, plain: () -> String?, silent: Boolean) =
        grouped(p, add(current(PROMO), Line(p.ref, p.title, p.body, p.timeMs)), plain, silent)

    private fun grouped(p: Post, lines: List<Line>, plain: () -> String?, silent: Boolean) {
        val counts = lines.groupingBy { it.who.orEmpty() }.eachCount()
            .map { (who, n) -> context.getString(R.string.notify_promo_count, n, who) }
        val style = NotificationCompat.InboxStyle()
        counts.forEach(style::addLine)
        val builder = base(p, PROMOTIONAL, string(R.string.notify_promo), counts.joinToString(", ")).setStyle(style)
        builder.addAction(read(PROMO, R.string.notify_mark_all_read))
        moved(PROMO, builder, p, lines, plain, silent)
    }

    /** Under a shared tag: any plain one for the message is taken down after this one is up. */
    private fun moved(tag: String, builder: NotificationCompat.Builder, p: Post, lines: List<Line>, plain: () -> String?, silent: Boolean) {
        val old = plain()
        if (old != null || silent) builder.setSilent(true)
        put(tag, builder, p, lines)
        if (old != null) withdraw(old)
    }

    /** A line with the same ref is replaced where it is. */
    private fun add(lines: List<Line>, line: Line): List<Line> {
        if (line.ref != 0L && lines.any { it.ref == line.ref }) return lines.map { if (it.ref == line.ref) line else it }
        return (lines + line).sortedBy { it.time }.takeLast(MAX_LINES)
    }

    private fun base(p: Post, channel: String, title: String, text: String): NotificationCompat.Builder {
        val builder = NotificationCompat.Builder(context, channel)
            .setSmallIcon(R.drawable.ic_stat_messages)
            .setContentTitle(title)
            .setContentText(text)
            .setWhen(p.timeMs)
            .setShowWhen(true)
            .setVisibility(NotificationCompat.VISIBILITY_PRIVATE)
            .setPublicVersion(locked(p, channel))
            .setContentIntent(open(p.chatId))
            // It may be the only copy of an unsaved message, so a tap doesn't clear that one.
            .setAutoCancel(!p.notSaved)
        if (p.notSaved) builder.setSubText(string(R.string.notify_not_saved))
        return builder
    }

    private fun put(tag: String, builder: NotificationCompat.Builder, p: Post, lines: List<Line>) {
        builder.addExtras(
            Bundle().apply {
                putLongArray(REFS, LongArray(lines.size) { lines[it].ref })
                putStringArray(TEXTS, Array(lines.size) { lines[it].text })
                putStringArray(WHOS, Array(lines.size) { lines[it].who })
                putLongArray(TIMES, LongArray(lines.size) { lines[it].time })
                putString(ADDRESS, p.address)
                putString(TITLE, p.title)
                putLong(CHAT, p.chatId)
                putInt(CATEGORY, p.category?.id ?: 0)
            },
        )
        recent.values.removeAll { !fresh(it) }
        recent[tag] = Recent(p, lines, SystemClock.elapsedRealtime())
        manager.notify(tag, ID, builder.build())
    }

    // ── lock screen ──

    /** What a locked phone shows. It never holds an amount or an id, and a code only when the user asked for it. */
    private fun locked(p: Post, channel: String): Notification {
        val mode = runCatching { settings.string("notify.lockScreen") }.getOrDefault("nothing")
        val showCode = runCatching { settings.bool("notify.lockCode") }.getOrDefault(false)
        val code = if (p.isOtp && showCode && mode != "nothing") runCatching { Otp.code(p.body) }.getOrNull() else null
        val hidden = string(R.string.notify_new_message)
        val text = when {
            mode == "full" -> mask(p.body, code)
            code != null -> context.getString(R.string.notify_code, code)
            else -> hidden
        }
        return NotificationCompat.Builder(context, channel)
            .setSmallIcon(R.drawable.ic_stat_messages)
            .setContentTitle(if (mode == "sender" || mode == "full") p.title else string(R.string.notify_app))
            .setContentText(text)
            .setStyle(NotificationCompat.BigTextStyle().bigText(text))
            .setWhen(p.timeMs)
            .build()
    }

    // ── taking down ──

    fun withdraw(tag: String) {
        recent.remove(tag)
        manager.cancel(tag, ID)
    }

    /** These messages were read or deleted: they leave their notifications. Never alerts. */
    @Synchronized
    fun cancelRead(ids: Collection<Long>) {
        if (ids.isEmpty()) return
        val gone = ids.toHashSet()
        val tags = runCatching { manager.activeNotifications.filter { it.id == ID }.mapNotNull { it.tag } }.getOrDefault(emptyList())
        for (tag in (tags + recent.keys).toSet()) {
            val lines = current(tag)
            val kept = lines.filter { it.ref == 0L || it.ref !in gone }
            if (kept.size == lines.size) continue
            val post = post(tag)
            when {
                kept.isEmpty() || post == null -> withdraw(tag)
                tag == PROMO -> grouped(post, kept, { null }, silent = true)
                tag.startsWith("chat:") -> conversation(post, kept, { null }, silent = true)
                else -> withdraw(tag)
            }
        }
    }

    /** A new state for a message that is still announced, such as a picture that arrived. One that was swiped away stays away. */
    fun update(p: Post) {
        val showing = runCatching { manager.activeNotifications.filter { it.id == ID } }.getOrDefault(emptyList())
            .filter { n -> n.notification.extras.getLongArray(REFS)?.contains(p.ref) == true }.mapNotNull { it.tag }
        val tags = showing.ifEmpty { recent.filter { e -> fresh(e.value) && e.value.lines.any { it.ref == p.ref } }.keys.toList() }
        if (tags.isEmpty()) return
        val target = when {
            p.category == Category.PERSONAL && p.chatId > 0 -> "chat:${p.chatId}"
            p.category == Category.PROMOTIONAL -> PROMO
            else -> null
        }
        // It may belong to another chat now: a group is only known once the message is here.
        val shared = { tag: String -> tag == PROMO || tag.startsWith("chat:") }
        val reuse = if (target == null) tags.firstOrNull { !shared(it) } else null
        for (tag in tags) {
            if (tag == target || tag == reuse) continue
            if (shared(tag)) cancelRead(listOf(p.ref)) else withdraw(tag)
        }
        post(p, { reuse }, silent = true)
    }

    /** The refs a notification holds, for its own buttons. */
    fun refs(tag: String): List<Long> = current(tag).map { it.ref }.filter { it != 0L }

    private fun fresh(r: Recent) = SystemClock.elapsedRealtime() - r.at < RECENT_MS

    private fun extras(tag: String): Bundle? =
        runCatching { manager.activeNotifications.firstOrNull { it.id == ID && it.tag == tag }?.notification?.extras }.getOrNull()

    private fun current(tag: String): List<Line> {
        val cached = recent[tag]
        if (cached != null && fresh(cached)) return cached.lines
        val e = extras(tag) ?: return emptyList()
        val refs = e.getLongArray(REFS) ?: return emptyList()
        val texts = e.getStringArray(TEXTS) ?: return emptyList()
        val whos = e.getStringArray(WHOS) ?: return emptyList()
        val times = e.getLongArray(TIMES) ?: return emptyList()
        return refs.indices.map { Line(refs[it], whos[it], texts[it], times[it]) }
    }

    private fun post(tag: String): Post? {
        recent[tag]?.takeIf(::fresh)?.let { return it.post }
        val e = extras(tag) ?: return null
        val line = current(tag).lastOrNull() ?: return null
        return Post(
            Category.entries.firstOrNull { it.id == e.getInt(CATEGORY) },
            e.getString(TITLE).orEmpty(), e.getString(ADDRESS).orEmpty(), line.text, line.time, line.ref, e.getLong(CHAT),
            isOtp = Otp.isOtp(line.text),
        )
    }

    // ── buttons ──

    private fun open(chatId: Long): PendingIntent {
        val intent = Intent(context, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        if (chatId > 0) intent.putExtra(LaunchParser.EXTRA_CHAT_ID, chatId).data = Uri.fromParts("open", "$chatId", null)
        return PendingIntent.getActivity(context, 0, intent, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
    }

    private fun action(tag: String, action: String) = Intent(context, ActionReceiver::class.java)
        .setAction(action)
        .setData(Uri.fromParts("notify", tag, action))
        .putExtra(ActionReceiver.TAG, tag)

    private fun broadcast(intent: Intent, mutable: Boolean = false): PendingIntent {
        val flag = when {
            !mutable -> PendingIntent.FLAG_IMMUTABLE
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.S -> PendingIntent.FLAG_MUTABLE
            else -> 0
        }
        return PendingIntent.getBroadcast(context, 0, intent, flag or PendingIntent.FLAG_UPDATE_CURRENT)
    }

    private fun read(tag: String, label: Int) = NotificationCompat.Action.Builder(
        0, string(label), broadcast(action(tag, ActionReceiver.READ)),
    ).setSemanticAction(NotificationCompat.Action.SEMANTIC_ACTION_MARK_AS_READ).setShowsUserInterface(false).build()

    private fun reply(tag: String, chatId: Long): NotificationCompat.Action {
        val intent = action(tag, ActionReceiver.REPLY).putExtra(LaunchParser.EXTRA_CHAT_ID, chatId)
        return NotificationCompat.Action.Builder(0, string(R.string.notify_reply), broadcast(intent, mutable = true))
            .addRemoteInput(RemoteInput.Builder(ActionReceiver.TEXT).setLabel(string(R.string.notify_reply)).build())
            .setSemanticAction(NotificationCompat.Action.SEMANTIC_ACTION_REPLY)
            .setShowsUserInterface(false)
            // With the app lock on, a reply needs an unlocked phone. Otherwise Android's own setting decides.
            .setAuthenticationRequired(runCatching { settings.bool("privacy.appLock") }.getOrDefault(true))
            .build()
    }

    private fun copy(tag: String, code: String): NotificationCompat.Action {
        // Before Android 12 a button can't require an unlock itself, so an activity asks.
        val intent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            broadcast(action(tag, ActionReceiver.COPY).putExtra(ActionReceiver.CODE, code))
        } else {
            val activity = Intent(context, CopyActivity::class.java)
                .setData(Uri.fromParts("notify", tag, ActionReceiver.COPY))
                .putExtra(ActionReceiver.CODE, code)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            PendingIntent.getActivity(context, 0, activity, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        }
        return NotificationCompat.Action.Builder(0, string(R.string.notify_copy_code), intent)
            .setAuthenticationRequired(true).setShowsUserInterface(false).build()
    }

    // ── channels ──

    /** The kinds keep these ids for good. */
    fun channels() {
        val high = NotificationManager.IMPORTANCE_HIGH
        manager.createNotificationChannels(
            listOf(
                NotificationChannel(PERSONAL, string(R.string.channel_personal), high),
                NotificationChannel("otp", string(R.string.channel_otp), high),
                NotificationChannel("transactions", string(R.string.channel_transactions), high),
                NotificationChannel("delivery", string(R.string.channel_delivery), high),
                NotificationChannel("government", string(R.string.channel_government), high),
                NotificationChannel("others", string(R.string.channel_others), high),
                NotificationChannel(PROMOTIONAL, string(R.string.channel_promotional), NotificationManager.IMPORTANCE_LOW),
                NotificationChannel("reminders", string(R.string.channel_reminders), high),
                NotificationChannel("sending", string(R.string.channel_sending), high),
            ),
        )
    }

    private fun string(id: Int) = context.getString(id)

    companion object {
        private const val PERSONAL = "personal"
        private const val PROMOTIONAL = "promotional"
        private const val PROMO = "promo"
        private const val ID = 1
        private const val MAX_LINES = 25
        private const val RECENT_MS = 2000L
        private const val REFS = "msg.refs"
        private const val TEXTS = "msg.texts"
        private const val WHOS = "msg.whos"
        private const val TIMES = "msg.times"
        private const val ADDRESS = "msg.address"
        private const val TITLE = "msg.title"
        private const val CHAT = "msg.chat"
        private const val CATEGORY = "msg.category"
        private val unique = AtomicLong()

        private val WITH_DIGITS = Regex("[\\p{L}\\p{M}₹$£€]*\\p{N}[\\p{L}\\p{M}\\p{N}.,/:-]*")

        /** A message named the same way whether or not it is indexed yet. SMS and MMS ids come from two tables. */
        fun ref(kind: Int, providerId: Long): Long = providerId * 2 + kind

        fun channel(category: Category?): String = category?.name?.lowercase() ?: PERSONAL

        /** Every word with a digit goes, except [keep], the code the user chose to see. */
        fun mask(body: String, keep: String?): String = WITH_DIGITS.replace(body) {
            if (keep != null && it.value.filter(Char::isDigit) == keep) it.value else "••"
        }
    }
}
