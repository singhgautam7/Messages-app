package com.grs.sms.send

import android.app.Activity
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.provider.Settings.Global
import android.provider.Telephony.Sms
import android.telephony.SmsMessage
import com.grs.sms.system.Due
import com.grs.sms.system.Moment
import com.grs.sms.system.earliest
import com.grs.sms.Graph
import com.grs.sms.channel.PartCount
import com.grs.sms.channel.Result
import com.grs.sms.channel.Sim
import com.grs.sms.channel.SimChoice
import com.grs.sms.channel.errorId
import com.grs.sms.channel.failed
import com.grs.sms.data.Db
import com.grs.sms.data.Index
import com.grs.sms.data.Kind
import com.grs.sms.data.MessageEntity
import com.grs.sms.data.SendPartEntity
import com.grs.sms.data.SendState
import com.grs.sms.data.SenderType
import com.grs.sms.data.SyncStateEntity
import com.grs.sms.mms.MmsSender
import com.grs.sms.mms.Pdu
import com.grs.sms.mms.PduReader
import com.grs.sms.mms.pdu.PduHeaders
import com.grs.sms.notify.Notifier
import com.grs.sms.notify.errorWords
import com.grs.sms.sim.SimInfo
import com.grs.sms.sim.SimPick
import com.grs.sms.sim.SimSetting
import com.grs.sms.sim.pickSim
import com.grs.sms.store.SmsStore
import com.grs.sms.store.StoreError
import com.grs.sms.store.StoreRow
import com.grs.sms.store.Stored
import com.grs.sms.system.Settings
import com.grs.sms.system.SimState
import java.util.UUID
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext

/**
 * The only caller of the radio for texts.
 *
 * A message never goes out twice by itself: `client_id` makes one row, and the radio is only called
 * after an atomic move to SENDING (from QUEUED, or by [retry]). Nothing moves back to QUEUED.
 */
class Sender(
    private val context: Context,
    private val db: Db = Graph.db,
    private val index: Index = Graph.index,
    private val store: SmsStore = Graph.store,
    private val settings: Settings = Graph.settings,
    private val held: () -> Boolean = { Graph.role.held() },
    private val activeSims: () -> List<SimInfo> = { Graph.sims.active() },
    private val defaultSubId: () -> Int? = { Graph.sims.defaultSubId() },
    private val simState: (Int) -> SimState = { Graph.sims.state(it) },
    private val divide: (Int, String) -> List<String> = { subId, text -> Graph.sims.smsManager(subId).divideMessage(text) },
    private val radio: Radio = Radio { subId, to, parts, sent, delivered ->
        val manager = Graph.sims.smsManager(subId)
        if (parts.size == 1) {
            manager.sendTextMessage(to, null, parts[0], sent[0], delivered?.get(0))
        } else {
            manager.sendMultipartTextMessage(to, null, ArrayList(parts), ArrayList(sent), delivered?.let { ArrayList(it) })
        }
    },
    private val mms: MmsRadio = MmsRadio { subId, id, providerId, attempt -> MmsSender.transmit(context, store, Graph.sims, subId, id, providerId, attempt) },
    private val scope: CoroutineScope = Graph.scope,
    private val io: CoroutineDispatcher = Dispatchers.IO,
    private val now: () -> Long = System::currentTimeMillis,
    private val wait: suspend (Long) -> Unit = { delay(it) },
    /** Called after each step of a send, so a test can stop the process there. */
    private val step: (String) -> Unit = {},
    /** A send ended as failed or not confirmed: its notification. */
    private val announce: (MessageEntity, Int) -> Unit = { m, error -> announceFailed(db, m, error) },
    /** It is on its way again, went, or is gone. */
    private val withdraw: (Long) -> Unit = { id -> runCatching { Graph.notifier.withdraw("fail:$id") } },
    /** Sets the alarm again, without being waited for. */
    private val plan: () -> Unit = { Graph.scope.launch { Graph.alarms.plan() } },
) : Due {
    fun interface Radio {
        fun send(subId: Int, to: String, parts: List<String>, sent: List<PendingIntent>, delivered: List<PendingIntent>?)
    }

    /** Composes the stored MMS and hands it to Android, which answers [mmsSent]. */
    fun interface MmsRadio {
        fun send(subId: Int, id: Long, providerId: Long, attempt: Long)
    }

    private val messages = db.messages()
    private val chats = db.chats()
    private val state = db.state()

    /** Every change of a send state happens under this, so cancel, claim, retry and results can't cross. */
    private suspend fun <T> locked(block: suspend () -> T): T = withContext(io) { lock.withLock { block() } }

    // ── send ──

    /** [undo]: the composer, whose user can take it back during `send.delay`. Everything else goes at once. */
    suspend fun send(clientId: String, chatId: Long, text: String, subId: Long, undo: Boolean = true): Result = locked {
        deliver(clientId, chatId, text, emptyList(), subId, undo)
    }

    /** A picture message. [files] are already small enough for the carrier. */
    suspend fun sendMms(clientId: String, chatId: Long, text: String, files: List<Pdu.Part>, subId: Long): Result = locked {
        deliver(clientId, chatId, text, files, subId, true)
    }

    /** Under the lock. Row first, then radio. Text to a group goes as MMS unless the user chose separate texts. */
    private suspend fun deliver(clientId: String, chatId: Long, text: String, files: List<Pdu.Part>, subId: Long, undo: Boolean): Result {
        (messages.byClientId(clientId) ?: messages.byClientId("$clientId#0"))?.let { return Result(true, id = it.id) }
        if (text.isBlank() && files.isEmpty()) return error(BAD_CONTENT)
        if (!held()) return error(ROLE_LOST)
        val chat = chats.byId(chatId) ?: return error(NOT_SENT)
        val group = chat.type == SenderType.GROUP
        if (chat.type == SenderType.LETTERS) return error(BAD_NUMBER)
        val together = group && settings.string("mms.group") != "sms"
        val asMms = files.isNotEmpty() || together

        var sim = subId.toInt()
        if (sim < 0) {
            val choice = choose(chatId)
            choice.errorId?.let { return Result(false, it) }
            sim = choice.subId?.toInt() ?: return error(WHICH_SIM)
        }
        simError(sim, chat.simLock).let { if (it != 0) return error(it) }

        // A signature belongs under words, not under a lone picture.
        val body = if (text.isBlank()) "" else outgoing(text)
        val delayMs = if (undo) settings.int("send.delay") * 1000L else 0L
        val people = if (group) chat.address.lines() else listOf(chat.address)
        val batches = if (together) listOf(people) else people.map(::listOf)
        var first: MessageEntity? = null
        for ((i, to) in batches.withIndex()) {
            val at = now()
            // Several people are spaced out, so the network's limit isn't hit.
            val wait = delayMs + i * SPACE_MS
            val stored = if (asMms) store.insertOutgoingMms(to, body, files, at, sim) else store.insertOutgoing(to[0], body, at, sim)
            if (stored is Stored.Failed) return failed(stored.error)
            step("stored")
            val providerId = (stored as Stored.Ok).value
            val row = if (asMms) {
                store.rows(Kind.MMS, listOf(providerId)).orNull()?.firstOrNull()?.copy(subId = sim)
                    ?: StoreRow(Kind.MMS, providerId, to[0], body, at, box = Sms.MESSAGE_TYPE_OUTBOX, read = true, subId = sim, members = to.takeIf { it.size > 1 }.orEmpty())
            } else {
                StoreRow(Kind.SMS, providerId, to[0], body, at, box = Sms.MESSAGE_TYPE_OUTBOX, read = true, subId = sim)
            }
            val id = index.addOutgoing(row, if (batches.size > 1) "$clientId#$i" else clientId, if (wait > 0) at + wait else 0)
            // Here, under the lock. [text] is as typed, so our signature doesn't come into it.
            if (i == 0) index.dropDraft(chatId, text)
            step("indexed")
            if (wait > 0) {
                later(id, wait)
                plan() // Should this process die while it waits.
            } else {
                dispatch(id)
            }
            if (first == null) first = messages.byId(id)
        }
        return Result(true, errorId = errorId(first!!.error), id = first.id)
    }

    private fun later(id: Long, ms: Long) {
        scope.launch {
            wait(ms)
            locked { dispatch(id) }
        }
    }

    /** QUEUED to the radio. Only one caller gets past the claim. Under the lock. */
    private suspend fun dispatch(id: Long) {
        val m = messages.byId(id)?.takeIf { it.state == SendState.QUEUED } ?: return
        val attempt = newAttempt(id)
        if (!index.claim(id)) return
        step("claimed")
        plan() // For a result that never comes. Launched, so the send does not wait.
        transmit(m, attempt, m.subId)
    }

    /** The row is SENDING. Sends the parts that haven't gone. */
    private suspend fun transmit(m: MessageEntity, attempt: Long, subId: Int) {
        val chat = chats.byId(m.chatId)
        val error = when {
            !held() -> ROLE_LOST
            chat == null -> NOT_SENT
            else -> simError(subId, chat.simLock)
        }
        if (error != 0) return finish(m, SendState.FAILED, error)
        if (m.kind == Kind.MMS) {
            try {
                mms.send(subId, m.id, m.providerId, attempt)
                step("radio")
                watch(m.id, attempt, MMS_NO_RESULT_MS)
            } catch (e: SecurityException) {
                finish(m, SendState.FAILED, NO_PERMISSION)
            } catch (e: Exception) {
                finish(m, SendState.FAILED, MMS_FAILED)
            }
            return
        }
        try {
            val all = divide(subId, messages.body(m.id).orEmpty())
            var old = state.parts(m.id)
            if (old.size != all.size) {
                messages.deleteParts(m.id)
                old = emptyList()
            }
            val gone = old.filter { it.state in GONE }.map { it.part }.toSet()
            val missing = all.indices.filter { it !in gone }
            if (missing.isEmpty()) return resolve(m)
            missing.forEach { state.put(SendPartEntity(m.id, it, SendState.SENDING)) }
            step("parts")
            val reports = settings.bool("send.deliveryReports")
            radio.send(
                subId,
                chat!!.address,
                missing.map { all[it] },
                missing.map { intent(SentReceiver::class.java, m.id, it, attempt, PendingIntent.FLAG_IMMUTABLE) },
                // Android fills the report's PDU into this one.
                if (reports) missing.map { intent(DeliveredReceiver::class.java, m.id, it, attempt, PendingIntent.FLAG_MUTABLE) } else null,
            )
            step("radio")
            watch(m.id, attempt, NO_RESULT_MS)
        } catch (e: SecurityException) {
            finish(m, SendState.FAILED, NO_PERMISSION)
        } catch (e: Exception) {
            finish(m, SendState.FAILED, NOT_SENT)
        }
    }

    private fun intent(receiver: Class<*>, id: Long, part: Int, attempt: Long, flag: Int) = PendingIntent.getBroadcast(
        context,
        ((id shl 8) or part.toLong()).toInt(),
        Intent(context, receiver).setData(Uri.parse("sms-part://$id/$part/$attempt")),
        flag,
    )

    // ── results ──

    /** One part's sent broadcast. Harmless when repeated, late, or for a message that is gone. */
    suspend fun sent(id: Long, part: Int, attempt: Long, resultCode: Int) = locked {
        val m = messages.byId(id)?.takeIf { !it.incoming && it.state != SendState.QUEUED } ?: return@locked
        val row = state.parts(id).firstOrNull { it.part == part }?.takeIf { it.state !in GONE } ?: return@locked
        if (resultCode == Activity.RESULT_OK) {
            state.put(row.copy(state = SendState.SENT, resultCode = 0))
        } else {
            // A failure of an earlier attempt says nothing about the one running now. No error code is no result.
            if (attempt != attemptOf(id) || errorFor(resultCode) == NOT_CONFIRMED) return@locked
            state.put(row.copy(state = SendState.FAILED, resultCode = resultCode))
        }
        resolve(m)
    }

    /**
     * What Android said about a picture message. [response] is the carrier's answer. A success counts even when late;
     * a failure that leaves it unsure whether it went is "not confirmed", and nothing is sent again by itself.
     */
    suspend fun mmsSent(id: Long, attempt: Long, resultCode: Int, httpStatus: Int, response: ByteArray?) = locked {
        val m = messages.byId(id)?.takeIf { !it.incoming && it.kind == Kind.MMS } ?: return@locked
        if (m.state != SendState.SENDING && m.state != SendState.NOT_CONFIRMED) return@locked
        if (resultCode == Activity.RESULT_OK) {
            val reply = response?.let(PduReader::parse) as? Pdu.SendResult
            // A transfer can succeed and the carrier still refuse the message.
            if (reply != null && reply.status != PduHeaders.RESPONSE_STATUS_OK) finish(m, SendState.FAILED, MMS_REFUSED) else finish(m, SendState.SENT, 0)
            return@locked
        }
        if (attempt != attemptOf(id)) return@locked
        val error = MmsSender.errorFor(resultCode, httpStatus)
        if (error == NOT_CONFIRMED) unsure(m) else finish(m, SendState.FAILED, error, resultCode)
    }

    /** One part's delivery report. */
    suspend fun delivered(id: Long, part: Int, arrived: Boolean) = locked {
        val m = messages.byId(id)?.takeIf { !it.incoming && it.state != SendState.QUEUED } ?: return@locked
        val row = state.parts(id).firstOrNull { it.part == part }?.takeIf { it.state != SendState.DELIVERED } ?: return@locked
        state.put(row.copy(state = if (arrived) SendState.DELIVERED else SendState.NOT_DELIVERED))
        resolve(m)
    }

    /** The message's state from its parts. While one has no result, it stays as it is. */
    private suspend fun resolve(m: MessageEntity) {
        val parts = state.parts(m.id)
        if (parts.isEmpty() || parts.any { it.state == SendState.SENDING }) return
        val failed = parts.firstOrNull { it.state == SendState.FAILED }
        when {
            failed != null -> {
                if (m.state in GONE) return
                var error = if (parts.any { it.state in GONE }) PARTLY_SENT else errorFor(failed.resultCode)
                if (error == RADIO_OFF && airplane()) error = AIRPLANE
                if (failed.resultCode in LIMIT_CODES && error == PHONE_BUSY && othersWaiting(m)) error = SEND_LIMIT
                if (error == SIM_PROBLEM && activeSims().none { it.subId == m.subId }) error = SIM_GONE
                finish(m, SendState.FAILED, error, failed.resultCode)
            }
            parts.any { it.state == SendState.NOT_DELIVERED } -> finish(m, SendState.NOT_DELIVERED, NOT_DELIVERED_ERROR)
            parts.all { it.state == SendState.DELIVERED } -> finish(m, SendState.DELIVERED, 0)
            else -> finish(m, SendState.SENT, 0)
        }
    }

    /** Whether this is one of several separate texts and some have yet to go. */
    private fun othersWaiting(m: MessageEntity): Boolean {
        val id = m.clientId?.takeIf { '#' in it } ?: return false
        return state.queued(id.substringBeforeLast('#') + "#") > 0
    }

    private suspend fun finish(m: MessageEntity, newState: Int, error: Int, code: Int = 0) {
        val box = if (newState == SendState.FAILED) Sms.MESSAGE_TYPE_FAILED else Sms.MESSAGE_TYPE_SENT
        // Without the role the store refuses. The index still has the truth.
        if (m.kind == Kind.SMS) store.setType(m.providerId, box, code) else store.setMmsBox(m.providerId, box)
        index.setState(m.id, newState, error)
        if (newState == SendState.FAILED) announce(m, error) else withdraw(m.id)
    }

    private suspend fun unsure(m: MessageEntity) {
        index.setState(m.id, SendState.NOT_CONFIRMED, NOT_CONFIRMED)
        announce(m, NOT_CONFIRMED)
    }

    // ── waiting and waking ──

    private fun watch(id: Long, attempt: Long, ms: Long) {
        scope.launch {
            wait(ms)
            locked { if (attemptOf(id) == attempt) expire(id) }
        }
    }

    private suspend fun expire(id: Long) {
        messages.byId(id)?.takeIf { it.state == SendState.SENDING }?.let { unsure(it) }
    }

    /**
     * SENDING rows without a result after two minutes become NOT_CONFIRMED. A QUEUED row never reached the radio:
     * it waits for its time, goes now if under a minute late, and else fails for the user to decide.
     */
    suspend fun settle() = locked {
        for (m in state.unsettled()) {
            val time = now()
            if (m.state == SendState.QUEUED) {
                val due = dueAt(m)
                when {
                    time < due -> later(m.id, due - time)
                    time - due < LATE_MS -> dispatch(m.id)
                    else -> finish(m, SendState.FAILED, NOT_SENT)
                }
            } else {
                val since = since(m)
                val limit = limit(m)
                if (time - since >= limit) expire(m.id) else watch(m.id, since, limit - (time - since))
            }
        }
    }

    private fun dueAt(m: MessageEntity): Long = if (m.sendAt > 0) m.sendAt else m.dateMs
    private fun since(m: MessageEntity): Long = attemptOf(m.id) ?: maxOf(m.dateMs, m.sendAt)
    private fun limit(m: MessageEntity): Long = if (m.kind == Kind.MMS) MMS_NO_RESULT_MS else NO_RESULT_MS

    // The alarm, for when the process and its timers are gone.
    override suspend fun next(): Moment? = withContext(io) {
        earliest(
            state.unsettled().map {
                if (it.state == SendState.QUEUED) Moment(dueAt(it), exact = true)
                else Moment(since(it) + limit(it) + ALARM_GRACE_MS) // the timer in this process wins
            },
        )
    }

    override suspend fun run(nowMs: Long) = settle()

    /** When the running attempt was claimed. It also names the attempt in the result intents. */
    private fun attemptOf(id: Long): Long? = state.value("claim:$id")

    private fun newAttempt(id: Long): Long = maxOf(now(), (attemptOf(id) ?: 0) + 1).also { state.put(SyncStateEntity("claim:$id", it)) }

    // ── the user's other choices ──

    /** Works until the claim. The text comes back as the draft. */
    suspend fun cancel(messageId: Long): Result = locked {
        val m = messages.byId(messageId) ?: return@locked Result(true)
        if (m.state != SendState.QUEUED) return@locked Result(false)
        var text = messages.body(m.id).orEmpty()
        val signature = settings.string("send.signature")
        if (signature.isNotBlank()) text = text.removeSuffix("\n${plain(signature)}").removeSuffix("\n$signature")
        remove(m) { keepDraft(m.chatId, text) }
    }

    suspend fun deleteUnsent(messageId: Long): Result = locked {
        val m = messages.byId(messageId) ?: return@locked Result(true)
        if (m.state !in listOf(SendState.QUEUED, SendState.FAILED, SendState.NOT_CONFIRMED)) return@locked Result(false)
        remove(m) {}
    }

    private suspend fun remove(m: MessageEntity, first: suspend () -> Unit): Result {
        val deleted = store.delete(m.kind, listOf(m.providerId))
        if (deleted is Stored.Failed) return failed(deleted.error)
        first()
        index.remove(listOf(m.id))
        state.forget("claim:${m.id}")
        withdraw(m.id)
        return Result(true)
    }

    /** A new attempt for a failed or not confirmed message, only for the parts not known to have gone. */
    suspend fun retry(messageId: Long, subId: Long): Result = locked {
        val m = messages.byId(messageId) ?: return@locked error(NOT_SENT)
        // A second tap finds the first one's attempt.
        if (m.state != SendState.FAILED && m.state != SendState.NOT_CONFIRMED) return@locked Result(!m.incoming, id = m.id)
        if (!held()) return@locked error(ROLE_LOST)
        val sim = if (subId >= 0) subId.toInt() else m.subId
        simError(sim, chats.byId(m.chatId)?.simLock).let { if (it != 0) return@locked error(it) }
        val outbox = if (m.kind == Kind.SMS) store.setType(m.providerId, Sms.MESSAGE_TYPE_OUTBOX) else store.setMmsBox(m.providerId, Sms.MESSAGE_TYPE_OUTBOX)
        if (outbox is Stored.Failed && outbox.error != StoreError.FAILED) return@locked failed(outbox.error)
        val attempt = newAttempt(m.id)
        if (!index.claimRetry(m.id, sim)) return@locked Result(false, id = m.id)
        withdraw(m.id)
        // What failed last time is tried again.
        state.parts(m.id).filter { it.state == SendState.FAILED }.forEach { state.put(it.copy(state = SendState.SENDING, resultCode = 0)) }
        plan()
        transmit(messages.byId(m.id)!!, attempt, sim)
        Result(true, errorId = errorId(messages.byId(m.id)!!.error), id = m.id)
    }

    /** A notification reply or a call reply. False: not on its way, and the text is kept. */
    suspend fun reply(chatId: Long, text: String): Boolean {
        val choice = simChoice(chatId)
        val subId = choice.subId
        val result = if (choice.ask || choice.errorId != null || subId == null) {
            Result(false)
        } else {
            send(UUID.randomUUID().toString(), chatId, text, subId, undo = false)
        }
        if (!result.ok) {
            locked { keepDraft(chatId, text) }
            return false
        }
        return withContext(io) { messages.byId(result.id!!)?.state != SendState.FAILED }
    }

    /** Never writes over what the user had typed. */
    private suspend fun keepDraft(chatId: Long, text: String) {
        if (text.isBlank()) return
        val old = chats.byId(chatId)?.draft
        index.saveDraft(chatId, if (old == null) text else "$old\n$text")
    }

    // ── SIMs ──

    fun sims(): List<Sim> = activeSims().map { Sim(it.subId.toLong(), it.slot.toLong(), it.label, it.number) }

    suspend fun simChoice(chatId: Long): SimChoice = withContext(io) { choose(chatId) }

    suspend fun lockSim(chatId: Long, subId: Long?): SimChoice = withContext(io) {
        index.setSimLock(chatId, subId?.toInt())
        choose(chatId)
    }

    private fun choose(chatId: Long): SimChoice {
        val active = activeSims()
        val chat = chats.byId(chatId)
        val last = chat?.lastSubId?.takeIf { it >= 0 }
        val lastSlot = active.firstOrNull { it.subId == last }?.slot?.toLong()
        val pick = pickSim(
            active, chat?.simLock, last, SimSetting.of(settings.string("send.simNewChats")), defaultSubId(),
            newChat = chats.lastDate(chatId) == null,
        )
        return when (pick) {
            is SimPick.Use -> SimChoice(
                subId = pick.sim.subId.toLong(), slot = pick.sim.slot.toLong(), locked = chat?.simLock != null,
                lastReceivedSlot = lastSlot, ask = false,
                errorId = if (simState(pick.sim.slot) == SimState.PIN) errorId(SIM_PIN) else null,
            )
            SimPick.Ask -> SimChoice(locked = false, lastReceivedSlot = lastSlot, ask = true)
            is SimPick.LockedMissing -> SimChoice(locked = true, lastReceivedSlot = lastSlot, ask = true, errorId = errorId(LOCKED_SIM_GONE))
            SimPick.None -> SimChoice(locked = chat?.simLock != null, ask = false, errorId = errorId(noSim()))
        }
    }

    private fun noSim() = if ((1..2).any { simState(it) == SimState.PIN }) SIM_PIN else NO_SIM

    /** 0 when [subId] can send. Another SIM is never used instead. */
    private fun simError(subId: Int, lock: Int?): Int {
        val active = activeSims()
        if (active.isEmpty()) return noSim()
        val sim = active.firstOrNull { it.subId == subId } ?: return if (lock == subId) LOCKED_SIM_GONE else SIM_GONE
        return if (simState(sim.slot) == SimState.PIN) SIM_PIN else 0
    }

    private fun airplane() = Global.getInt(context.contentResolver, Global.AIRPLANE_MODE_ON, 0) != 0

    // ── the text ──

    /** Parts and characters left for what would really go out. */
    fun count(text: String): PartCount {
        val length = SmsMessage.calculateLength(if (text.isEmpty()) text else outgoing(text), false)
        return PartCount(parts = length[0].toLong(), left = length[2].toLong(), unicode = length[3] != SmsMessage.ENCODING_7BIT)
    }

    private fun outgoing(text: String): String {
        val signature = settings.string("send.signature")
        return plain(if (signature.isBlank()) text else "$text\n$signature")
    }

    private fun plain(text: String) = if (settings.bool("send.plainChars")) plainChars(text) else text

    private fun error(row: Int) = Result(false, errorId(row))

    companion object {
        private val lock = Mutex()

        private const val NO_RESULT_MS = 120_000L
        // An upload on a slow network takes minutes.
        private const val MMS_NO_RESULT_MS = 600_000L
        private const val LATE_MS = 60_000L
        private const val ALARM_GRACE_MS = 10_000L
        // ponytail: a fixed 30 a minute. Back off further if a phone still refuses.
        private const val SPACE_MS = 2_000L
        private val LIMIT_CODES = listOf(5, 106)

        private fun announceFailed(db: Db, m: MessageEntity, error: Int) {
            runCatching {
                val chat = db.chats().byId(m.chatId) ?: return
                Graph.notifier.failed(
                    m.id, chat.id, chat.contactName ?: chat.address, db.messages().body(m.id).orEmpty(), errorWords(error),
                    Notifier.ref(m.kind, m.providerId),
                )
            }
        }

        /** Part states that mean the network took it. */
        private val GONE = listOf(SendState.SENT, SendState.DELIVERED, SendState.NOT_DELIVERED)
    }
}
