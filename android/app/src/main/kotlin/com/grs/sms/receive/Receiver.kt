package com.grs.sms.receive

import android.content.Context
import android.os.SystemClock
import android.provider.Telephony.Sms
import android.util.Log
import com.grs.sms.BuildConfig
import com.grs.sms.Category
import com.grs.sms.Graph
import com.grs.sms.R
import com.grs.sms.data.Arrival
import com.grs.sms.data.Kind
import com.grs.sms.notify.Notifier
import com.grs.sms.notify.Post
import com.grs.sms.notify.copyCode
import com.grs.sms.parcels.ParcelLines
import com.grs.sms.rules.Decision
import com.grs.sms.rules.Outcome
import com.grs.sms.rules.RulesFeature
import com.grs.sms.rules.Style
import com.grs.sms.sorting.Otp
import com.grs.sms.store.IncomingSms
import com.grs.sms.store.StoreRow
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicBoolean
import kotlin.concurrent.thread
import kotlinx.coroutines.runBlocking

/**
 * specs/engine.md, Receive: store, sort, notify, index, with a plain notification after 300 ms or any failure.
 * The only silence is a decision: a blocked sender, a muted chat, a kind switched off. Every step can be replaced.
 */
class Receiver(
    private val context: Context,
    private val kind: Int = Kind.SMS,
    /** The id in Android's store, or null when it refused the row. [HAVE] plus an id: stored before. */
    private val store: (IncomingSms) -> Long? = { Graph.store.insertReceived(it)?.lastPathSegment?.toLongOrNull() },
    private val row: (IncomingSms, Long) -> StoreRow = { m, id ->
        StoreRow(Kind.SMS, id, m.address, m.body, m.receivedAt, m.sentAt, Sms.MESSAGE_TYPE_INBOX, false, m.subId)
    },
    private val sort: (StoreRow) -> Arrival = { runBlocking { Graph.index.arrival(it) } },
    private val on: (Category) -> Boolean = { Graph.settings.bool("notify.${it.name.lowercase()}") },
    private val notify: (Post, () -> String?) -> Unit = { post, plain -> Graph.notifier.post(post, plain) },
    private val index: (StoreRow) -> Unit = { runBlocking { Graph.index.addReceived(it) } },
    private val derive: () -> Unit = { runBlocking { Graph.derive(); Graph.alarms.plan() } },
    private val plain: (IncomingSms, Category?, Long, Boolean) -> String = { m, category, ref, notSaved ->
        Graph.notifier.plain(m, category, ref, notSaved)
    },
    private val withdraw: (String) -> Unit = { Graph.notifier.withdraw(it) },
    private val now: () -> Long = System::currentTimeMillis,
    private val plainAfterMs: Long = 300,
    /** Android ends a receiver at 10 s. */
    private val giveUpMs: Long = 8_000,
    /** What the first matching notification rule says. */
    private val rule: (IncomingSms, Arrival) -> Outcome? = { m, arrival -> RulesFeature.store.outcome(m, arrival) },
    /** After indexing: what an announced message's notification can say more about it, such as its parcel. */
    private val enrich: (ref: Long) -> Unit = { runBlocking { RulesFeature.enrich(it) } },
    /** Whether it belongs to a parcel the user muted. It may index the message to find out. */
    private val muted: (StoreRow) -> Boolean = { runBlocking { ParcelLines.muted(it) } },
    private val autoCopy: () -> Boolean = { Graph.settings.bool("otp.autoCopy") },
    private val copy: (String) -> Unit = { copyCode(context, it) },
) {
    /**
     * Returns at once. [finish] is called exactly once, also when a step hangs. [after] runs after the last step,
     * with the id in Android's store.
     */
    fun handle(message: IncomingSms, after: (Long) -> Unit = {}, finish: () -> Unit) {
        val run = Run(message, finish)
        thread(name = "receive-timer") {
            if (!run.answered.await(plainAfterMs, TimeUnit.MILLISECONDS)) run.plain()
            if (!run.done.await(giveUpMs, TimeUnit.MILLISECONDS)) {
                run.plain()
                run.finish()
            }
        }
        thread(name = "receive") {
            try {
                steps(run, after)
            } catch (e: Throwable) {
                run.plain()
            } finally {
                run.done.countDown()
                run.answered.countDown()
                run.finish()
            }
        }
    }

    private fun steps(run: Run, after: (Long) -> Unit) {
        val started = SystemClock.elapsedRealtime()
        val message = run.message
        var id = runCatching { store(message) }.getOrNull()
        if (id != null && id <= HAVE) {
            run.quiet()
            after(HAVE - id)
            return
        }
        run.notSaved = id == null
        if (id != null) run.ref = Notifier.ref(kind, id)
        val saved = runCatching { row(message, id ?: -1) }.getOrNull()

        val arrival = saved?.let { runCatching { sort(it) }.getOrNull() }
        if (arrival == null) {
            run.plain()
        } else {
            run.category = arrival.category
            try {
                announce(run, arrival, saved)
            } catch (e: Throwable) {
                run.plain()
            }
        }
        run.answered.countDown()

        if (id != null && saved != null) runCatching { index(saved) }
        if (id != null) runCatching { derive() }
        if (id != null && run.shown) runCatching { enrich(run.ref) }
        if (BuildConfig.DEBUG) runCatching { Log.d(TAG, "id=$id ms=${SystemClock.elapsedRealtime() - started}") }
        id?.let(after)
    }

    private fun announce(run: Run, arrival: Arrival, saved: StoreRow) {
        // A blocked sender comes first, so a failing rule can't announce one. A message the store didn't take has no
        // other copy, so it is always shown.
        if (!run.notSaved && arrival.blocked) return run.quiet()
        val message = run.message
        var outcome = rule(message, arrival)
        if (run.notSaved) {
            outcome = outcome?.takeIf { it.style != Style.NONE }
        } else {
            val muted = arrival.mutedUntil == -1L || arrival.mutedUntil > now()
            val decided = Decision.of(false, outcome, muted, on(arrival.category))
            if (!decided.announce) return run.quiet()
            // A rule set to Loud or Full screen still passes. A failure here announces.
            val passes = outcome?.style == Style.LOUD || outcome?.style == Style.FULL_SCREEN
            if (!passes && arrival.category == Category.DELIVERY && runCatching { muted(saved) }.getOrDefault(false)) return run.quiet()
        }
        var used: String? = null
        val post = Post(
            category = arrival.category,
            title = arrival.contactName ?: message.address.ifBlank { context.getString(R.string.notify_unknown_sender) },
            address = message.address,
            body = message.body,
            timeMs = message.receivedAt,
            ref = run.ref,
            chatId = arrival.chatId,
            isOtp = arrival.isOtp,
            scam = arrival.scam,
            notSaved = run.notSaved,
            rule = outcome,
            subId = message.subId,
        )
        run.shown = true
        try {
            notify(post) { run.replace().also { used = it } }
        } catch (e: Throwable) {
            run.failed()
            throw e
        }
        run.replace()
        // The timer fired while this one was going up.
        run.tag?.takeIf { it != used }?.let(withdraw)
        // Only now that the notification is up.
        if (post.isOtp && !post.scam) runCatching { if (autoCopy()) Otp.code(post.body)?.let(copy) }
    }

    private inner class Run(val message: IncomingSms, private val end: () -> Unit) {
        /** Something is shown, or the code decided nothing will be. */
        val answered = CountDownLatch(1)
        val done = CountDownLatch(1)
        private val finished = AtomicBoolean()

        @Volatile var category: Category? = null
        @Volatile var ref = 0L
        @Volatile var notSaved = false
        @Volatile var tag: String? = null
        var shown = false
        private var settled = false

        /** Posts the plain notification once, unless the answer is already known. */
        @Synchronized
        fun plain() {
            if (settled || tag != null) return
            tag = runCatching { plain(message, category, ref, notSaved) }.getOrNull()
        }

        /** The full notification is about to go up: no plain one after this. */
        @Synchronized
        fun replace(): String? {
            settled = true
            return tag
        }

        /** The full notification never went up. */
        @Synchronized
        fun failed() {
            settled = false
        }

        @Synchronized
        fun quiet() {
            settled = true
            answered.countDown()
            tag?.let { runCatching { withdraw(it) } }
        }

        fun finish() {
            if (finished.compareAndSet(false, true)) end()
        }
    }

    companion object {
        /** [store] answers `HAVE - id` for a message it already had. */
        const val HAVE = -1_000L
        private const val TAG = "MsgReceive"
    }
}
