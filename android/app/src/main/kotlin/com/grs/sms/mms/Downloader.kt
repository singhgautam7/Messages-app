package com.grs.sms.mms

import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.telephony.SmsManager
import android.telephony.TelephonyManager
import androidx.core.content.FileProvider
import com.grs.sms.Category
import com.grs.sms.Graph
import com.grs.sms.R
import com.grs.sms.channel.Result
import com.grs.sms.data.Db
import com.grs.sms.data.Index
import com.grs.sms.data.Kind
import com.grs.sms.data.MessageEntity
import com.grs.sms.data.MmsState
import com.grs.sms.mms.pdu.AcknowledgeInd
import com.grs.sms.mms.pdu.GenericPdu
import com.grs.sms.mms.pdu.NotifyRespInd
import com.grs.sms.mms.pdu.PduComposer
import com.grs.sms.mms.pdu.PduHeaders
import com.grs.sms.notify.Notifier
import com.grs.sms.notify.Post
import com.grs.sms.receive.Receiver
import com.grs.sms.store.IncomingSms
import com.grs.sms.store.MmsNotice
import com.grs.sms.store.SmsStore
import com.grs.sms.store.StoreRow
import com.grs.sms.store.Stored
import com.grs.sms.system.Due
import com.grs.sms.system.Moment
import com.grs.sms.system.Settings
import com.grs.sms.system.Sims
import java.io.File
import kotlin.concurrent.thread
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull

/**
 * Picture messages coming in: the notice, the download and what the carrier is told. The notice is kept in Android's
 * store before anything is fetched, so a failed download still leaves a message with Download.
 */
class Downloader(
    private val context: Context,
    private val store: SmsStore = Graph.store,
    private val db: Db = Graph.db,
    private val index: Index = Graph.index,
    private val notifier: Notifier = Graph.notifier,
    private val settings: Settings = Graph.settings,
    private val sims: Sims = Graph.sims,
    private val roaming: (Int) -> Boolean = { subId ->
        runCatching {
            val manager = context.getSystemService(TelephonyManager::class.java)
            (if (subId >= 0) manager.createForSubscriptionId(subId) else manager).isNetworkRoaming
        }.getOrDefault(false)
    },
    /** Asks Android to fetch [url] into [uri] and to report to [done]. */
    private val fetch: (subId: Int, url: String, uri: Uri, done: PendingIntent) -> Unit = { subId, url, uri, done ->
        smsManager(sims, subId).downloadMultimediaMessage(context, url, uri, null, done)
    },
    private val transmit: (subId: Int, uri: Uri) -> Unit = { subId, uri ->
        smsManager(sims, subId).sendMultimediaMessage(context, uri, null, null, null)
    },
    private val io: CoroutineDispatcher = Dispatchers.IO,
    private val now: () -> Long = System::currentTimeMillis,
    /** The pipeline of a text message, with the notice stored in place of a text. */
    private val pipeline: (keep: (IncomingSms) -> Long?) -> Receiver = { keep ->
        Receiver(
            context,
            kind = Kind.MMS,
            store = keep,
            row = { m, id ->
                store.rows(Kind.MMS, listOf(id)).orNull()?.firstOrNull()?.copy(subId = m.subId)
                    ?: StoreRow(Kind.MMS, id, m.address, "", m.receivedAt, subId = m.subId, mmsState = MmsState.WAITING)
            },
            sort = { runBlocking { index.arrival(it) } },
            on = { settings.bool("notify.${it.name.lowercase()}") },
            notify = { post, plain -> notifier.post(post, plain) },
            index = { runBlocking { index.addReceived(it) } },
            plain = notifier::plain,
            withdraw = notifier::withdraw,
            now = now,
        )
    },
    /** A notice that can't be read, kept as a text so that it stays under All. */
    private val keepText: (IncomingSms, () -> Unit) -> Unit = { m, finish -> Graph.receiver.handle(m, finish = finish) },
    /** Sets the alarm again, without being waited for. */
    private val plan: () -> Unit = { Graph.scope.launch { Graph.alarms.plan() } },
) : Due {
    private val flights by lazy { context.getSharedPreferences("engine_mms", Context.MODE_PRIVATE) }

    // ── the notice ──

    /** What a WAP push brought. Returns at once, [finish] is called exactly once. */
    fun received(pdu: ByteArray, subId: Int, finish: () -> Unit) {
        thread(name = "mms") {
            var handedOn = false
            try {
                if (!store.hasRole()) return@thread
                val time = now()
                when (val parsed = PduReader.parse(pdu)) {
                    is Pdu.Notification -> {
                        val message = IncomingSms(parsed.from.orEmpty(), words(R.string.notify_picture), time, time, subId)
                        handedOn = true
                        pipeline { keep(parsed, it) }.handle(message, after = { auto(it) }, finish = finish)
                    }
                    // It says it is a notice and can't be read: say so rather than nothing.
                    null -> if (pdu.size > 1 && pdu[0] == 0x8C.toByte() && pdu[1] == 0x82.toByte()) {
                        handedOn = true
                        keepText(IncomingSms("", words(R.string.mms_e46), time, time, subId), finish)
                    }
                    // Delivery and read reports are not messages. Sending MMS comes later and will read them.
                    else -> Unit
                }
            } catch (e: Throwable) {
                // Nothing a network can send may crash us.
            } finally {
                if (!handedOn) finish()
            }
        }
    }

    private fun keep(notice: Pdu.Notification, message: IncomingSms): Long? = synchronized(LOCK) {
        store.mmsByLocation(notice.contentLocation, notice.transactionId)?.let { return Receiver.HAVE - it }
        store.insertMmsNotice(notice, message.address, message.subId, message.receivedAt)
    }

    private fun auto(providerId: Long) = runBlocking {
        val message = indexed(providerId) ?: return@runBlocking
        val notice = store.mmsNotice(providerId) ?: return@runBlocking
        if (notice.downloaded) return@runBlocking
        val wanted = settings.bool("mms.autoDownload") && (settings.bool("mms.roaming") || !roaming(message.subId))
        if (wanted || expired(notice)) {
            start(message, notice, auto = true, attempt = 0)
        } else if (message.mmsState == MmsState.WAITING) {
            acknowledge(message, deferred(notice))
        }
    }

    /** The index row of a stored MMS, added now if the pipeline couldn't. */
    private suspend fun indexed(providerId: Long): MessageEntity? {
        db.messages().byProvider(Kind.MMS, providerId)?.let { return it }
        val row = store.rows(Kind.MMS, listOf(providerId)).orNull()?.firstOrNull() ?: return null
        index.add(listOf(row), live = true)
        return db.messages().byProvider(Kind.MMS, providerId)
    }

    // ── the download ──

    /** The Download button. Safe to press twice. */
    suspend fun download(messageId: Long): Result = withContext(io) {
        if (!store.hasRole()) return@withContext Result(ok = false, errorId = "E-02")
        val message = db.messages().byId(messageId)?.takeIf { it.kind == Kind.MMS }
            ?: return@withContext Result(ok = false, errorId = "E-46")
        val notice = store.mmsNotice(message.providerId) ?: return@withContext Result(ok = false, errorId = "E-46")
        if (notice.downloaded) {
            // Stored, but the process ended before the index heard of it.
            store.rows(Kind.MMS, listOf(message.providerId)).orNull()?.firstOrNull()
                ?.let { index.mmsArrived(message.id, it.copy(subId = message.subId)) }
            return@withContext Result(ok = true)
        }
        // By hand, so the carrier is acknowledged and not answered.
        val error = start(message, notice, auto = false, attempt = 0)
        if (error == 0) Result(ok = true) else Result(ok = false, errorId = "E-$error")
    }

    private fun expired(notice: MmsNotice) = notice.expiryMs in 1 until now()

    /** 0 when the download is under way, else the row of the error catalogue. */
    private suspend fun start(message: MessageEntity, notice: MmsNotice, auto: Boolean, attempt: Int): Int {
        val id = message.providerId
        if (expired(notice)) return fail(message, E_EXPIRED)
        val present = sims.active()
        if (message.subId >= 0 && present.isNotEmpty() && present.none { it.subId == message.subId }) return fail(message, E_SIM)
        synchronized(LOCK) {
            val since = flights.getLong("$id", 0)
            if (attempt == 0 && since > 0 && now() - since in 0 until IN_FLIGHT_MS) return 0
            flights.edit().putLong("$id", now()).commit()
        }
        return try {
            index.mmsState(message.id, MmsState.DOWNLOADING)
            val file = file(id).apply { delete() }
            val done = Intent(context, MmsResultReceiver::class.java)
                .setData(Uri.fromParts("mms", "$id", null))
                .putExtra(ID, id).putExtra(AUTO, auto).putExtra(ATTEMPT, attempt)
            // Android fills in the HTTP status.
            val mutable = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) PendingIntent.FLAG_MUTABLE else 0
            val pending = PendingIntent.getBroadcast(context, 0, done, PendingIntent.FLAG_UPDATE_CURRENT or mutable)
            fetch(message.subId, notice.contentLocation, uri(file), pending)
            plan() // Should no result ever come.
            0
        } catch (e: Exception) {
            flights.edit().remove("$id").commit()
            fail(message, E_FAILED)
        }
    }

    /** What Android said about a download. */
    suspend fun finished(providerId: Long, resultCode: Int, httpStatus: Int, auto: Boolean, attempt: Int) {
        // The flight is dropped only once the row has left DOWNLOADING, so that a death in between is noticed.
        val message = indexed(providerId) ?: return
        val notice = store.mmsNotice(providerId) ?: return
        if (notice.downloaded) return
        if (resultCode != android.app.Activity.RESULT_OK) {
            if (attempt == 0 && resultCode in RETRY_ONCE && httpStatus != 404) {
                start(message, notice, auto, attempt = 1)
            } else {
                fail(message, errorFor(resultCode, httpStatus))
            }
            return
        }
        val file = file(providerId)
        // The raw file stays when it can't be read.
        val pdu = runCatching {
            file.takeIf { it.length() <= PduReader.MAX_BYTES }?.readBytes()?.let(PduReader::parse) as? Pdu.Retrieved
        }.getOrNull() ?: return run { fail(message, E_UNREADABLE) }
        if (pdu.status != 0 && pdu.status != PduHeaders.RETRIEVE_STATUS_OK) {
            val gone = pdu.status == PduHeaders.RETRIEVE_STATUS_ERROR_TRANSIENT_MESSAGE_NOT_FOUND ||
                pdu.status == PduHeaders.RETRIEVE_STATUS_ERROR_PERMANENT_MESSAGE_NOT_FOUND
            fail(message, if (gone) E_EXPIRED else E_REFUSED)
            return
        }
        // Not saved, not acknowledged: the carrier keeps it.
        if (store.saveMms(providerId, pdu) !is Stored.Ok) return run { fail(message, E_SPACE) }
        val row = store.rows(Kind.MMS, listOf(providerId)).orNull()?.firstOrNull() ?: return
        index.mmsArrived(message.id, row.copy(subId = message.subId))
        val reply = if (auto) retrieved(notice) else pdu.transactionId?.let(::acknowledged)
        flights.edit().remove("$providerId").commit()
        acknowledge(message, reply)
        file.delete()
        announce(message.id, row.body.ifBlank { words(R.string.notify_picture) })
    }

    // A download whose result never came. Its row gets the Retry button.
    override suspend fun next(): Moment? = withContext(io) {
        flights.all.values.filterIsInstance<Long>().minOrNull()?.let { Moment(it + IN_FLIGHT_MS) }
    }

    override suspend fun run(nowMs: Long) = withContext(io) {
        for ((key, since) in flights.all) {
            if (since is Long && nowMs - since in 0 until IN_FLIGHT_MS) continue
            val message = key.toLongOrNull()?.let { db.messages().byProvider(Kind.MMS, it) }
            if (message?.mmsState == MmsState.DOWNLOADING) fail(message, E_FAILED) else flights.edit().remove(key).commit()
        }
    }

    private suspend fun fail(message: MessageEntity, error: Int): Int {
        index.mmsState(message.id, if (error == E_EXPIRED) MmsState.EXPIRED else MmsState.FAILED, error)
        flights.edit().remove("${message.providerId}").commit()
        announce(message.id, "${words(R.string.notify_picture)}. ${words(WORDS.getValue(error))}")
        return error
    }

    /** Changes the notification of this message, if it is still up. */
    private fun announce(messageId: Long, text: String) {
        val message = db.messages().byId(messageId) ?: return
        val chat = db.chats().byId(message.chatId) ?: return
        val title = chat.contactName ?: chat.address.ifBlank { words(R.string.notify_unknown_sender) }
        val author = message.author
        notifier.update(
            Post(
                Category.of(message.category), title, chat.address,
                if (author == null) text else "$author: $text", message.dateMs,
                Notifier.ref(Kind.MMS, message.providerId), chat.id, message.isOtp, message.scam,
            ),
        )
    }

    // ── telling the carrier ──

    private fun deferred(notice: MmsNotice) = runCatching {
        NotifyRespInd(PduHeaders.CURRENT_MMS_VERSION, bytes(notice.transactionId), PduHeaders.STATUS_DEFERRED)
    }.getOrNull()

    private fun retrieved(notice: MmsNotice) = runCatching {
        NotifyRespInd(PduHeaders.CURRENT_MMS_VERSION, bytes(notice.transactionId), PduHeaders.STATUS_RETRIEVED)
    }.getOrNull()

    private fun acknowledged(transactionId: String) = runCatching {
        AcknowledgeInd(PduHeaders.CURRENT_MMS_VERSION, bytes(transactionId))
    }.getOrNull()

    /** Failing is harmless: the carrier offers the message again, and it is known by then. */
    private fun acknowledge(message: MessageEntity, reply: GenericPdu?) {
        if (reply == null) return
        runCatching {
            val file = file(message.providerId, "ack")
            file.writeBytes(PduComposer(context, reply).make()!!)
            transmit(message.subId, uri(file))
        }
    }

    /** Ids go back one byte per char, as [PduReader] read them. */
    private fun bytes(id: String) = id.toByteArray(Charsets.ISO_8859_1)

    private fun file(providerId: Long, suffix: String = "pdu") =
        File(context.cacheDir, "mms").apply { mkdirs() }.resolve("$providerId.$suffix")

    private fun uri(file: File): Uri = FileProvider.getUriForFile(context, "${context.packageName}.mms", file)

    private fun words(id: Int) = context.getString(id)

    companion object {
        const val ID = "id"
        const val AUTO = "auto"
        const val ATTEMPT = "attempt"

        private const val E_DATA_OFF = 37
        private const val E_NO_DATA = 38
        private const val E_FAILED = 39
        private const val E_NOT_ALLOWED = 40
        private const val E_NOT_READY = 41
        private const val E_SIM = 42
        private const val E_REFUSED = 44
        private const val E_EXPIRED = 45
        private const val E_UNREADABLE = 46
        private const val E_SPACE = 47

        private val WORDS = mapOf(
            E_DATA_OFF to R.string.mms_e37, E_NO_DATA to R.string.mms_e38, E_FAILED to R.string.mms_e39,
            E_NOT_ALLOWED to R.string.mms_e40, E_NOT_READY to R.string.mms_e41, E_SIM to R.string.mms_e42,
            E_REFUSED to R.string.mms_e44, E_EXPIRED to R.string.mms_e45, E_UNREADABLE to R.string.mms_e46,
            E_SPACE to R.string.mms_e47,
        )

        /** After this long a download with no result can be asked for again. */
        private const val IN_FLIGHT_MS = 5 * 60_000L

        /** Unspecified, HTTP, I/O, retry and configuration errors. */
        private val RETRY_ONCE = setOf(1, 4, 5, 6, 7)

        private val LOCK = Any()

        /** `SmsManager.MMS_ERROR_*` to the error catalogue, section D. */
        fun errorFor(resultCode: Int, httpStatus: Int): Int = when {
            httpStatus == 404 -> E_EXPIRED
            resultCode == SmsManager.MMS_ERROR_INVALID_APN || resultCode == SmsManager.MMS_ERROR_UNABLE_CONNECT_MMS ||
                resultCode == 8 -> E_NO_DATA
            resultCode == SmsManager.MMS_ERROR_CONFIGURATION_ERROR -> E_NOT_READY
            resultCode == 9 || resultCode == 10 -> E_SIM
            resultCode == 11 -> E_DATA_OFF
            resultCode == 12 -> E_NOT_ALLOWED
            else -> E_FAILED
        }

        private fun smsManager(sims: Sims, subId: Int) =
            sims.smsManager(if (subId >= 0) subId else android.telephony.SubscriptionManager.getDefaultSmsSubscriptionId())
    }
}

class MmsResultReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.data?.scheme == "mms-send") return mmsSent(context, intent)
        val id = intent.getLongExtra(Downloader.ID, -1).takeIf { it >= 0 } ?: return
        val result = resultCode
        val http = intent.getIntExtra(SmsManager.EXTRA_MMS_HTTP_STATUS, 0)
        val pending = goAsync()
        val work = Graph.scope.launch(Dispatchers.IO) {
            runCatching {
                Graph.downloader.finished(
                    id, result, http, intent.getBooleanExtra(Downloader.AUTO, false), intent.getIntExtra(Downloader.ATTEMPT, 1),
                )
            }
        }
        Graph.scope.launch {
            withTimeoutOrNull(9_000) { work.join() }
            pending.finish()
        }
    }
}
