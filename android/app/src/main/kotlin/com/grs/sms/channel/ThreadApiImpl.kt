package com.grs.sms.channel

import android.content.Context
import android.graphics.Bitmap
import android.graphics.ImageDecoder
import android.net.Uri
import com.grs.sms.data.Contacts
import com.grs.sms.data.Db
import com.grs.sms.data.Index
import com.grs.sms.data.Kind
import com.grs.sms.data.MessageEntity
import com.grs.sms.data.MmsState
import com.grs.sms.data.Place
import com.grs.sms.data.SendState
import com.grs.sms.data.SenderType
import com.grs.sms.library.Library
import com.grs.sms.library.LibraryFeature
import com.grs.sms.notify.MoneyLine
import com.grs.sms.notify.moneyLine
import com.grs.sms.sorting.Otp
import com.grs.sms.store.SmsStore
import java.io.File
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

class ThreadApiImpl(
    private val context: Context,
    private val db: Db,
    private val index: Index,
    private val store: SmsStore,
    private val contacts: Contacts,
    private val simChoice: suspend (Long) -> SimChoice,
    private val download: suspend (Long) -> Result,
    /** subId to slot, 1 and 2. */
    private val slots: () -> Map<Int, Int>,
    private val codeOf: (String) -> String? = Otp::code,
    private val io: CoroutineDispatcher = Dispatchers.IO,
    private val library: () -> Library = { LibraryFeature.library },
    private val money: (String, String, Long) -> MoneyLine? = ::moneyLine,
) : ThreadApi {
    private val messages = db.messages()
    private val keyOf = contacts.keyOf

    override suspend fun info(chatId: Long): ChatInfo? = withContext(io) {
        val chat = db.chats().byId(chatId) ?: return@withContext null
        val group = chat.type == SenderType.GROUP
        val names = if (group) contacts.find(chat.address.lines()) else emptyMap()
        ChatInfo(
            chatId = chat.id,
            title = chat.contactName ?: chat.address,
            address = chat.address,
            kind = SenderKind.ofRaw(chat.type) ?: SenderKind.NUMBER,
            colorSeed = colorSeed(chat.senderKey),
            photoUri = chat.photoUri,
            isContact = !group && chat.contactName != null,
            members = if (group) chat.address.lines().map { names[keyOf(it)]?.name ?: it } else emptyList(),
            canReply = chat.type != SenderType.LETTERS,
            pinned = chat.pinned,
            archived = chat.place == Place.ARCHIVED,
            mutedUntilMs = chat.mutedUntil,
            blocked = chat.place == Place.BLOCKED,
            draft = chat.draft,
            draftMs = chat.draftAt,
            sim = simChoice(chatId),
        )
    }

    override suspend fun chatFor(addresses: List<String>): Long = withContext(io) { index.chatFor(addresses) }

    override suspend fun page(chatId: Long, around: Long?, cursor: String?, limit: Long): ThreadPage = withContext(io) {
        val size = limit.coerceIn(1, 100).toInt()
        val anchor = around?.let { messages.byId(it) }?.takeIf { it.chatId == chatId }
        val parts = cursor?.split(':').orEmpty()
        val date = parts.getOrNull(1)?.toLongOrNull()
        val id = parts.getOrNull(2)?.toLongOrNull()
        val way = parts.getOrNull(0)?.takeIf { parts.size == 3 && date != null && id != null && (it == "o" || it == "n") }

        // Newest first. One row more than asked tells whether there is another page.
        val newer: List<MessageEntity>
        val older: List<MessageEntity>
        val moreNewer: Boolean
        val moreOlder: Boolean
        when {
            anchor != null -> {
                val after = size / 2
                val before = size - after
                val up = messages.newer(chatId, anchor.dateMs, anchor.id, after + 1)
                // From the anchor itself: one id above it.
                val down = messages.older(chatId, anchor.dateMs, anchor.id + 1, before + 1)
                newer = up.take(after).asReversed()
                older = down.take(before)
                moreNewer = up.size > after
                moreOlder = down.size > before
            }
            way == "n" -> {
                val up = messages.newer(chatId, date!!, id!!, size + 1)
                newer = up.take(size).asReversed()
                older = emptyList()
                moreNewer = up.size > size
                // The page this cursor came from.
                moreOlder = true
            }
            else -> {
                val down = messages.older(chatId, date?.takeIf { way != null } ?: Long.MAX_VALUE, id?.takeIf { way != null } ?: Long.MAX_VALUE, size + 1)
                newer = emptyList()
                older = down.take(size)
                moreNewer = way != null
                moreOlder = down.size > size
            }
        }
        val all = newer + older
        ThreadPage(
            rows(all, db.chats().byId(chatId)?.type == SenderType.GROUP),
            olderCursor = all.lastOrNull()?.takeIf { moreOlder }?.let { "o:${it.dateMs}:${it.id}" },
            newerCursor = all.firstOrNull()?.takeIf { moreNewer }?.let { "n:${it.dateMs}:${it.id}" },
        )
    }

    override suspend fun rows(messageIds: List<Long>): List<MessageRow> = withContext(io) {
        val found = messageIds.chunked(500).flatMap(messages::byIds)
        val group = found.firstOrNull()?.let { db.chats().byId(it.chatId)?.type == SenderType.GROUP } == true
        rows(found, group)
    }

    internal fun rows(list: List<MessageEntity>, group: Boolean): List<MessageRow> {
        val bodies = list.map { it.id }.chunked(500).flatMap(messages::bodies).associate { it.id to it.body }
        val names = if (group) contacts.find(list.mapNotNull { it.author }) else emptyMap()
        val sims = slots()
        return list.map { m ->
            val body = bodies[m.id].orEmpty()
            val files = if (m.kind == Kind.MMS) store.parts(m.providerId).orNull().orEmpty() else emptyList()
            MessageRow(
                id = m.id,
                incoming = m.incoming,
                text = body,
                timeMs = m.dateMs,
                sentMs = m.sentMs,
                chip = Chip.ofRaw(m.category) ?: Chip.OTHERS,
                state = MessageState.ofRaw(m.state) ?: MessageState.RECEIVED,
                errorId = errorId(m.error),
                simSlot = sims[m.subId]?.toLong()?.takeIf { sims.size > 1 },
                senderName = m.author?.takeIf { group }?.let { names[keyOf(it)]?.name ?: it },
                starred = m.starred,
                scam = m.scam,
                otpCode = if (m.isOtp) codeOf(body) else null,
                mms = m.kind == Kind.MMS,
                picture = if (m.mmsState == MmsState.READY) PictureState.NONE else PictureState.ofRaw(m.mmsState) ?: PictureState.NONE,
                pictureBytes = m.mmsBytes.takeIf { it > 0 },
                expiresMs = m.mmsExpires.takeIf { it > 0 },
                attachments = files.map { Attachment(it.partId, it.mime, it.name, it.bytes) },
                sendAtMs = m.sendAt.takeIf { m.state == SendState.QUEUED && it > 0 },
                rule = m.rule.toLong().takeIf { m.incoming },
                otpFor = if (m.isOtp) otpFor(m, body) else null,
            )
        }
    }

    /** What a code pays for, as its notification says it. */
    private fun otpFor(m: MessageEntity, body: String): String? {
        val address = db.chats().byId(m.chatId)?.address ?: return null
        val line = runCatching { money(address, body, m.dateMs) }.getOrNull() ?: return null
        return line.party?.let { "${line.amount} at $it" }
    }

    override suspend fun saveDraft(chatId: Long, text: String) = withContext(io) { index.saveDraft(chatId, text) }

    override suspend fun setStarred(messageIds: List<Long>, starred: Boolean): Result = withContext(io) {
        index.setStarred(messageIds, starred)
        Result(true)
    }

    /** Null for anything that isn't a picture we can read. */
    override suspend fun thumbnail(messageId: Long, partId: Long, maxPx: Long): String? = withContext(io) {
        val message = messages.byId(messageId)?.takeIf { it.kind == Kind.MMS } ?: return@withContext null
        if (store.parts(message.providerId).orNull()?.any { it.partId == partId } != true) return@withContext null
        val max = maxPx.coerceIn(16, 4096).toInt()
        val dir = File(context.cacheDir, "thumbs")
        // By fingerprint, as Android uses part ids again.
        val file = File(dir, "${message.fingerprint}_${partId}_$max.webp")
        if (file.exists()) return@withContext file.path
        try {
            val source = ImageDecoder.createSource(context.contentResolver, Uri.parse("content://mms/part/$partId"))
            val bitmap = ImageDecoder.decodeBitmap(source) { decoder, header, _ ->
                val width = header.size.width
                val height = header.size.height
                // A few bytes can claim an enormous picture.
                require(width > 0 && height > 0 && width.toLong() * height <= MAX_PIXELS)
                decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
                val scale = max.toDouble() / maxOf(width, height)
                if (scale < 1) decoder.setTargetSize((width * scale).toInt().coerceAtLeast(1), (height * scale).toInt().coerceAtLeast(1))
            }
            dir.mkdirs()
            val temp = File.createTempFile("thumb", null, dir)
            @Suppress("DEPRECATION") // WEBP_LOSSY needs Android 11.
            temp.outputStream().use { bitmap.compress(Bitmap.CompressFormat.WEBP, 85, it) }
            bitmap.recycle()
            if (temp.renameTo(file)) file.path else null
        } catch (e: Exception) {
            null
        } catch (e: OutOfMemoryError) {
            null
        }
    }

    override suspend fun download(messageId: Long): Result = download.invoke(messageId)

    override suspend fun deleteMessages(messageIds: List<Long>) = withContext(io) { library().deleteMessages(messageIds) }

    override suspend fun moveMessage(messageId: Long, to: Chip, always: Boolean) = withContext(io) { library().moveMessage(messageId, to.raw, always) }

    override suspend fun scamReasons(messageId: Long) = withContext(io) { library().scamReasons(messageId) }

    override suspend fun contacts() = withContext(io) { library().phoneBook() }

    override suspend fun contactPhoto(uri: String, large: Boolean) = withContext(io) { contacts.photo(uri, large) }

    override suspend fun searchContacts(query: String) = withContext(io) { library().searchContacts(query) }

    override suspend fun starred(cursor: String?, limit: Long) = withContext(io) { found(library().starred(cursor, limit.toInt())) }

    override suspend fun moved(cursor: String?, limit: Long) = withContext(io) { found(library().moved(cursor, limit.toInt())) }

    override suspend fun undoMoved(messageIds: List<Long>) = withContext(io) { library().undoMoved(messageIds) }

    override suspend fun search(query: SearchQuery, cursor: String?, limit: Long) =
        withContext(io) { found(library().search(query, cursor, limit.toInt())) }

    override suspend fun searchBanks() = withContext(io) { library().searchBanks() }

    private fun found(page: Library.Hits): FoundPage {
        val senders = page.messages.map { it.chatId }.distinct().associateWith { library().sender(it) }
        val rows = page.messages.groupBy { senders.getValue(it.chatId).kind == SenderKind.GROUP }
            .flatMap { (group, list) -> rows(list, group) }.associateBy { it.id }
        return FoundPage(page.messages.map { Found(rows.getValue(it.id), senders.getValue(it.chatId)) }, page.cursor, page.total)
    }

    private companion object {
        const val MAX_PIXELS = 100_000_000L
    }
}
