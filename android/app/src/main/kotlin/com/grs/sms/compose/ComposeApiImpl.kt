package com.grs.sms.compose

import com.grs.sms.channel.colorSeed
import android.Manifest
import android.content.ActivityNotFoundException
import android.content.ClipData
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.provider.MediaStore
import com.grs.sms.Graph
import com.grs.sms.channel.compose.ComposeApi
import com.grs.sms.channel.compose.ComposeContact
import com.grs.sms.channel.compose.ComposeDictation
import com.grs.sms.channel.compose.ComposeFile
import com.grs.sms.channel.compose.ComposeLimits
import com.grs.sms.channel.compose.ComposePick
import com.grs.sms.channel.compose.ComposePlayer
import com.grs.sms.channel.compose.ComposeResult
import com.grs.sms.channel.compose.ComposeScheduled
import com.grs.sms.channel.compose.ComposeSource
import com.grs.sms.data.Kind
import com.grs.sms.mms.MmsLimits
import com.grs.sms.mms.MmsSender
import com.grs.sms.system.Consent
import com.grs.sms.system.Prompts
import java.io.File
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/** What another app shared, until the chat takes it. */
object Shared {
    @Volatile var uris: List<Uri> = emptyList()
}

/** Pigeon calls arrive on the main thread; files and Room are moved off it. */
class ComposeApiImpl(private val context: Context, private val media: Media, private val audio: Audio, private val scheduler: Scheduler) : ComposeApi {
    private val io = Dispatchers.IO

    private fun limitsOf(subId: Long): MmsLimits =
        MmsSender.limits(Graph.sims, if (subId >= 0) subId.toInt() else Graph.sims.defaultSubId() ?: -1)

    private fun tooBig(limits: MmsLimits) = listOf(sizeWords(limits.maxBytes))

    override suspend fun limits(subId: Long): ComposeLimits = run {
        limitsOf(subId).let { ComposeLimits(it.maxBytes.toLong(), it.allowed) }
    }

    /**
     * Only for what the user is doing right now. A contact they pick themselves may be read when Android allows it, and
     * that does not take back a no to showing names ([Consent]); a yes in Android's dialog does.
     */
    private suspend fun allow(permission: String): Boolean {
        if (context.checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED) return true
        return Graph.prompts?.ask(permission) == Prompts.Outcome.GRANTED
    }

    /** Holding or tapping the microphone is itself a yes, where the SMS role granted it unasked. */
    private suspend fun microphone() =
        allow(Manifest.permission.RECORD_AUDIO).also { if (it) Consent.set(context, Manifest.permission.RECORD_AUDIO, declined = false) }

    private suspend fun prepare(uris: List<Uri>, subId: Long, card: Boolean = false): ComposePick = withContext(io) {
        val limits = limitsOf(subId)
        val size = Graph.settings.string("mms.pictureSize")
        media.clean()
        val files = uris.take(10).mapNotNull {
            if (card) media.prepareCard(it, limits) else media.prepare(it, limits, size)
        }
        if (files.size < uris.size) ComposePick(files, "E-43", tooBig(limits)) else ComposePick(files)
    }

    override suspend fun pick(source: ComposeSource, subId: Long): ComposePick {
        val prompts = Graph.prompts ?: return ComposePick(emptyList())
        return try {
            if (source == ComposeSource.CAMERA) {
                val out = withContext(io) { media.target("photo.jpg") }
                val uri = media.uri(out)
                val capture = Intent(MediaStore.ACTION_IMAGE_CAPTURE).putExtra(MediaStore.EXTRA_OUTPUT, uri)
                    .addFlags(Intent.FLAG_GRANT_WRITE_URI_PERMISSION or Intent.FLAG_GRANT_READ_URI_PERMISSION)
                capture.clipData = ClipData.newRawUri(null, uri)
                val done = prompts.result(capture) != null && out.length() > 0
                if (done) prepare(listOf(uri), subId) else ComposePick(emptyList())
            } else {
                val data = prompts.result(media.picker(source.name.lowercase())) ?: return ComposePick(emptyList())
                val clip = data.clipData
                val uris = if (clip != null) (0 until clip.itemCount).map { clip.getItemAt(it).uri } else listOfNotNull(data.data)
                prepare(uris, subId)
            }
        } catch (e: ActivityNotFoundException) {
            ComposePick(emptyList(), "E-56")
        }
    }

    override suspend fun pickContact(): ComposeContact? {
        val prompts = Graph.prompts ?: return null
        val failed = ComposeContact("", "", emptyList(), "E-56")
        if (!allow(Manifest.permission.READ_CONTACTS)) return failed
        val picked = try {
            prompts.result(media.contactPicker())?.data ?: return null
        } catch (e: ActivityNotFoundException) {
            return failed
        }
        return withContext(io) { media.contact(picked, Graph.contacts.keyOf) } ?: failed
    }

    override suspend fun contactCard(uri: String, subId: Long): ComposePick = prepare(listOf(Uri.parse(uri)), subId, card = true)

    override suspend fun takeShared(subId: Long): ComposePick = run {
        val uris = Shared.uris
        Shared.uris = emptyList()
        if (uris.isEmpty()) ComposePick(emptyList()) else prepare(uris, subId)
    }

    override suspend fun send(clientId: String, chatId: Long, text: String, paths: List<String>, subId: Long): ComposeResult {
            val limits = limitsOf(subId)
            if (!limits.allowed) return ComposeResult(false, "E-40")
            val parts = withContext(io) {
                val files = paths.map(::File)
                if (files.all { it.isFile }) media.parts(files, text.toByteArray().size, limits) else null
            } ?: return ComposeResult(false, "E-43", tooBig(limits))
            val r = Graph.sender.sendMms(clientId, chatId, text, parts, subId)
            return ComposeResult(r.ok, r.errorId, r.args, r.id)
        }

    override suspend fun takeBack(messageId: Long): List<ComposeFile> = copyForForward(messageId)

    override suspend fun copyForForward(messageId: Long): List<ComposeFile> {
        return withContext(io) {
            media.partIds(messageId).mapNotNull { id ->
                media.attachment(messageId, id)?.let { (file, mime) -> media.file(file, mime) }
            }
        }
    }

    override suspend fun startRecording(subId: Long): Boolean {
        if (!microphone()) return false
        val max = limitsOf(subId).maxBytes - OVERHEAD
        return audio.start(withContext(io) { media.target("voice.amr") }, max)
    }

    override suspend fun stopRecording(keep: Boolean): ComposeFile? = run {
        audio.stopRecording(keep)?.let { media.file(it, "audio/amr") }
    }

    override suspend fun play(path: String): ComposePlayer = audio.play(path)

    override suspend fun player(): ComposePlayer = audio.state()

    override fun stopPlaying() = audio.stopPlaying()

    override fun dictationKind(): ComposeDictation = audio.dictationKind()

    override suspend fun dictate(): String? = run {
        if (microphone()) audio.dictate() else null
    }

    override fun stopDictation() = audio.stopDictation()

    override suspend fun attachment(messageId: Long, partId: Long): String? = run {
        withContext(io) { media.attachment(messageId, partId)?.first?.path }
    }

    override suspend fun videoFrame(messageId: Long, partId: Long, maxPx: Long): String? = run {
        withContext(io) { media.videoFrame(messageId, partId, maxPx.coerceIn(16, 2048).toInt()) }
    }

    private suspend fun withCopy(messageId: Long, partId: Long, use: suspend (File, String) -> Boolean): ComposeResult {
        val copy = withContext(io) { media.attachment(messageId, partId) } ?: return ComposeResult(false, "E-46")
        val ok = try {
            use(copy.first, copy.second)
        } catch (e: ActivityNotFoundException) {
            false
        }
        return if (ok) ComposeResult(true) else ComposeResult(false, "E-46")
    }

    private fun start(intent: Intent): Boolean {
        context.startActivity(intent)
        return true
    }

    override suspend fun open(messageId: Long, partId: Long): ComposeResult = run {
        withCopy(messageId, partId) { file, mime -> start(media.view(file, mime)) }
    }

    override suspend fun share(messageId: Long, partId: Long): ComposeResult = run {
        withCopy(messageId, partId) { file, mime -> start(media.share(file, mime)) }
    }

    override suspend fun save(messageId: Long, partId: Long): ComposeResult = run {
        withCopy(messageId, partId) { file, mime -> withContext(io) { media.save(file, mime) } }
    }

    override fun shareText(text: String) {
        start(media.shareText(text))
    }

    override fun addContact(number: String) {
        runCatching { start(media.addContact(number)) }
    }

    private fun answer(r: com.grs.sms.channel.Result) = ComposeResult(r.ok, r.errorId, r.args, r.id)

    override suspend fun schedule(id: Long, chatId: Long, text: String, atMs: Long, subId: Long): ComposeResult = answer(scheduler.schedule(id, chatId, text, atMs, subId.toInt()))

    override suspend fun scheduled(chatId: Long): List<ComposeScheduled> = run {
        val rows = scheduler.list(chatId)
        withContext(io) {
            val slots = Graph.slots()
            rows.map { row ->
                val chat = Graph.db.chats().byId(row.chatId)
                ComposeScheduled(
                    row.id, row.chatId, chat?.senderKey?.let(::colorSeed), chat?.contactName ?: chat?.address.orEmpty(), row.text, row.atMs, row.subId.toLong(),
                    slots[row.subId]?.toLong(), row.error.takeIf { it > 0 }?.let { "E-%02d".format(it) }, row.state == ScheduledState.MISSED,
                )
            }
        }
    }

    override suspend fun deleteScheduled(id: Long): ComposeResult = answer(scheduler.delete(id))

    override suspend fun restoreScheduled(id: Long): ComposeResult = answer(scheduler.restore(id))

    override suspend fun sendScheduledNow(id: Long): ComposeResult = answer(scheduler.sendNow(id))
}
