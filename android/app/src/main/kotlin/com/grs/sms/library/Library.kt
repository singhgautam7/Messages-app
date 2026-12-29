package com.grs.sms.library

import android.Manifest
import android.content.Context
import android.provider.ContactsContract.CommonDataKinds.Phone
import androidx.room.withTransaction
import com.grs.sms.Category
import com.grs.sms.channel.Analytics
import com.grs.sms.channel.BinPage
import com.grs.sms.channel.BinRow
import com.grs.sms.channel.Chip
import com.grs.sms.channel.ChipTotal
import com.grs.sms.channel.ContactHit
import com.grs.sms.channel.DayCount
import com.grs.sms.channel.LibraryCounts
import com.grs.sms.channel.Result
import com.grs.sms.channel.ScamReason
import com.grs.sms.channel.SearchQuery
import com.grs.sms.channel.SenderEntry
import com.grs.sms.channel.SenderKind
import com.grs.sms.channel.colorSeed
import com.grs.sms.channel.failed
import com.grs.sms.compose.ScheduledState
import com.grs.sms.data.ANY_SUB
import com.grs.sms.data.BucketCount
import com.grs.sms.data.ChatEntity
import com.grs.sms.data.Contacts
import com.grs.sms.data.Db
import com.grs.sms.data.Index
import com.grs.sms.data.MessageEntity
import com.grs.sms.data.Place
import com.grs.sms.data.SenderRuleEntity
import com.grs.sms.data.SenderType
import com.grs.sms.data.SyncStateEntity
import com.grs.sms.data.UserStateEntity
import com.grs.sms.delivery.CardState
import com.grs.sms.delivery.ParcelStatus
import com.grs.sms.sorting.Senders
import com.grs.sms.store.SmsStore
import com.grs.sms.store.StoreError
import com.grs.sms.store.Stored
import com.grs.sms.system.Consent
import com.grs.sms.system.Due
import com.grs.sms.system.Moment
import java.io.File
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.atomic.AtomicLong
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock

/**
 * Delete and the recycle bin, block, move, the lists, search and clean-up.
 * Every delete writes Android's store first and the index second, and with the bin on keeps a whole copy before either.
 */
class Library(
    private val context: Context,
    private val db: Db,
    private val index: Index,
    private val store: SmsStore,
    private val contacts: Contacts,
    private val setting: (String) -> Int,
    private val flag: (String) -> Boolean,
    /** After messages were deleted, restored or moved: derive again and tell the UI. */
    private val changed: suspend () -> Unit = {},
    private val scope: CoroutineScope = CoroutineScope(Dispatchers.IO),
    private val now: () -> Long = System::currentTimeMillis,
    /** subId to SIM slot, as [com.grs.sms.Graph.slots]. */
    private val slots: () -> Map<Int, Int> = { emptyMap() },
) : Due {
    private val messages = db.messages()
    private val chats = db.chats()
    private val state = db.state()
    private val dao = db.library()
    private val binStore = BinStore(context)
    private val restoring = Mutex()
    /** Batches [deleteForUndo] kept with the bin off, as keys. On disk, so they are forgotten after a restart too. */
    private val notes by lazy { context.getSharedPreferences("library_undo", Context.MODE_PRIVATE) }

    /** What the last actions changed, for Undo. Kept as long as the process, far longer than a snackbar. */
    private val undo = ConcurrentHashMap<Long, suspend () -> Unit>()
    private val tokens = AtomicLong(1)

    private fun token(block: suspend () -> Unit): Long = tokens.getAndIncrement().also {
        undo[it] = block
        undo.remove(it - 20)
    }

    private fun dir(binId: Long) = File(context.filesDir, "bin/$binId")

    // ── delete and restore ──

    fun otherMessages(chatIds: List<Long>, category: Int): Long =
        if (category == Category.ALL) 0 else chatIds.chunked(500).sumOf { messages.countOutside(it, category) }.toLong()

    suspend fun deleteChats(chatIds: List<Long>, category: Int) = deleteMessages(chatIds.chunked(500).flatMap { messages.idsOf(it, category) })

    suspend fun deleteMessages(ids: List<Long>): Result = delete(ids, setting(BIN_DAYS) != 0, now())

    /** Always into the bin, under [batch], a time in ms. With the bin off it is forgotten [UNDO_MS] after that. */
    suspend fun deleteForUndo(ids: List<Long>, batch: Long): Result {
        if (setting(BIN_DAYS) == 0) notes.edit().putBoolean("$batch", true).commit()
        return delete(ids, true, batch)
    }

    /** [batch] is never reused, also after a restart. */
    private suspend fun delete(ids: List<Long>, keep: Boolean, batch: Long): Result {
        if (!store.hasRole()) return failed(StoreError.NO_ROLE)
        val rows = ids.chunked(500).flatMap(messages::byIds)
        var error: StoreError? = null
        for (chunk in rows.chunked(200)) {
            for ((kind, list) in chunk.groupBy { it.kind }) {
                val kept = if (keep) copy(list, batch) ?: return done(batch, keep, StoreError.FAILED) else emptyList()
                val saved = store.delete(kind, list.map { it.providerId })
                if (saved is Stored.Failed) {
                    // Still in the store, so not in the bin.
                    forget(kept)
                    error = saved.error
                } else {
                    index.remove(list.map { it.id })
                }
            }
            if (error != null) break
        }
        // A chat with nothing left takes its texts for later with it.
        val parkAs = if (keep) ScheduledState.PARKED else ScheduledState.DELETED
        rows.map { it.chatId }.distinct().chunked(500).forEach { db.scheduled().park(it, parkAs) }
        return done(batch, keep, error)
    }

    private suspend fun done(batch: Long, keep: Boolean, error: StoreError?): Result {
        changed()
        if (error != null) return failed(error)
        return Result(true, id = batch.takeIf { keep })
    }

    /** Into the bin before anything is deleted. Null when a message or a file can't be read, and then nothing is kept. */
    private suspend fun copy(list: List<MessageEntity>, batch: Long): List<Long>? {
        val ids = ArrayList<Long>()
        try {
            val owners = list.map { it.chatId }.distinct().mapNotNull(chats::byId).associateBy { it.id }
            for (m in list) {
                val chat = owners[m.chatId] ?: continue
                val item = BinEntity(
                    batch = batch, kind = m.kind, row = "", senderKey = chat.senderKey, title = chat.contactName ?: chat.address,
                    type = chat.type, photoUri = chat.photoUri, isContact = chat.type != SenderType.GROUP && chat.contactName != null,
                    preview = Index.preview(messages.body(m.id).orEmpty()), isOtp = m.isOtp || m.category == Category.OTP.id,
                    dateMs = m.dateMs, deletedAt = now(),
                )
                val id = dao.insert(item)
                ids += id
                val row = binStore.read(m.kind, m.providerId, dir(id))
                // Already gone from the store: there is nothing to keep.
                if (row == null) {
                    forget(listOf(id))
                    ids -= id
                } else {
                    dao.update(item.copy(id = id, row = row.toString()))
                }
            }
            return ids
        } catch (e: Exception) {
            forget(ids)
            return null
        }
    }

    private fun forget(binIds: List<Long>) {
        binIds.chunked(500).forEach(dao::delete)
        binIds.forEach { dir(it).deleteRecursively() }
    }

    suspend fun undoDelete(batch: Long) = restore(dao.batch(batch))

    /** Back into Android's store, then the index, and only then out of the bin. */
    suspend fun restore(binIds: List<Long>): Result = restoring.withLock { restoreOnce(binIds) }

    /** As [undoDelete]. The index ids of the restored messages, or null when it failed. */
    suspend fun undoForNotification(batch: Long): List<Long>? = restoring.withLock {
        val restored = ArrayList<Long>()
        restored.takeIf { restoreOnce(dao.batch(batch), restored).ok }
    }

    /** Under [restoring], so two calls for the same items write one copy. */
    private suspend fun restoreOnce(binIds: List<Long>, restored: MutableList<Long> = ArrayList()): Result {
        if (!store.hasRole()) return failed(StoreError.NO_ROLE)
        var error: StoreError? = null
        for (item in binIds.chunked(500).flatMap(dao::byIds)) {
            try {
                val id = binStore.write(item.kind, org.json.JSONObject(item.row), dir(item.id))
                // A read that fails here is put right by the next sync.
                store.rows(item.kind, listOf(id)).orNull()?.let { rows ->
                    val added = index.add(rows)
                    restored += added
                    val chatIds = added.mapNotNull { messages.byId(it)?.chatId }
                    db.scheduled().unpark(chatIds, now())
                }
                forget(listOf(item.id))
            } catch (e: Exception) {
                error = StoreError.FAILED
            }
        }
        changed()
        return error?.let(::failed) ?: Result(true)
    }

    suspend fun binDelete(binIds: List<Long>): Result {
        forget(binIds)
        changed()
        return Result(true)
    }

    suspend fun emptyBin() = binDelete(dao.ids())

    fun binPage(cursor: String?, limit: Int): BinPage {
        val size = limit.coerceIn(1, 100)
        val (date, id) = cursorOf(cursor)
        val items = dao.bin(date, id, size)
        val days = setting(BIN_DAYS)
        val rows = items.map {
            BinRow(
                binId = it.id, title = it.title, kind = SenderKind.ofRaw(it.type) ?: SenderKind.NUMBER,
                colorSeed = colorSeed(it.senderKey), photoUri = it.photoUri, isContact = it.isContact,
                text = if (it.isOtp) "OTP message" else it.preview, otp = it.isOtp, timeMs = it.dateMs,
                daysLeft = if (days == 0) null else (days - (now() - it.deletedAt) / DAY).coerceAtLeast(0),
            )
        }
        return BinPage(rows, items.lastOrNull()?.takeIf { items.size == size }?.let { "${it.deletedAt}:${it.id}" }, dao.count().toLong())
    }

    private fun cursorOf(cursor: String?): Pair<Long, Long> {
        val parts = cursor?.split(':')?.mapNotNull { it.toLongOrNull() }
        return if (parts?.size == 2) parts[0] to parts[1] else Long.MAX_VALUE to Long.MAX_VALUE
    }

    // ── read ──

    suspend fun markAllRead(category: Int): Result {
        val unread = chats.summaries().filter { it.category == category && it.unread > 0 }.map { it.chatId }
            .filter { chats.byId(it)?.place == Place.NORMAL }
        val targets = index.readTargets(unread, category, true)
        for ((kind, rows) in targets.groupBy { it.kind }) {
            val saved = store.setRead(kind, rows.map { it.providerId }, true)
            if (saved is Stored.Failed) return failed(saved.error)
            index.setRead(rows.map { it.id }, true)
        }
        val token = token {
            for ((kind, rows) in targets.groupBy { it.kind }) {
                if (store.setRead(kind, rows.map { it.providerId }, false) is Stored.Ok) index.setRead(rows.map { it.id }, false)
            }
        }
        return Result(true, id = token, args = listOf("${unread.size}"))
    }

    suspend fun undoMarkRead(token: Long) = runUndo(token)

    private suspend fun runUndo(token: Long): Result {
        undo.remove(token)?.invoke()
        return Result(true)
    }

    // ── block, not a scam ──

    suspend fun setBlocked(chatIds: List<Long>, blocked: Boolean): Result {
        index.setBlocked(chatIds.mapNotNull { chats.byId(it)?.senderKey }, blocked)
        changed()
        return Result(true)
    }

    /** By its key: a blocked number out of a backup may have no chat. */
    suspend fun unblock(senderKey: String): Result {
        index.setBlocked(listOf(senderKey), false)
        changed()
        return Result(true)
    }

    suspend fun blockAddress(address: String): Result {
        if (address.isBlank()) return Result(false)
        return setBlocked(listOf(index.chatFor(listOf(address.trim()))), true)
    }

    /** Also those who have no message yet. */
    fun blockedSenders(): List<SenderEntry> {
        val byKey = chats.all().associateBy { it.senderKey }
        return state.flags().filter { it.blocked }.sortedByDescending { it.changedAt }.map { entry(it.senderKey, byKey[it.senderKey]) }
    }

    suspend fun setNotScam(chatId: Long): Result {
        val chat = chats.byId(chatId) ?: return Result(false)
        db.withTransaction {
            val old = state.flags().firstOrNull { it.senderKey == chat.senderKey }
                ?: com.grs.sms.data.SenderFlagEntity(chat.senderKey, changedAt = 0)
            state.put(old.copy(notScam = true, changedAt = now()))
        }
        resort(messages.idsOf(listOf(chatId), Category.ALL))
        changed()
        return Result(true)
    }

    // ── move to ──

    private suspend fun resort(ids: List<Long>) = ids.chunked(Index.RESORT).forEach { index.resort(it) }

    private fun entry(key: String, chat: ChatEntity?, category: Int? = null, count: Int = 0) = SenderEntry(
        chatId = chat?.id ?: 0,
        senderKey = key,
        title = chat?.contactName ?: chat?.address ?: key,
        kind = chat?.let { SenderKind.ofRaw(it.type) } ?: SenderKind.NUMBER,
        colorSeed = colorSeed(key),
        photoUri = chat?.photoUri,
        isContact = chat != null && chat.type != SenderType.GROUP && chat.contactName != null,
        address = chat?.address ?: key,
        chip = category?.let { Chip.ofRaw(it) },
        count = count.toLong(),
    )

    fun sender(chatId: Long): SenderEntry = chats.byId(chatId).let { entry(it?.senderKey.orEmpty(), it) }

    private suspend fun setRules(rules: Map<String, SenderRuleEntity?>) {
        db.withTransaction { rules.forEach { (key, rule) -> if (rule == null) state.deleteRule(key) else state.put(rule) } }
        val ids = rules.keys.mapNotNull { chats.byKey(it)?.id }
        resort(ids.chunked(500).flatMap { messages.idsOf(it, Category.ALL) })
        changed()
    }

    suspend fun moveChats(chatIds: List<Long>, category: Int): Result {
        val keys = chatIds.mapNotNull { chats.byId(it)?.senderKey }
        val before = state.rules().associateBy { it.senderKey }
        setRules(keys.associateWith { SenderRuleEntity(it, category, now()) })
        return Result(true, id = token { setRules(keys.associateWith { before[it] }) })
    }

    suspend fun moveMessage(messageId: Long, category: Int, always: Boolean): Result {
        val m = messages.byId(messageId) ?: return Result(false)
        val to = Category.of(category)
        val before = state.userStates(listOf(m.fingerprint)).firstOrNull()?.category
        if (!always) {
            setCorrections(listOf(m), to.id)
            return Result(true, id = token { setCorrections(listOfNotNull(messages.byId(messageId)), before) })
        }
        // The rule decides this one too, so an earlier move of it goes.
        if (before != null) setCorrections(listOf(m), null)
        val moved = moveChats(listOf(m.chatId), to.id)
        if (before == null) return moved
        return Result(true, id = token { runUndo(moved.id!!); setCorrections(listOfNotNull(messages.byId(messageId)), before) })
    }

    private suspend fun setCorrections(list: List<MessageEntity>, category: Int?) {
        db.withTransaction {
            for (m in list) {
                val old = state.userStates(listOf(m.fingerprint)).firstOrNull() ?: UserStateEntity(m.fingerprint, changedAt = 0)
                state.put(old.copy(category = category, changedAt = now()))
            }
        }
        resort(list.map { it.id })
        changed()
    }

    suspend fun undoMove(token: Long) = runUndo(token)

    suspend fun undoMoved(messageIds: List<Long>): Result {
        setCorrections(messageIds.chunked(500).flatMap(messages::byIds), null)
        return Result(true)
    }

    fun senderRules(): List<SenderEntry> =
        state.rules().sortedByDescending { it.createdAt }.map { entry(it.senderKey, chats.byKey(it.senderKey), it.category) }

    suspend fun removeSenderRule(senderKey: String): Result {
        setRules(mapOf(senderKey to null))
        return Result(true)
    }

    // ── sort again ──

    fun sortAgain(): Result {
        state.put(SyncStateEntity(SORTED, 0))
        state.put(SyncStateEntity(SORT_AFTER, 0))
        scope.launch { sortStale(Long.MAX_VALUE) }
        return Result(true)
    }

    /** Batch by batch, from where it stopped, until [untilMs]. */
    private suspend fun sortStale(untilMs: Long) {
        var after = state.value(SORT_AFTER) ?: 0
        var any = false
        while (now() < untilMs) {
            val ids = messages.idsAfter(after, Index.RESORT)
            if (ids.isEmpty()) {
                state.put(SyncStateEntity(SORTED, Index.SORT_VERSION.toLong()))
                state.put(SyncStateEntity(SORT_AFTER, 0))
                break
            }
            index.resort(ids)
            any = true
            after = ids.last()
            state.put(SyncStateEntity(SORT_AFTER, after))
        }
        if (any) changed()
    }

    private fun stale(): Boolean {
        val sorted = state.value(SORTED)
        if (sorted == Index.SORT_VERSION.toLong()) return false
        // A new index was sorted by this version.
        if (sorted == null && state.value(SORT_AFTER) == null) {
            state.put(SyncStateEntity(SORTED, Index.SORT_VERSION.toLong()))
            return false
        }
        return true
    }

    // ── clean-up ──

    override suspend fun next(): Moment? {
        if (stale()) return Moment(now())
        val times = ArrayList<Long>()
        if (flag(OTP_DELETE)) messages.oldest(Category.OTP.id)?.let { times += it + DAY }
        setting(OLD_PROMO).takeIf { it > 0 }?.let { days -> messages.oldest(Category.PROMOTIONAL.id)?.let { times += it + days * DAY } }
        setting(OLD_BLOCKED).takeIf { it > 0 }?.let { days -> messages.oldestBlocked()?.let { times += it + days * DAY } }
        setting(BIN_DAYS).takeIf { it > 0 }?.let { days -> dao.oldest()?.let { times += it + days * DAY } }
        notes.all.keys.minOfOrNull { it.toLong() }?.let { times += it + UNDO_MS }
        return times.minOrNull()?.let { Moment(it + 1) }
    }

    override suspend fun run(nowMs: Long) {
        // The receiver that runs this has a few seconds.
        if (stale()) sortStale(now() + 5_000)
        if (flag(OTP_DELETE)) purge { messages.oldIds(Category.OTP.id, nowMs - DAY, BATCH) }
        setting(OLD_PROMO).takeIf { it > 0 }?.let { days -> purge { messages.oldIds(Category.PROMOTIONAL.id, nowMs - days * DAY, BATCH) } }
        setting(OLD_BLOCKED).takeIf { it > 0 }?.let { days -> purge { messages.oldBlockedIds(nowMs - days * DAY, BATCH) } }
        setting(BIN_DAYS).takeIf { it > 0 }?.let { days ->
            val gone = dao.expired(nowMs - days * DAY)
            if (gone.isNotEmpty()) binDelete(gone)
        }
        for (key in notes.all.keys.filter { it.toLong() + UNDO_MS <= nowMs }) {
            // The bin may be on again by now, and then they stay in it.
            if (setting(BIN_DAYS) == 0) binDelete(dao.batch(key.toLong()))
            notes.edit().remove(key).commit()
        }
    }

    // ponytail: one batch per run, the alarm comes back a minute later for the rest.
    private suspend fun purge(ids: () -> List<Long>) {
        val found = ids()
        if (found.isNotEmpty()) deleteMessages(found)
    }

    // ── lists ──

    class Hits(val messages: List<MessageEntity>, val cursor: String?, val total: Long? = null)

    private fun hits(rows: List<MessageEntity>, size: Int, total: Long? = null) =
        Hits(rows, rows.lastOrNull()?.takeIf { rows.size == size }?.let { "${it.dateMs}:${it.id}" }, total)

    fun starred(cursor: String?, limit: Int): Hits {
        val (date, id) = cursorOf(cursor)
        val size = limit.coerceIn(1, 100)
        return hits(messages.starred(date, id, size), size)
    }

    fun moved(cursor: String?, limit: Int): Hits {
        val (date, id) = cursorOf(cursor)
        val size = limit.coerceIn(1, 100)
        return hits(messages.moved(date, id, size), size)
    }

    fun counts() = LibraryCounts(
        drafts = chats.draftCount().toLong(),
        scheduled = db.scheduled().list(0).size.toLong(),
        starred = messages.starredCount().toLong(),
        archived = chats.inPlace(Place.ARCHIVED).toLong(),
        spam = chats.inPlace(Place.BLOCKED).toLong(),
        blocked = state.flags().count { it.blocked }.toLong(),
        bin = dao.count().toLong(),
    )

    // ── search ──

    private val search = Search(db)

    fun search(query: SearchQuery, cursor: String?, limit: Int): Hits {
        val size = limit.coerceIn(1, 100)
        val (date, id) = cursorOf(cursor)
        // The chips name a slot; a message keeps its subscription.
        val q = query.simSlot?.let { slot ->
            query.copy(simSlot = slots().entries.firstOrNull { it.value.toLong() == slot }?.key?.toLong() ?: -1)
        } ?: query
        val rows = search.page(q, date, id, size)
        return hits(rows, size, if (cursor == null) search.count(q) else null)
    }

    fun searchBanks(): List<String> = search.banks()

    fun senders(query: String): List<SenderEntry> {
        val text = query.trim()
        if (text.isEmpty()) return emptyList()
        val like = "%" + text.replace("\\", "\\\\").replace("%", "\\%").replace("_", "\\_") + "%"
        return chats.matching(like, 20).map { entry(it.senderKey, it) }
    }

    fun searchHistory(): List<String> = dao.searches()

    fun addSearch(query: String) {
        val text = query.trim()
        if (text.isEmpty()) return
        dao.put(SearchEntity(text, now()))
        dao.trimSearches(20)
    }

    fun removeSearch(query: String?) = if (query == null) dao.clearSearches() else dao.removeSearch(query)

    /** By name, one row for a number. */
    fun phoneBook(): List<ContactHit> {
        if (!Consent.allowed(context, Manifest.permission.READ_CONTACTS)) return emptyList()
        return runCatching {
            context.contentResolver.query(
                Phone.CONTENT_URI, arrayOf(Phone.NUMBER, Phone.DISPLAY_NAME, Phone.PHOTO_THUMBNAIL_URI, Phone.STARRED), null, null, null,
            )?.use { c ->
                buildList {
                    while (c.moveToNext()) {
                        val number = c.getString(0) ?: continue
                        add(ContactHit(c.getString(1) ?: continue, number, c.getString(2), c.getInt(3) != 0, colorSeed(contacts.keyOf(number))))
                    }
                }
            }.orEmpty().sortedBy { it.name.lowercase() }.distinctBy { contacts.keyOf(it.number) }
        }.getOrDefault(emptyList())
    }

    // ponytail: the phone book is read and filtered here. Use Phone.CONTENT_FILTER_URI if one is ever too big.
    fun searchContacts(query: String): List<ContactHit> {
        val text = query.trim()
        val digits = text.filter(Char::isDigit)
        return phoneBook().filter {
            it.name.contains(text, ignoreCase = true) || digits.length >= 3 && it.number.filter(Char::isDigit).contains(digits)
        }.take(30)
    }

    // ── why it looks like a scam ──

    fun scamReasons(messageId: Long): List<ScamReason> {
        val m = messages.byId(messageId) ?: return emptyList()
        val chat = chats.byId(m.chatId) ?: return emptyList()
        val body = messages.body(m.id).orEmpty()
        return buildList {
            add(ScamReason(if (Senders.type(chat.address) == Senders.Type.NUMBER) "number" else "sender"))
            if (LINK.containsMatchIn(body)) add(ScamReason("link"))
            quotes(PRESSURE, body)?.let { add(ScamReason("pressure", it)) }
            quotes(SECRET, body)?.let { add(ScamReason("secret", it)) }
        }
    }

    private fun quotes(words: Regex, body: String): String? =
        words.findAll(body).map { it.value.lowercase() }.distinct().take(2).toList()
            .takeIf { it.isNotEmpty() }?.joinToString(", ") { "\"$it\"" }

    // ── analytics ──

    fun analytics(fromMs: Long, bucket: String, previousFromMs: Long, previousToMs: Long, chip: Chip?, simSlot: Int?): Analytics {
        val format = if (bucket == "month") "%Y-%m" else "%Y-%m-%d"
        val all = Category.entries.map { it.id }
        // A chip's raw value is its category's id, All is none of them.
        val cats = if (chip == null || chip == Chip.ALL) all else listOf(chip.raw)
        // A message keeps its subscription, the filter names a slot. A slot with no SIM matches nothing.
        val sub = simSlot?.let { slot -> slots().entries.firstOrNull { it.value == slot }?.key ?: -2 } ?: ANY_SUB
        val totals = messages.totals(fromMs, cats, sub)
        val hours = LongArray(24)
        val weekdays = LongArray(7)
        for (h in messages.perHour(fromMs, cats, sub)) {
            hours[h.hour] += h.count.toLong()
            weekdays[(h.day + 6) % 7] += h.count.toLong() // Monday first.
        }
        val (parcels, late) = parcelsSince(fromMs)
        return Analytics(
            days = messages.perBucket(fromMs, format, cats, sub).let { if (bucket == "week") weeks(it) else it }
                .map { DayCount(it.startMs, it.count.toLong()) },
            // Every category, so that another can be picked.
            chips = messages.perCategory(fromMs, all, sub).sortedByDescending { it.total }
                .mapNotNull { row -> Chip.ofRaw(row.category)?.let { ChipTotal(it, row.total.toLong()) } },
            codes = totals.codes.toLong(),
            parcels = parcels,
            late = late,
            top = messages.topChats(fromMs, cats, sub, 5)
                .mapNotNull { t -> chats.byId(t.chatId)?.let { entry(it.senderKey, it, count = t.count) } },
            received = totals.received.toLong(),
            previous = if (messages.reaches(previousFromMs, all)) {
                messages.receivedBetween(previousFromMs, previousToMs, cats, sub).toLong()
            } else {
                null
            },
            sent = totals.sent.toLong(),
            unread = totals.unread.toLong(),
            scams = totals.scams.toLong(),
            media = totals.media.toLong(),
            hours = hours.toList(),
            weekdays = weekdays.toList(),
        )
    }

    /** [days] by their Monday. SQLite's own week numbers start again on 1 January. */
    private fun weeks(days: List<BucketCount>): List<BucketCount> = days.groupBy {
        java.time.Instant.ofEpochMilli(it.startMs).atZone(java.time.ZoneId.systemDefault()).toLocalDate().with(java.time.DayOfWeek.MONDAY)
    }.values.map { week -> BucketCount(week.first().startMs, week.sumOf { it.count }) }

    /**
     * Parcels that arrived since [fromMs], and late ones: those of them that came after their expected date, and every
     * one still on its way past it.
     */
    private fun parcelsSince(fromMs: Long): Pair<Long, Long> {
        val zone = java.time.ZoneId.systemDefault()
        fun day(ms: Long) = java.time.Instant.ofEpochMilli(ms).atZone(zone).toLocalDate().toEpochDay()
        val today = day(now())
        var received = 0L
        var late = 0L
        for (p in db.parcels().all()) {
            // Steps are `status:atMs:ids`, joined by `|`.
            val arrived = p.steps.split('|').firstOrNull { it.startsWith("${ParcelStatus.DELIVERED.id}:") }?.split(':')?.get(1)?.toLong()
                ?: p.statusMs.takeIf { p.status == ParcelStatus.DELIVERED.id } // Marked by the user.
            val expected = p.expectedDay
            if (arrived != null) {
                if (arrived < fromMs) continue
                received++
                if (expected != null && day(arrived) > expected) late++
            } else if (expected != null && expected < today && !p.returnPickup && p.state in ON_THE_WAY && p.status !in GOING_BACK) {
                late++
            }
        }
        return received to late
    }

    companion object {
        const val DAY = 24 * 60 * 60 * 1000L
        const val BATCH = 500
        const val UNDO_MS = 60_000L
        const val BIN_DAYS = "cleanup.binDays"
        const val OLD_PROMO = "cleanup.oldPromo"
        const val OLD_BLOCKED = "cleanup.oldBlocked"
        const val OTP_DELETE = "otp.autoDelete"
        private val GOING_BACK = setOf(ParcelStatus.CANCELLED.id, ParcelStatus.RETURNING.id, ParcelStatus.RETURNED.id)
        private val ON_THE_WAY = setOf(CardState.OPEN.ordinal, CardState.ASKING.ordinal)
        private const val SORTED = "library.sorted"
        private const val SORT_AFTER = "library.sort_after"

        private val LINK = Regex("(?i)\\bhttps?://|\\bwww\\.|\\b[a-z0-9-]+\\.(?:com|in|net|org|co|info|xyz|top|link|ly|me)\\b")
        private val PRESSURE = Regex(
            "(?i)\\b(?:urgent(?:ly)?|immediately|today|tonight|within \\d+ \\w+|expire[sd]?|blocked|suspended|disconnect(?:ed|ion)?|" +
                "last chance|failed|reschedule|verify|reactivate|click|won|prize|claim)\\b",
        )
        private val SECRET = Regex("(?i)\\b(?:otp|cvv|pin|password|aadhaar|pan|kyc)\\b")
    }
}
