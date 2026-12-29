package com.grs.sms.notify

import android.Manifest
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
import android.service.notification.StatusBarNotification
import androidx.core.app.NotificationCompat
import androidx.core.app.Person
import androidx.core.app.RemoteInput
import com.grs.sms.Category
import com.grs.sms.Graph
import com.grs.sms.MainActivity
import com.grs.sms.R
import com.grs.sms.library.Library
import com.grs.sms.rules.Outcome
import com.grs.sms.rules.Style
import com.grs.sms.safety.SafetyFeature
import com.grs.sms.sim.SimInfo
import com.grs.sms.sim.SimPick
import com.grs.sms.sim.SimSetting
import com.grs.sms.sim.pickSim
import com.grs.sms.sorting.Otp
import com.grs.sms.sorting.Senders
import com.grs.sms.store.IncomingSms
import com.grs.sms.system.Consent
import com.grs.sms.system.LaunchParser
import com.grs.sms.system.Settings
import com.grs.sms.system.ShareTargets
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.atomic.AtomicLong
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch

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
    /** What the matching rule said, or null. */
    val rule: Outcome? = null,
    val subId: Int = -1,
) {
    override fun toString() = "Post"
}

/**
 * Every message notification. What it shows is kept in the notification's own extras, so reading and deleting work
 * after the process has died.
 */
@SuppressLint("MissingPermission") // Without the permission Android drops it and the message is still stored.
class Notifier(
    private val context: Context,
    private val settings: Settings = Settings(context),
    private val money: (String, String, Long) -> MoneyLine? = ::moneyLine,
    private val sims: () -> List<SimInfo> = { Graph.sims.active() },
    private val simLock: (chatId: Long) -> Int? = { Graph.db.chats().byId(it)?.simLock },
    /** Off the receive path, for what needs the database. */
    private val later: (() -> Unit) -> Unit = { work -> Graph.scope.launch(Dispatchers.IO) { runCatching(work) } },
) {
    private val manager = context.getSystemService(NotificationManager::class.java)

    /** One message inside a notification. [who] is null for the user's own reply. */
    private class Line(val ref: Long, val who: String?, text: String, val time: Long) {
        /** Kept twice in each notification, and Android refuses one that is too big. */
        val text = text.take(2000)
    }

    private class Recent(val post: Post, val lines: List<Line>, val at: Long)

    /** Android shows a posted notification a little later, so the next one can't read it back yet. */
    private val recent = ConcurrentHashMap<String, Recent>()

    /** Tags showing "Message deleted", with its batch. Android shows that late too. */
    private val undos = ConcurrentHashMap<String, Long>()

    /** The batch [again] is putting back, whose "Message deleted" goes. */
    private var restoring = 0L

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
        when (sharedTag(p)) {
            null -> single(p, plain, silent)
            PROMO -> promo(p, plain, silent)
            else -> chat(p, plain, silent)
        }
    }

    /** The notification several messages go into, or null when this one stands on its own. */
    private fun sharedTag(p: Post): String? = when {
        p.category == Category.PERSONAL && p.chatId > 0 -> "chat:${p.chatId}"
        // A promotion a rule wants heard stands on its own.
        p.category == Category.PROMOTIONAL && !loud(p) -> PROMO
        else -> null
    }

    private fun loud(p: Post) = p.rule?.style == Style.LOUD || p.rule?.style == Style.FULL_SCREEN

    /** The rule's own channel when it has one. A rule never takes a message off its kind's channel by failing. */
    private fun channelFor(p: Post): String =
        p.rule?.let { runCatching { RuleChannels.ensure(context, it, null) }.getOrNull() } ?: channel(p.category)

    private fun single(p: Post, plain: () -> String?, silent: Boolean) {
        val code = if (p.isOtp && !p.scam) Otp.code(p.body) else null
        val line = if (!p.scam && (code != null || p.category == Category.TRANSACTIONS)) {
            runCatching { money(p.address, p.body, p.timeMs) }.getOrNull()
        } else {
            null
        }
        val moneyCard = code == null && line != null
        // "Scam warnings" off changes what is said, never what the message is: no code or money card for it either way.
        val warn = p.scam && runCatching { settings.bool("sorting.scamWarnings") }.getOrDefault(true)
        val title = when {
            warn -> string(R.string.notify_scam)
            code != null && line?.party != null -> context.getString(R.string.notify_otp_title, code, line.amount, line.party)
            moneyCard -> listOfNotNull(Layouts.signed(line!!), line.party?.let { context.getString(if (line.incoming) R.string.notify_from_party else R.string.notify_to, it) }).joinToString(" ")
            else -> p.title
        }
        val text = if (moneyCard) listOfNotNull(listOfNotNull(line!!.bank, line.account).joinToString(" ").ifEmpty { null }, line.means).joinToString(", ").ifEmpty { p.body } else p.body
        val builder = base(p, channelFor(p), title, text).setStyle(NotificationCompat.BigTextStyle().bigText(p.body))
        // Any failure here leaves the plain template.
        runCatching {
            val layouts = Layouts(context, runCatching { settings.string("otp.codeSize") }.getOrDefault(""))
            val note = p.rule?.note
            when {
                warn -> layouts.scam(p.title, p.body, note)
                code != null && code.length <= MAX_CELLS -> layouts.otp(code, line, p.title, p.body, p.timeMs, note, copyIcon(p, code))
                moneyCard -> layouts.money(line!!, p.body, note)
                note != null -> layouts.noted(p.title, p.body, note)
                else -> null
            }
        }.getOrNull()?.let { custom(builder, p, it) }
        if (p.chatId > 0) builder.setGroup("chat:${p.chatId}")
        val old = plain()
        // In place when a plain one is up: one notification, one sound.
        val tag = old ?: "msg:${if (p.ref != 0L) p.ref else -unique.incrementAndGet()}"
        if (old != null && p.rule?.style != Style.FULL_SCREEN) builder.setOnlyAlertOnce(true)
        if (silent) builder.setSilent(true)
        buttons(
            builder,
            buildMap {
                if (code != null) put("copy") { copy(tag, code) }
                if (moneyCard && p.chatId > 0) put("details") { details(tag, p.chatId) }
                if (p.ref != 0L) {
                    put("read") { read(tag, R.string.notify_mark_read) }
                    put("delete") { delete(tag, R.string.notify_delete) }
                }
                if (warn && blockSender != null) put("block") { guarded(R.string.notify_block, tag, ActionReceiver.BLOCK, ActionReceiver.ADDRESS to p.address) }
            },
        )
        alert(p, tag, builder, silent)
        put(tag, builder, p, listOf(Line(p.ref, p.title, p.body, p.timeMs)))
        if (p.chatId > 0) runCatching { summary(p) }
    }

    private fun custom(builder: NotificationCompat.Builder, p: Post, views: Layouts.Pair) {
        builder.setStyle(NotificationCompat.DecoratedCustomViewStyle())
            .setCustomContentView(views.small)
            .setCustomBigContentView(views.big)
            .setSubText(if (p.notSaved) string(R.string.notify_not_saved) else null)
    }

    /** "Grouped by chat": one summary once a chat has two of these up. Children do the alerting. */
    private fun summary(p: Post) {
        val group = "chat:${p.chatId}"
        val children = active().filter { it.notification.group == group && !it.tag.startsWith(GROUP) }.map { it.tag } +
            recent.filter { fresh(it.value) && it.value.post.chatId == p.chatId && it.key.startsWith("msg:") }.keys
        if (children.distinct().size < 2) return
        // No text of its own: Android draws the children, and one that is deleted would stay in here.
        val builder = NotificationCompat.Builder(context, channel(p.category))
            .setSmallIcon(R.drawable.ic_stat_messages)
            .setContentTitle(p.title)
            .setGroup(group)
            .setGroupSummary(true)
            .setGroupAlertBehavior(NotificationCompat.GROUP_ALERT_CHILDREN)
            .setVisibility(NotificationCompat.VISIBILITY_PRIVATE)
            .setPublicVersion(locked(p, channel(p.category)))
            .setContentIntent(open(p.chatId))
        show(GROUP + group, builder.build())
    }

    /** A rule set to full screen. Never over a call. Without the permission Android shows a pop-up instead. */
    private fun alert(p: Post, tag: String, builder: NotificationCompat.Builder, silent: Boolean) {
        if (silent || p.rule?.style != Style.FULL_SCREEN) return
        runCatching {
            if (inCall(context)) return
            val line = runCatching { money(p.address, p.body, p.timeMs) }.getOrNull()
            val intent = AlertActivity.intent(context, p, tag, line?.let(Layouts::signed))
            builder.setCategory(NotificationCompat.CATEGORY_MESSAGE).setPriority(NotificationCompat.PRIORITY_HIGH).setFullScreenIntent(
                PendingIntent.getActivity(context, 0, intent, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT), true,
            )
            AlertActivity.update(intent)
        }
    }

    @Synchronized
    private fun chat(p: Post, plain: () -> String?, silent: Boolean) {
        val tag = "chat:${p.chatId}"
        conversation(p, add(current(tag), Line(p.ref, p.title.takeUnless { p.mine }, p.body, p.timeMs)), plain, silent)
    }

    private fun conversation(p: Post, lines: List<Line>, plain: () -> String?, silent: Boolean) {
        val tag = "chat:${p.chatId}"
        val builder = conversationBuilder(p, lines, string(R.string.notify_reply))
        alert(p, tag, builder, silent)
        moved(tag, builder, p, lines, plain, silent)
        if (answerable(p)) runCatching { simHint(p, lines) }
    }

    /** A letters sender can't be answered, and a group (one address a line) isn't answered from here. */
    private fun answerable(p: Post) =
        Senders.type(p.address) != Senders.Type.LETTERS && p.address.isNotBlank() && '\n' !in p.address

    /**
     * With two SIMs the reply box says which one the reply goes from, picked as `Sender.reply` picks it. The chat's SIM
     * lock is in the database, so it is read after the notification is up, which then says so without a second sound.
     */
    private fun simHint(p: Post, lines: List<Line>) {
        val active = sims().takeIf { it.size > 1 } ?: return
        later {
            val pick = pickSim(
                active, simLock(p.chatId), p.subId.takeIf { it >= 0 }, SimSetting.of(settings.string("send.simNewChats")),
                Graph.sims.defaultSubId(), newChat = false,
            )
            val slot = (pick as? SimPick.Use)?.sim?.slot ?: return@later
            val tag = "chat:${p.chatId}"
            synchronized(this) {
                // Not over a newer message, and not back up once it was read.
                if (current(tag).map { it.ref } != lines.map { it.ref }) return@later
                val label = context.getString(R.string.notify_reply_sim, slot)
                put(tag, conversationBuilder(p, lines, label).setOnlyAlertOnce(true), p, lines)
            }
        }
    }

    private fun conversationBuilder(p: Post, lines: List<Line>, replyHint: String): NotificationCompat.Builder {
        val tag = "chat:${p.chatId}"
        val you = Person.Builder().setName(string(R.string.notify_you)).build()
        val style = NotificationCompat.MessagingStyle(you)
        for (line in lines) {
            val person = line.who?.let { Person.Builder().setName(it).setKey("chat:${p.chatId}").build() }
            style.addMessage(line.text, line.time, person)
        }
        val builder = base(p, channelFor(p), p.title, lines.last().text)
            .setStyle(style)
            .setCategory(NotificationCompat.CATEGORY_MESSAGE)
            // The chat's sharing shortcut, when [ShareTargets] has published one.
            .setShortcutId(ShareTargets.id(p.chatId))
        val code = if (p.isOtp) Otp.code(p.body) else null
        buttons(
            builder,
            buildMap {
                if (answerable(p)) put("reply") { reply(tag, p.chatId, replyHint) }
                if (code != null) put("copy") { copy(tag, code) }
                if (lines.any { it.who != null && it.ref != 0L }) {
                    put("read") { read(tag, R.string.notify_mark_read) }
                    put("delete") { delete(tag, R.string.notify_delete) }
                }
            },
        )
        return builder
    }

    @Synchronized
    private fun promo(p: Post, plain: () -> String?, silent: Boolean) =
        grouped(p, add(current(PROMO), Line(p.ref, p.title, p.body, p.timeMs)), plain, silent)

    private fun grouped(p: Post, lines: List<Line>, plain: () -> String?, silent: Boolean) {
        val counts = lines.groupingBy { it.who.orEmpty() }.eachCount().entries.sortedByDescending { it.value }
        val top = counts.first()
        var text = context.resources.getQuantityString(R.plurals.notify_offers, top.value, top.value, top.key)
        if (counts.size > 1) text = context.getString(R.string.notify_offers_more, text, counts.size - 1)
        val style = NotificationCompat.InboxStyle()
        counts.forEach { style.addLine(context.getString(R.string.notify_promo_count, it.key, it.value)) }
        // One line, no heading over it (board NotifQuiet).
        val builder = base(p, channelFor(p), "", text).setContentTitle(null).setStyle(style)
        buttons(
            builder,
            buildMap {
                put("read") { read(PROMO, R.string.notify_mark_all_read) }
                if (lines.any { it.ref != 0L }) {
                    put("delete") { delete(PROMO, if (lines.size > 1) R.string.notify_delete_all else R.string.notify_delete) }
                }
            },
        )
        moved(PROMO, builder, p, lines, plain, silent)
    }

    /** Under a shared tag: any plain one for the message is taken down after this one is up. */
    private fun moved(tag: String, builder: NotificationCompat.Builder, p: Post, lines: List<Line>, plain: () -> String?, silent: Boolean) {
        val old = plain()
        if ((old != null || silent) && p.rule?.style != Style.FULL_SCREEN) builder.setSilent(true)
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
        val sub = if (p.notSaved) string(R.string.notify_not_saved) else p.rule?.note
        if (sub != null) builder.setSubText(sub)
        return builder
    }

    private fun put(tag: String, builder: NotificationCompat.Builder, p: Post, lines: List<Line>) {
        val undo = active().firstOrNull { it.tag == tag && it.notification.extras.containsKey(BATCH) }
        // Android may keep the timer of the "Message deleted" this replaces, which would take the message down.
        if (undos.remove(tag) != null || undo != null) builder.setTimeoutAfter(NO_TIMEOUT_MS)
        builder.addExtras(
            Bundle().apply {
                putLongArray(REFS, LongArray(lines.size) { lines[it].ref })
                putStringArray(TEXTS, Array(lines.size) { lines[it].text })
                putStringArray(WHOS, Array(lines.size) { lines[it].who })
                putLongArray(TIMES, LongArray(lines.size) { lines[it].time })
                putString(ADDRESS, p.address)
                putString(TITLE, p.title)
                putLong(CHAT, p.chatId)
                putInt(SUB, p.subId)
                putInt(CATEGORY, p.category?.id ?: 0)
                p.rule?.let { putString(NOTE, it.note) }
            },
        )
        recent.values.removeAll { !fresh(it) }
        recent[tag] = Recent(p, lines, SystemClock.elapsedRealtime())
        show(tag, builder.build())
        undo?.let(::moveUndo)
    }

    /** A new message took the place of this "Message deleted", which goes beside it. Folded there, so its time starts again. */
    private fun moveUndo(old: StatusBarNotification) {
        val e = old.notification.extras
        val batch = e.getLong(BATCH)
        if (batch == restoring) return
        val under = "undo:$batch"
        undos[under] = batch
        show(under, undoable(under, batch, PERSONAL, e.getCharSequence(Notification.EXTRA_TITLE), e.getCharSequence(Notification.EXTRA_TEXT)).setSilent(true).build())
    }

    private fun undoable(under: String, batch: Long, channel: String, title: CharSequence?, text: CharSequence?) =
        NotificationCompat.Builder(context, channel)
            .setSmallIcon(R.drawable.ic_stat_messages)
            .setContentTitle(title)
            .setContentText(text)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .addAction(button(R.string.notify_undo, under, ActionReceiver.UNDO, ActionReceiver.BATCH to "$batch"))
            .setTimeoutAfter(UNDO_SHOWN_MS)
            .setAutoCancel(false)
            .addExtras(Bundle().apply { putLong(BATCH, batch) })

    /** The one place a notification goes up. None after "Don't allow": the message is stored and shown all the same. */
    private fun show(tag: String, notification: Notification) {
        if (Consent.declined(context, Manifest.permission.POST_NOTIFICATIONS)) return
        manager.notify(tag, ID, notification)
    }

    // ── lock screen ──

    /** What a locked phone shows. It never holds an amount or an id, and a code only when the user asked for it. */
    private fun locked(p: Post, channel: String): Notification {
        val (title, text) = lockWords(context, settings, p.category, p.title, p.body, p.isOtp)
        return NotificationCompat.Builder(context, channel)
            .setSmallIcon(R.drawable.ic_stat_messages)
            .setContentTitle(title)
            .setContentText(text)
            .setStyle(NotificationCompat.BigTextStyle().bigText(text))
            .setWhen(p.timeMs)
            .build()
    }

    // ── taking down ──

    fun withdraw(tag: String) {
        val group = active().firstOrNull { it.tag == tag }?.notification?.group ?: recent[tag]?.post?.chatId?.takeIf { it > 0 }?.let { "chat:$it" }
        recent.remove(tag)
        undos.remove(tag)
        manager.cancel(tag, ID)
        dropSummary(tag, group)
    }

    /** A summary left alone goes too. Cancelled with children under it, it would take them along. */
    private fun dropSummary(tag: String, group: String?) {
        if (group == null || tag.startsWith(GROUP)) return
        val others = active().any { it.tag != tag && it.notification.group == group && !it.tag.startsWith(GROUP) } ||
            recent.any { it.key != tag && fresh(it.value) && "chat:${it.value.post.chatId}" == group && it.key.startsWith("msg:") }
        if (!others) manager.cancel(GROUP + group, ID)
    }

    // ── delete and undo ──

    /**
     * Puts "Message deleted" with Undo where the notification under [tag] is, or beside it when that one also
     * announces a message that isn't in [refs]. Returns the tag it is under. Nothing of the message is in it.
     */
    @Synchronized
    fun deleted(tag: String, refs: List<Long>, batch: Long, kept: Boolean): String {
        channels()
        val under = if (current(tag).any { it.who != null && it.ref !in refs }) "undo:$batch" else tag
        val up = active().firstOrNull { it.tag == under }?.notification
        val last = recent[under]?.takeIf(::fresh)?.post
        val channel = up?.channelId ?: last?.let(::channelFor)
        val group = up?.group ?: last?.chatId?.takeIf { it > 0 }?.let { "chat:$it" }
        val builder = undoable(
            under, batch, channel ?: PERSONAL, context.resources.getQuantityString(R.plurals.notify_deleted, refs.size, refs.size),
            string(if (kept) R.string.notify_deleted_kept else R.string.notify_deleted_gone),
        )
        if (channel != null) builder.setOnlyAlertOnce(true) else builder.setSilent(true)
        recent.remove(under)
        undos[under] = batch
        show(under, builder.build())
        dropSummary(under, group)
        return under
    }

    /** Takes that "Message deleted" down, unless something else has gone up under [tag]. */
    @Synchronized
    fun undone(tag: String, batch: Long) {
        if (recent[tag] != null) return
        if (undos[tag] == batch || extras(tag)?.getLong(BATCH) == batch) withdraw(tag)
    }

    /**
     * Puts restored messages back, without a sound. Android drops fast updates of one notification, so those that
     * share one go up together. [batch] is the delete they come back from.
     */
    @Synchronized
    fun again(posts: List<Post>, batch: Long) {
        channels()
        restoring = batch
        for ((tag, list) in posts.groupBy(::sharedTag)) {
            if (tag == null) {
                list.forEach { post(it, silent = true) }
                continue
            }
            val lines = list.fold(current(tag)) { all, p -> add(all, Line(p.ref, p.title.takeUnless { p.mine }, p.body, p.timeMs)) }
            val last = list.maxBy { it.timeMs }
            if (tag == PROMO) grouped(last, lines, { null }, silent = true) else conversation(last, lines, { null }, silent = true)
        }
    }

    /** Takes [tag] down unless a message arrived in it after [read] was taken. The lock is the one that posts under. */
    @Synchronized
    fun withdrawRead(tag: String, read: List<Long>) {
        if (!undos.containsKey(tag) && refs(tag).all { it in read }) withdraw(tag)
    }

    private fun active() = runCatching { manager.activeNotifications.filter { it.id == ID && it.tag != null } }.getOrDefault(emptyList())

    /** These messages were read or deleted: they leave their notifications. Never alerts. */
    @Synchronized
    fun cancelRead(ids: Collection<Long>) {
        if (ids.isEmpty()) return
        val gone = ids.toHashSet()
        active().filter { it.notification.extras.getLong(FAIL_REF) in gone }.forEach { withdraw(it.tag) }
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
        if (undos.containsKey(tag)) return emptyList()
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
            isOtp = Otp.isOtp(line.text), subId = e.getInt(SUB, -1),
        )
    }

    // ── buttons ──

    /** The user's order without what is hidden. Null when it can't be read. */
    private fun shown(): List<String>? = runCatching { settings.order("notify.buttons") }.getOrNull()

    /** The first three of the user's order that fit this message: Android draws three. */
    private fun buttons(builder: NotificationCompat.Builder, fits: Map<String, () -> NotificationCompat.Action>) {
        // A notification never fails over this setting.
        (shown() ?: fits.keys).mapNotNull { fits[it] }.take(3).forEach { builder.addAction(it()) }
    }

    /**
     * Android closes the shade for a button that needs an unlock, also on an unlocked phone, and Undo would go unseen.
     * So Delete asks for one only with the app lock on, or with the bin off, when it is for good.
     */
    private fun delete(tag: String, label: Int): NotificationCompat.Action {
        val open = runCatching { !settings.bool("privacy.appLock") && settings.int(Library.BIN_DAYS) != 0 }.getOrDefault(false)
        return if (open) button(label, tag, ActionReceiver.DELETE) else guarded(label, tag, ActionReceiver.DELETE)
    }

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

    private fun reply(tag: String, chatId: Long, hint: String): NotificationCompat.Action {
        val intent = action(tag, ActionReceiver.REPLY).putExtra(LaunchParser.EXTRA_CHAT_ID, chatId)
        return NotificationCompat.Action.Builder(0, string(R.string.notify_reply), broadcast(intent, mutable = true))
            .addRemoteInput(RemoteInput.Builder(ActionReceiver.TEXT).setLabel(hint).build())
            .setSemanticAction(NotificationCompat.Action.SEMANTIC_ACTION_REPLY)
            .setShowsUserInterface(false)
            // With the app lock on, a reply needs an unlocked phone. Otherwise Android's own setting decides.
            .setAuthenticationRequired(runCatching { settings.bool("privacy.appLock") }.getOrDefault(true))
            .build()
    }

    /**
     * Copy on the collapsed notification, unless the user hid Copy. It asks for no unlock: whoever can tap it sees the
     * code already, and an activity that asked would close the shade.
     */
    private fun copyIcon(p: Post, code: String): PendingIntent? {
        if (shown()?.contains("copy") == false) return null
        return broadcast(action("copy:${p.ref}:${p.timeMs}", ActionReceiver.COPY).putExtra(ActionReceiver.CODE, code))
    }

    private fun copy(tag: String, code: String, label: Int = R.string.notify_copy_code) =
        guarded(label, tag, ActionReceiver.COPY, ActionReceiver.CODE to code)

    /** A button that asks for an unlock on a locked phone. */
    private fun guarded(label: Int, tag: String, what: String, vararg extras: kotlin.Pair<String, String>): NotificationCompat.Action {
        // Before Android 12 a button can't require an unlock itself, so an activity asks.
        val intent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            broadcast(action(tag, what).also { i -> extras.forEach { i.putExtra(it.first, it.second) } })
        } else {
            val activity = Intent(context, CopyActivity::class.java)
                .setData(Uri.fromParts("notify", tag, what))
                .putExtra(ActionReceiver.WHAT, what)
                .putExtra(ActionReceiver.TAG, tag)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            extras.forEach { activity.putExtra(it.first, it.second) }
            PendingIntent.getActivity(context, 0, activity, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        }
        return NotificationCompat.Action.Builder(0, string(label), intent)
            .setAuthenticationRequired(true).setShowsUserInterface(false).build()
    }

    /** Opens the chat, after an unlock. */
    private fun details(tag: String, chatId: Long): NotificationCompat.Action {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) {
            return guarded(R.string.notify_details, tag, ActionReceiver.OPEN, ActionReceiver.CHAT to "$chatId")
        }
        return NotificationCompat.Action.Builder(0, string(R.string.notify_details), open(chatId))
            .setAuthenticationRequired(true).build()
    }

    private fun button(label: Int, tag: String, what: String, vararg extras: kotlin.Pair<String, String>): NotificationCompat.Action {
        val intent = action(tag, what).also { i -> extras.forEach { i.putExtra(it.first, it.second) } }
        return NotificationCompat.Action.Builder(0, string(label), broadcast(intent)).setShowsUserInterface(false).build()
    }

    private fun opens(label: Int, chatId: Long) = NotificationCompat.Action.Builder(0, string(label), open(chatId)).build()

    // ── parcels, reminders, sending ──

    /**
     * One notification per parcel, updated in place. It takes over from the plain one of the same message without a
     * second sound, and keeps a rule's channel and note.
     */
    fun parcel(parcelId: Long, line: ParcelLine, silent: Boolean) {
        if (!settings.bool("notify.delivery")) return
        channels()
        val tag = "parcel:$parcelId"
        val showing = active()
        val before = showing.filter { n -> n.tag == tag || (line.ref != 0L && n.notification.extras.getLongArray(REFS)?.contains(line.ref) == true) }
        val old = before.firstOrNull()?.notification
        val note = old?.extras?.getString(NOTE)
        val quiet = silent || before.any { it.tag != tag }
        val p = Post(Category.DELIVERY, line.address, line.address, line.body, line.timeMs, line.ref, line.chatId)
        val title = "${line.title}, ${line.status.replaceFirstChar(Char::lowercase)}"
        val text = listOfNotNull(line.expected, line.code?.let { context.getString(R.string.notify_code, it) })
            .joinToString(". ").replaceFirstChar(Char::uppercase)
        val builder = base(p, old?.channelId ?: channel(Category.DELIVERY), title, text).setStyle(NotificationCompat.BigTextStyle().bigText(line.body))
        if (note != null) builder.setSubText(note)
        runCatching { Layouts(context).parcel(line, note) }.getOrNull()?.let { custom(builder, p, it) }
        if (quiet) builder.setSilent(true)
        buttons(
            builder,
            buildMap {
                line.tracking?.let { put("copy") { copy(tag, it, R.string.notify_copy_tracking) } }
                put("delivered") { guarded(R.string.notify_delivered, tag, ActionReceiver.DELIVERED, ActionReceiver.PARCEL to "$parcelId") }
                if (line.ref != 0L) {
                    put("read") { read(tag, R.string.notify_mark_read) }
                    put("delete") { delete(tag, R.string.notify_delete) }
                }
            },
        )
        put(tag, builder, p, listOf(Line(line.ref, line.address, line.body, line.timeMs)))
        before.filter { it.tag != tag }.forEach { withdraw(it.tag) }
    }

    /** "Did this arrive?" (D10): one silent notification under the Delivery switch. */
    fun askArrived(parcelId: Long, title: String) {
        if (!settings.bool("notify.delivery")) return
        val tag = "ask:$parcelId"
        val id = ActionReceiver.PARCEL to "$parcelId"
        val builder = simple(channel(Category.DELIVERY), string(R.string.notify_arrived_title), title, 0).setSilent(true)
            .addAction(guarded(R.string.notify_arrived_yes, tag, ActionReceiver.DELIVERED, id))
            .addAction(button(R.string.notify_arrived_not_yet, tag, ActionReceiver.NOT_YET, id))
            .addAction(button(R.string.notify_close, tag, ActionReceiver.CLOSE, id))
        show(tag, builder.build())
    }

    /** A bill or travel reminder (N9). */
    fun reminder(id: String, title: String, text: String, chatId: Long? = null) {
        val tag = "due:$id"
        val builder = simple(REMINDERS, title, text, chatId ?: 0)
            .addAction(opens(R.string.notify_view, chatId ?: 0))
            .addAction(button(R.string.notify_dismiss, tag, ActionReceiver.DISMISS))
        show(tag, builder.build())
    }

    /** [reason] is a whole sentence from the error catalogue: "Not sent. No signal." */
    fun failed(messageId: Long, chatId: Long, to: String, body: String, reason: String, ref: Long = 0) {
        // The open chat already says so under the message.
        if (OnScreen.shows(chatId) && !runCatching { SafetyFeature.lock.locked }.getOrDefault(false)) return
        val tag = "fail:$messageId"
        val builder = simple(SENDING, reason, context.getString(R.string.notify_to_line, to, body), chatId)
            .addAction(button(R.string.notify_retry, tag, ActionReceiver.RETRY, ActionReceiver.MESSAGE to "$messageId"))
            .addAction(opens(R.string.notify_open, chatId))
        // So it goes when the message is deleted.
        builder.addExtras(Bundle().apply { putLong(FAIL_REF, ref) })
        show(tag, builder.build())
    }

    /** A scheduled message that missed its time, or was refused when it came: [reason] then says why. */
    fun late(scheduledId: Long, chatId: Long, to: String, body: String, reason: String = string(R.string.notify_late)) {
        channels()
        val tag = "late:$scheduledId"
        val builder = simple(SENDING, reason, context.getString(R.string.notify_to_line, to, body), chatId)
            .addAction(button(R.string.notify_send_now, tag, ActionReceiver.SEND_NOW, ActionReceiver.MESSAGE to "$scheduledId"))
            .addAction(opens(R.string.notify_reschedule, chatId))
        show(tag, builder.build())
    }

    /** The rule editor's test: an invented bank message in the rule's style, marked as a test. */
    fun test(rule: Outcome) {
        channels()
        val body = "Rs.12,480.00 debited from A/c XX4821 towards credit card XX2291."
        val p = Post(
            Category.TRANSACTIONS, "Northway Bank", "Northway Bank", body, System.currentTimeMillis(),
            rule = rule.takeIf { it.style != Style.NONE },
        )
        if (rule.style == Style.NONE) return
        val line = MoneyLine("₹12,480", false, "Northway Bank", "XX4821", null, 1_248_000, "INR")
        val builder = base(p, channelFor(p), "${Layouts.signed(line)} Northway Bank XX4821", body)
            .setStyle(NotificationCompat.BigTextStyle().bigText(body))
        runCatching { Layouts(context).money(line, body, rule.note) }.getOrNull()?.let { custom(builder, p, it) }
        builder.setSubText(string(R.string.notify_test))
        alert(p, TEST, builder, false)
        show(TEST, builder.build())
    }

    /** Not a message: nothing of it shows on a locked phone. */
    private fun simple(channel: String, title: String, text: String, chatId: Long): NotificationCompat.Builder {
        channels()
        val hidden = NotificationCompat.Builder(context, channel)
            .setSmallIcon(R.drawable.ic_stat_messages)
            .setContentTitle(string(R.string.notify_app))
            .setContentText(string(R.string.notify_unlock))
            .build()
        return NotificationCompat.Builder(context, channel)
            .setSmallIcon(R.drawable.ic_stat_messages)
            .setContentTitle(title)
            .setContentText(text)
            .setStyle(NotificationCompat.BigTextStyle().bigText(text))
            .setVisibility(NotificationCompat.VISIBILITY_PRIVATE)
            .setPublicVersion(hidden)
            .setContentIntent(open(chatId))
            .setAutoCancel(true)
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
                NotificationChannel("bills", string(R.string.channel_bills), high),
                NotificationChannel("delivery", string(R.string.channel_delivery), high),
                NotificationChannel("government", string(R.string.channel_government), high),
                NotificationChannel("others", string(R.string.channel_others), high),
                NotificationChannel(PROMOTIONAL, string(R.string.channel_promotional), NotificationManager.IMPORTANCE_LOW),
                NotificationChannel(REMINDERS, string(R.string.channel_reminders), high),
                NotificationChannel(SENDING, string(R.string.channel_sending), high),
                NotificationChannel(RuleChannels.FULL_SCREEN, string(R.string.channel_full_screen), high),
            ),
        )
    }

    private fun string(id: Int) = context.getString(id)

    companion object {
        private const val PERSONAL = "personal"
        private const val PROMOTIONAL = "promotional"
        private const val PROMO = "promo"
        private const val REMINDERS = "reminders"
        private const val SENDING = "sending"
        private const val GROUP = "group:"
        private const val TEST = "test"
        private const val MAX_CELLS = 8
        private const val NOTE = "msg.note"
        private const val FAIL_REF = "msg.failRef"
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
        private const val SUB = "msg.sub"
        private const val CATEGORY = "msg.category"
        private const val BATCH = "msg.batch"
        private const val UNDO_SHOWN_MS = 10_000L
        private const val NO_TIMEOUT_MS = 365 * 24 * 60 * 60 * 1000L
        private val unique = AtomicLong()

        private val WITH_DIGITS = Regex("[\\p{L}\\p{M}₹$£€]*\\p{N}[\\p{L}\\p{M}\\p{N}.,/:-]*")

        /** A message named the same way whether or not it is indexed yet. SMS and MMS ids come from two tables. */
        fun ref(kind: Int, providerId: Long): Long = providerId * 2 + kind

        /** Title and text of a message on a locked phone, for the notification and the full screen alert. */
        fun lockWords(context: Context, settings: Settings, category: Category?, sender: String, body: String, isOtp: Boolean): Pair<String, String> {
            val mode = runCatching { settings.string("notify.lockScreen") }.getOrDefault("nothing")
            val showCode = runCatching { settings.bool("notify.lockCode") }.getOrDefault(false)
            val code = if (isOtp && showCode && mode != "nothing") runCatching { Otp.code(body) }.getOrNull() else null
            val text = when {
                mode == "full" -> mask(body, code)
                code != null -> context.getString(R.string.notify_code, code)
                mode == "sender" -> context.getString(R.string.notify_unlock)
                else -> context.getString(R.string.notify_new_message)
            }
            val title = when {
                mode == "full" -> sender
                mode != "sender" -> context.getString(R.string.notify_app)
                isOtp -> context.getString(R.string.notify_new_code, sender)
                category == Category.DELIVERY -> context.getString(R.string.notify_new_delivery, sender)
                category == Category.TRANSACTIONS -> context.getString(R.string.notify_new_bank)
                else -> sender
            }
            return title to text
        }

        fun channel(category: Category?): String = category?.name?.lowercase() ?: PERSONAL

        /** Every word with a digit goes, except [keep], the code the user chose to see. */
        fun mask(body: String, keep: String?): String = WITH_DIGITS.replace(body) {
            if (keep != null && it.value.filter(Char::isDigit) == keep) it.value else "••"
        }
    }
}
