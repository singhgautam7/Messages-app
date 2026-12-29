package com.grs.sms.channel

import com.grs.sms.data.Db
import com.grs.sms.data.Index
import com.grs.sms.data.ListRow
import com.grs.sms.data.Place
import com.grs.sms.library.Library
import com.grs.sms.library.LibraryFeature
import com.grs.sms.data.SendState
import com.grs.sms.data.SenderType
import com.grs.sms.sorting.Otp
import com.grs.sms.store.SmsStore
import com.grs.sms.store.StoreError
import com.grs.sms.store.Stored
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

class ChatsApiImpl(
    private val db: Db,
    private val index: Index,
    private val store: SmsStore,
    /** subId to slot, 1 and 2. */
    private val slots: () -> Map<Int, Int>,
    /** The code in an OTP message. */
    private val codeOf: (String) -> String? = Otp::code,
    private val io: CoroutineDispatcher = Dispatchers.IO,
    private val now: () -> Long = System::currentTimeMillis,
    /** Checkpoints of a cold start. */
    private val mark: (String) -> Unit = {},
    private val library: () -> Library = { LibraryFeature.library },
) : ChatsApi {
    override suspend fun page(chip: Chip, unreadOnly: Boolean, cursor: String?, limit: Long): ChatPage = withContext(io) {
        mark("start 1, list asked")
        val size = limit.coerceIn(1, 100).toInt()
        val after = parseCursor(cursor)
        val chats = db.chats()
        val pinned = if (after == null) chats.pinned(chip.raw, unreadOnly) else emptyList()
        val rest = chats.page(chip.raw, unreadOnly, after?.first ?: Long.MAX_VALUE, after?.second ?: Long.MAX_VALUE, size)
        // Each draft goes to the one page its time falls in.
        val oldest = rest.lastOrNull()?.takeIf { rest.size == size }?.lastDate ?: Long.MIN_VALUE
        val drafted = chats.drafted(chip.raw, unreadOnly).filter { it.shownAt >= oldest && it.shownAt < (after?.first ?: Long.MAX_VALUE) }
        val listed = pinned + (rest + drafted).sortedByDescending { it.shownAt }
        val sims = slots()
        val later = scheduled(listed)
        ChatPage(
            listed.map { row(it, sims, later) },
            rest.lastOrNull()?.takeIf { rest.size == size }?.let { "${it.lastDate}:${it.chatId}" },
        ).also { mark("start 2, list read") }
    }

    private fun parseCursor(cursor: String?): Pair<Long, Long>? {
        val parts = cursor?.split(':')?.mapNotNull { it.toLongOrNull() } ?: return null
        return if (parts.size == 2) parts[0] to parts[1] else null
    }

    /** One read for the whole page. */
    private fun scheduled(rows: List<ListRow>) = db.scheduled().nextPerChat(rows.map { it.chatId }).associate { it.chatId to it.atMs }

    private fun row(r: ListRow, sims: Map<Int, Int>, later: Map<Long, Long>) = ChatRow(
        chatId = r.chatId,
        title = r.contactName ?: r.address,
        kind = SenderKind.ofRaw(r.type) ?: SenderKind.NUMBER,
        colorSeed = colorSeed(r.senderKey),
        photoUri = r.photoUri,
        isContact = r.type != SenderType.GROUP && r.contactName != null,
        preview = r.preview,
        previewSender = r.author,
        draft = r.draft,
        timeMs = r.shownAt,
        unread = r.unread.toLong(),
        simSlots = if (sims.size < 2) emptyList() else listOfNotNull(sims[r.subId]?.toLong()),
        pinned = r.pinned,
        muted = r.mutedUntil == -1L || r.mutedUntil > now(),
        scam = r.scam,
        errorId = errorId(r.error),
        scheduledMs = later[r.chatId] ?: r.sendAt.takeIf { r.state == SendState.QUEUED && it > 0 },
        otpCode = if (r.isOtp) codeOf(db.messages().body(r.messageId).orEmpty()) else null,
        messageId = r.messageId,
        chip = Chip.ofRaw(r.category),
    )

    override suspend fun counts(): List<ChipCount> = withContext(io) {
        val found = db.chats().counts().associateBy { it.category }
        Chip.entries.map { ChipCount(it, (found[it.raw]?.unread ?: 0).toLong(), (found[it.raw]?.total ?: 0).toLong()) }
    }

    override suspend fun setPinned(chatIds: List<Long>, pinned: Boolean): Result = withContext(io) {
        index.setPinned(chatIds, pinned)
        Result(true)
    }

    override suspend fun setArchived(chatIds: List<Long>, archived: Boolean): Result = withContext(io) {
        index.setArchived(chatIds, archived)
        Result(true)
    }

    override suspend fun setMuted(chatIds: List<Long>, untilMs: Long): Result = withContext(io) {
        index.setMuted(chatIds, untilMs)
        Result(true)
    }

    /** Android's store first: the index never says read when the store doesn't. */
    override suspend fun setRead(chatIds: List<Long>, chip: Chip, read: Boolean): Result = withContext(io) {
        val targets = index.readTargets(chatIds, chip.raw, read)
        for ((kind, rows) in targets.groupBy { it.kind }) {
            val saved = store.setRead(kind, rows.map { it.providerId }, read)
            if (saved is Stored.Failed) return@withContext failed(saved.error)
            index.setRead(rows.map { it.id }, read)
        }
        Result(true)
    }

    override suspend fun otherMessages(chatIds: List<Long>, chip: Chip) = withContext(io) { library().otherMessages(chatIds, chip.raw) }

    override suspend fun deleteChats(chatIds: List<Long>, chip: Chip) = withContext(io) { library().deleteChats(chatIds, chip.raw) }

    override suspend fun undoDelete(batch: Long) = withContext(io) { library().undoDelete(batch) }

    override suspend fun binPage(cursor: String?, limit: Long) = withContext(io) { library().binPage(cursor, limit.toInt()) }

    override suspend fun restore(binIds: List<Long>) = withContext(io) { library().restore(binIds) }

    override suspend fun binDelete(binIds: List<Long>) = withContext(io) { library().binDelete(binIds) }

    override suspend fun emptyBin() = withContext(io) { library().emptyBin() }

    override suspend fun markAllRead(chip: Chip) = withContext(io) { library().markAllRead(chip.raw) }

    override suspend fun undoMarkRead(token: Long) = withContext(io) { library().undoMarkRead(token) }

    override suspend fun setBlocked(chatIds: List<Long>, blocked: Boolean) = withContext(io) { library().setBlocked(chatIds, blocked) }

    override suspend fun blockAddress(address: String) = withContext(io) { library().blockAddress(address) }

    override suspend fun blockedSenders() = withContext(io) { library().blockedSenders() }

    override suspend fun setNotScam(chatId: Long) = withContext(io) { library().setNotScam(chatId) }

    override suspend fun moveChats(chatIds: List<Long>, to: Chip) = withContext(io) { library().moveChats(chatIds, to.raw) }

    override suspend fun undoMove(token: Long) = withContext(io) { library().undoMove(token) }

    override suspend fun senderRules() = withContext(io) { library().senderRules() }

    override suspend fun unblock(senderKey: String) = withContext(io) { library().unblock(senderKey) }

    override suspend fun drafts(): List<ChatRow> = withContext(io) {
        val rows = db.chats().drafts()
        val sims = slots()
        val later = scheduled(rows)
        rows.map { row(it, sims, later).copy(timeMs = it.draftAt) }
    }

    override suspend fun removeSenderRule(senderKey: String) = withContext(io) { library().removeSenderRule(senderKey) }

    override suspend fun sortAgain() = withContext(io) { library().sortAgain() }

    override suspend fun listed(blocked: Boolean, cursor: String?, limit: Long): ChatPage = withContext(io) {
        val size = limit.coerceIn(1, 100).toInt()
        val after = parseCursor(cursor)
        val rows = db.chats().listed(if (blocked) Place.BLOCKED else Place.ARCHIVED, after?.first ?: Long.MAX_VALUE, after?.second ?: Long.MAX_VALUE, size)
        val sims = slots()
        val later = scheduled(rows)
        ChatPage(rows.map { row(it, sims, later) }, rows.lastOrNull()?.takeIf { rows.size == size }?.let { "${it.lastDate}:${it.chatId}" })
    }

    override suspend fun libraryCounts() = withContext(io) { library().counts() }

    override suspend fun analytics(fromMs: Long, bucket: String, previousFromMs: Long, previousToMs: Long, chip: Chip?, simSlot: Long?) =
        withContext(io) { library().analytics(fromMs, bucket, previousFromMs, previousToMs, chip, simSlot?.toInt()) }

    override suspend fun senders(query: String) = withContext(io) { library().senders(query) }

    override suspend fun searchHistory() = withContext(io) { library().searchHistory() }

    override suspend fun addSearch(query: String) = withContext(io) { library().addSearch(query) }

    override suspend fun removeSearch(query: String?) = withContext(io) { library().removeSearch(query) }
}

/** The avatar colour of a sender, the same on every screen. */
internal fun colorSeed(senderKey: String): Long = senderKey.hashCode().toLong()

/** Rows A and E of the study's `07`: role lost, no SMS permission, write failed. */
internal fun failed(error: StoreError) = Result(
    false,
    when (error) {
        StoreError.NO_ROLE -> "E-02"
        StoreError.DENIED -> "E-03"
        StoreError.FAILED -> "E-49"
    },
)

internal fun errorId(error: Int): String? = if (error == 0) null else "E-%02d".format(java.util.Locale.ROOT, error)
