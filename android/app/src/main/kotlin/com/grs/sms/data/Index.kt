package com.grs.sms.data

import android.content.Context
import android.provider.Telephony.Sms
import android.telephony.SubscriptionManager
import androidx.room.withTransaction
import com.grs.sms.Category
import com.grs.sms.notify.Notifier
import com.grs.sms.sorting.Senders
import com.grs.sms.sorting.SortInput
import com.grs.sms.sorting.Sorted
import com.grs.sms.sorting.Sorter
import com.grs.sms.store.StoreRow

/** The ISO country of a SIM, upper case, or empty. */
fun simCountry(context: Context, subId: Int): String = runCatching {
    @Suppress("MissingPermission")
    context.getSystemService(SubscriptionManager::class.java).getActiveSubscriptionInfo(subId)?.countryIso?.uppercase()
}.getOrNull().orEmpty()

/** A message Android's store now says something else about. */
class StoreUpdate(val id: Long, val read: Boolean, val box: Int)

/** What the receiver needs to announce a message that has just arrived, before it is indexed. */
class Arrival(
    val chatId: Long,
    val category: Category,
    val isOtp: Boolean,
    val scam: Boolean,
    val blocked: Boolean,
    val mutedUntil: Long,
    val contactName: String?,
) {
    override fun toString() = "Arrival"
}

/**
 * The only writer of `message`, `message_fts`, `chat_summary` and `chat`.
 * Every function is safe to repeat, is one transaction, and rebuilds the summaries it touched.
 */
class Index(
    private val db: Db,
    private val changes: Changes,
    private val contacts: Contacts,
    private val keepArchived: () -> Boolean,
    /** The SIM's country, see [simCountry]. */
    private val country: (Int) -> String,
    private val sort: (SortInput) -> Sorted = Sorter::sort,
    private val keyOf: (String) -> String = contacts.keyOf,
    private val now: () -> Long = System::currentTimeMillis,
) {
    private val messages = db.messages()
    private val chats = db.chats()
    private val state = db.state()

    private class Tx {
        val summaries = LinkedHashSet<Pair<Long, Int>>()
        /** Read or deleted, see [onGone]. */
        val gone = ArrayList<Long>()
        val threads = LinkedHashMap<Long, LinkedHashSet<Long>>()

        fun touch(chatId: Long, category: Int, messageId: Long) {
            summaries += chatId to Category.ALL
            summaries += chatId to category
            threads.getOrPut(chatId) { LinkedHashSet() } += messageId
        }
    }

    private suspend fun <T> write(block: (Tx) -> T): T {
        val tx = Tx()
        val result = db.withTransaction {
            block(tx).also { tx.summaries.forEach { (chat, category) -> summarise(chat, category) } }
        }
        if (tx.summaries.isNotEmpty()) {
            changes.chats(tx.summaries.map { it.first }.toSet(), tx.summaries.map { it.second }.toSet())
            tx.threads.forEach { (chat, ids) -> changes.thread(chat, ids.toList()) }
        }
        if (tx.gone.isNotEmpty()) onGone(tx.gone)
        return result
    }

    private fun summarise(chatId: Long, category: Int) {
        val all = category == Category.ALL
        val last = if (all) messages.last(chatId) else messages.last(chatId, category)
        if (last == null) return chats.deleteSummary(chatId, category)
        chats.putSummary(
            ChatSummaryEntity(
                chatId, category, last.id, last.dateMs, preview(messages.body(last.id).orEmpty()),
                if (all) messages.unread(chatId) else messages.unread(chatId, category),
            ),
        )
    }

    // ── messages ──

    /**
     * Adds rows of Android's store that aren't indexed yet, and returns every row's id.
     * A row under a known id with other content is a new message: it takes the old one's place when [replace] is set.
     * [checkpoint] is saved in the same transaction. [live] is a message that has just arrived or been sent.
     */
    suspend fun add(
        rows: List<StoreRow>,
        replace: Boolean = true,
        live: Boolean = false,
        checkpoint: Map<String, Long> = emptyMap(),
    ): List<Long> = write { tx ->
        val ids = insert(tx, rows, replace, live)
        checkpoint.forEach { state.put(SyncStateEntity(it.key, it.value)) }
        ids
    }

    suspend fun addReceived(row: StoreRow): Long = add(listOf(row), live = true).single()

    /** A message about to be sent. The same [clientId] gives the first one's id and adds nothing. */
    suspend fun addOutgoing(row: StoreRow, clientId: String, sendAt: Long = 0): Long = write { tx ->
        messages.byClientId(clientId)?.id ?: insert(tx, listOf(row), replace = true, live = true).single().also { id ->
            val message = messages.byId(id)!!
            messages.update(message.copy(state = SendState.QUEUED, clientId = clientId, sendAt = sendAt))
        }
    }

    private class Facts(
        val contacts: Map<String, Contact>,
        val rules: Map<String, Int>,
        val flags: Map<String, SenderFlagEntity>,
        val user: Map<Long, UserStateEntity>,
    )

    private class Draft(val row: StoreRow, val key: String, val print: Long)

    private fun insert(tx: Tx, rows: List<StoreRow>, replace: Boolean, live: Boolean): List<Long> {
        val drafts = rows.map { row ->
            val key = if (row.members.isEmpty()) keyOf(row.address) else row.members.map(keyOf).sorted().joinToString(",")
            Draft(row, key, fingerprint(row, key))
        }
        // Read once for the whole batch.
        val facts = Facts(
            contacts.find(rows.flatMap { it.members.ifEmpty { listOf(it.address) } }.toSet()),
            state.rules().associate { it.senderKey to it.category },
            state.flags().associateBy { it.senderKey },
            drafts.map { it.print }.chunked(500).flatMap(state::userStates).associateBy { it.fingerprint },
        )
        val chatCache = HashMap<String, ChatEntity>()
        val ids = LongArray(rows.size)
        // Oldest first, so a reply finds what it replies to.
        for (i in drafts.indices.sortedBy { drafts[it].row.dateMs }) ids[i] = insertOne(tx, drafts[i], facts, chatCache, replace, live)
        return ids.asList()
    }

    private fun insertOne(tx: Tx, draft: Draft, facts: Facts, cache: MutableMap<String, ChatEntity>, replace: Boolean, live: Boolean): Long {
        val row = draft.row
        val old = messages.byProvider(row.kind, row.id)
        if (old != null) {
            if (old.fingerprint == draft.print || !replace) return old.id
            delete(tx, old)
        }
        val flag = facts.flags[draft.key]
        var chat = cache[draft.key] ?: chats.byKey(draft.key) ?: newChat(row, draft.key, facts.contacts, flag?.blocked == true)
        val newest = row.dateMs >= (chats.lastDate(chat.id) ?: 0)
        var updated = chat
        if (flag?.blocked == true) updated = updated.copy(place = Place.BLOCKED)
        if (newest && row.members.isEmpty() && row.address.isNotEmpty()) updated = updated.copy(address = row.address)
        if (newest && row.incoming) updated = updated.copy(lastSubId = row.subId)
        if (live && row.incoming && updated.place == Place.ARCHIVED && !keepArchived()) updated = updated.copy(place = Place.NORMAL)
        if (updated != chat) {
            chats.update(updated)
            chat = updated
        }
        cache[draft.key] = chat

        val user = facts.user[draft.print]
        val sorted = sort(
            SortInput(
                address = row.address,
                body = row.body,
                incoming = row.incoming,
                dateMs = row.dateMs,
                country = country(row.subId),
                isContact = row.members.isEmpty() && draft.key in facts.contacts,
                isGroup = row.members.isNotEmpty(),
                blocked = flag?.blocked == true,
                notScam = flag?.notScam == true,
                correction = user?.category?.let(Category::of),
                senderRule = facts.rules[draft.key]?.let(Category::of),
                chatCategory = if (row.incoming) null else messages.receivedCategory(chat.id, row.dateMs)?.let(Category::of),
            ),
        )
        val id = messages.insert(
            MessageEntity(
                kind = row.kind,
                providerId = row.id,
                chatId = chat.id,
                dateMs = row.dateMs,
                sentMs = row.sentMs,
                incoming = row.incoming,
                subId = row.subId,
                read = row.read || !row.incoming,
                category = sorted.category.id,
                rule = sorted.rule,
                sortVersion = SORT_VERSION,
                isOtp = sorted.isOtp,
                scam = sorted.scam,
                starred = user?.starred == true,
                fingerprint = draft.print,
                // Never QUEUED: nothing found in the store is ever sent by itself.
                state = stateOf(row.box),
                author = row.author,
                mmsState = row.mmsState,
                mmsBytes = row.mmsBytes,
                mmsExpires = row.mmsExpires,
            ),
        )
        messages.putText(MessageText(id, row.body, extraTerms(row.body, row.members.ifEmpty { listOf(row.address) })))
        amountsIn(row.body).takeIf { it.isNotEmpty() }?.let { all -> messages.putAmounts(all.map { MessageAmountEntity(id, it) }) }
        tx.touch(chat.id, sorted.category.id, id)
        return id
    }

    private fun newChat(row: StoreRow, key: String, found: Map<String, Contact>, blocked: Boolean): ChatEntity {
        val members = row.members
        val chat = ChatEntity(
            senderKey = key,
            address = if (members.isEmpty()) row.address else members.joinToString("\n"),
            type = if (members.isEmpty()) senderType(row.address) else SenderType.GROUP,
            place = if (blocked) Place.BLOCKED else Place.NORMAL,
        ).named(found)
        return chat.copy(id = chats.insert(chat))
    }

    /** A group is named after its members. */
    private fun ChatEntity.named(found: Map<String, Contact>): ChatEntity {
        if (type != SenderType.GROUP) {
            val contact = found[senderKey]
            return copy(contactName = contact?.name, photoUri = contact?.photoUri)
        }
        return copy(contactName = address.lines().joinToString(", ") { found[keyOf(it)]?.name ?: it })
    }

    /** False when there is no such message. Nothing ever goes back to QUEUED. */
    suspend fun setState(id: Long, newState: Int, error: Int = 0): Boolean = write { tx ->
        val m = messages.byId(id) ?: return@write false
        if (newState == SendState.QUEUED) return@write m.state == SendState.QUEUED
        if (m.state != newState || m.error != error) {
            messages.update(m.copy(state = newState, error = error))
            tx.touch(m.chatId, m.category, id)
        }
        true
    }

    /** QUEUED to SENDING. False: somebody else has it, stop. */
    suspend fun claim(id: Long): Boolean = write { tx ->
        val m = messages.byId(id)
        if (m?.state != SendState.QUEUED) return@write false
        messages.update(m.copy(state = SendState.SENDING))
        tx.touch(m.chatId, m.category, id)
        true
    }

    /** Read flags and boxes changed by someone else. A state only moves forward. */
    suspend fun fromStore(updates: List<StoreUpdate>) = write { tx ->
        for (u in updates) {
            val m = messages.byId(u.id) ?: continue
            val next = when {
                u.box == Sms.MESSAGE_TYPE_SENT && m.state in UNSENT -> SendState.SENT
                u.box == Sms.MESSAGE_TYPE_FAILED && m.state !in listOf(SendState.FAILED, SendState.NOT_CONFIRMED) -> SendState.FAILED
                else -> m.state
            }
            val read = u.read || !m.incoming
            if (next == m.state && read == m.read) continue
            messages.update(m.copy(state = next, read = read))
            if (read && !m.read) tx.gone += ref(m)
            tx.touch(m.chatId, m.category, m.id)
        }
    }

    suspend fun setRead(ids: List<Long>, read: Boolean) = change(ids) { it.copy(read = read) }

    /** Unread messages of these chats, or with [read] false the newest received one of each. `category` 0 is all. */
    suspend fun readTargets(chatIds: List<Long>, category: Int, read: Boolean): List<ReadTarget> = db.withTransaction {
        if (read) {
            chatIds.chunked(500).flatMap { messages.unreadTargets(it, category) }
        } else {
            chatIds.mapNotNull { messages.newestReceived(it, category) }
        }
    }

    suspend fun remove(ids: List<Long>) = write { tx ->
        for (id in ids) messages.byId(id)?.let {
            delete(tx, it)
            tx.gone += ref(it)
        }
    }

    private fun delete(tx: Tx, m: MessageEntity) {
        messages.delete(m.id)
        messages.deleteText(m.id)
        messages.deleteParts(m.id)
        tx.touch(m.chatId, m.category, m.id)
    }

    /** "Only this message" moves. Kept by fingerprint, so it survives a restore. */
    suspend fun setCategory(ids: List<Long>, category: Category) =
        decide(ids, { it.copy(category = category.id, rule = CORRECTION) }) { it.copy(category = category.id) }

    suspend fun setStarred(ids: List<Long>, starred: Boolean) =
        decide(ids, { it.copy(starred = starred) }) { it.copy(starred = starred) }

    private suspend fun decide(ids: List<Long>, message: (MessageEntity) -> MessageEntity, user: (UserStateEntity) -> UserStateEntity) =
        write { tx ->
            for (id in ids) {
                val m = messages.byId(id) ?: continue
                val old = state.userStates(listOf(m.fingerprint)).firstOrNull() ?: UserStateEntity(m.fingerprint, changedAt = 0)
                state.put(user(old).copy(changedAt = now()))
                update(tx, m, message(m))
            }
        }

    private suspend fun change(ids: List<Long>, block: (MessageEntity) -> MessageEntity) = write { tx ->
        for (id in ids) messages.byId(id)?.let { update(tx, it, block(it)) }
    }

    private fun update(tx: Tx, old: MessageEntity, new: MessageEntity) {
        if (old == new) return
        messages.update(if (new.category != old.category || new.isOtp != old.isOtp) new.copy(derived = false) else new)
        if (new.read && !old.read) tx.gone += ref(old)
        tx.touch(old.chatId, old.category, old.id)
        tx.touch(new.chatId, new.category, new.id)
    }

    // ── chats ──

    suspend fun chatFor(addresses: List<String>): Long {
        val distinct = addresses.filter { it.isNotBlank() }.distinctBy(keyOf)
        require(distinct.isNotEmpty())
        val members = if (distinct.size > 1) distinct else emptyList()
        val key = distinct.map(keyOf).sorted().joinToString(",")
        val found = contacts.find(distinct)
        return db.withTransaction {
            chats.byKey(key)?.id ?: newChat(
                StoreRow(Kind.SMS, 0, distinct[0], "", 0, members = members), key, found,
                state.flags().any { it.senderKey == key && it.blocked },
            ).id
        }
    }

    suspend fun setPinned(chatIds: List<Long>, pinned: Boolean) = chats(chatIds) { it.copy(pinned = pinned) }

    /** A blocked chat stays blocked. */
    suspend fun setArchived(chatIds: List<Long>, archived: Boolean) = chats(chatIds) {
        if (it.place == Place.BLOCKED) it else it.copy(place = if (archived) Place.ARCHIVED else Place.NORMAL)
    }

    suspend fun setMuted(chatIds: List<Long>, untilMs: Long) = chats(chatIds) { it.copy(mutedUntil = untilMs) }

    suspend fun setSimLock(chatId: Long, subId: Int?) = chats(listOf(chatId)) { it.copy(simLock = subId) }

    /** What was just sent or scheduled is no longer a draft. Any other draft stays. */
    suspend fun dropDraft(chatId: Long, text: String) = chats(listOf(chatId)) {
        if (it.draft?.trim() != text.trim()) it else it.copy(draft = null, draftAt = now())
    }

    suspend fun saveDraft(chatId: Long, text: String) = chats(listOf(chatId)) {
        val draft = text.ifBlank { null }
        if (draft == it.draft) it else it.copy(draft = draft, draftAt = now())
    }

    /** After contacts change, or the permission arrives. A sender who became a contact is sorted again. */
    suspend fun refreshContacts() {
        val all = db.withTransaction { chats.all() }
        val found = contacts.find(all.flatMap { it.address.lines() })
        chats(all.map { it.id }) { it.named(found) }
        val new = all.filter { it.contactName == null && it.type != SenderType.GROUP && it.senderKey in found }.map { it.id }
        new.chunked(50).forEach { ids -> messages.idsOf(ids, Category.ALL).chunked(RESORT).forEach { resort(it) } }
    }

    /**
     * Sorts these again with the rules, blocks and corrections of today. A correction stays, as it is one of them.
     * Only a changed category or code is derived again.
     */
    suspend fun resort(ids: List<Long>) = write { tx ->
        val rows = ids.chunked(500).flatMap(messages::byIds).asReversed()
        val rules = state.rules().associate { it.senderKey to it.category }
        val flags = state.flags().associateBy { it.senderKey }
        val user = rows.map { it.fingerprint }.chunked(500).flatMap(state::userStates).associateBy { it.fingerprint }
        val byId = rows.map { it.chatId }.distinct().mapNotNull(chats::byId).associateBy { it.id }
        val bodies = rows.map { it.id }.chunked(500).flatMap(messages::bodies).associate { it.id to it.body }
        // Who is a contact now, not what the chat last said.
        val known = contacts.find(byId.values.filter { it.type != SenderType.GROUP }.map { it.address }.toSet())
        for (m in rows) {
            val chat = byId[m.chatId] ?: continue
            val flag = flags[chat.senderKey]
            val group = chat.type == SenderType.GROUP
            val sorted = sort(
                SortInput(
                    address = if (group) m.author.orEmpty() else chat.address,
                    body = bodies[m.id].orEmpty(),
                    incoming = m.incoming,
                    dateMs = m.dateMs,
                    country = country(m.subId),
                    isContact = !group && chat.senderKey in known,
                    isGroup = group,
                    blocked = flag?.blocked == true,
                    notScam = flag?.notScam == true,
                    correction = user[m.fingerprint]?.category?.let(Category::of),
                    senderRule = rules[chat.senderKey]?.let(Category::of),
                    chatCategory = if (m.incoming) null else messages.receivedCategory(chat.id, m.dateMs)?.let(Category::of),
                ),
            )
            update(
                tx, m,
                m.copy(category = sorted.category.id, rule = sorted.rule, isOtp = sorted.isOtp, scam = sorted.scam, sortVersion = SORT_VERSION),
            )
        }
    }

    /** Blocked senders' chats leave the lists and stay readable. */
    suspend fun setBlocked(senderKeys: List<String>, blocked: Boolean) {
        db.withTransaction {
            val flags = state.flags().associateBy { it.senderKey }
            for (key in senderKeys) {
                val old = flags[key] ?: SenderFlagEntity(key, changedAt = 0)
                state.put(old.copy(blocked = blocked, changedAt = now()))
            }
        }
        chats(senderKeys.mapNotNull { chats.byKey(it)?.id }) {
            it.copy(place = if (blocked) Place.BLOCKED else if (it.place == Place.BLOCKED) Place.NORMAL else it.place)
        }
    }

    private suspend fun chats(ids: List<Long>, block: (ChatEntity) -> ChatEntity) {
        val changed = db.withTransaction {
            ids.filter { id ->
                val old = chats.byId(id) ?: return@filter false
                val new = block(old)
                if (new != old) chats.update(new)
                new != old
            }
        }
        if (changed.isNotEmpty()) changes.chats(changed, Category.entries.map { it.id } + Category.ALL)
    }

    /** A new attempt the user asked for: FAILED or NOT_CONFIRMED to SENDING. False: not one of those. */
    suspend fun claimRetry(id: Long, subId: Int): Boolean = write { tx ->
        val m = messages.byId(id)
        if (m == null || (m.state != SendState.FAILED && m.state != SendState.NOT_CONFIRMED)) return@write false
        messages.update(m.copy(state = SendState.SENDING, error = 0, subId = subId))
        tx.touch(m.chatId, m.category, id)
        true
    }

    // ── receiving ──

    /** Told about messages that were read or deleted, named by `Notifier.ref`, so their notifications can go. */
    var onGone: (List<Long>) -> Unit = {}

    private fun ref(m: MessageEntity) = Notifier.ref(m.kind, m.providerId)

    /** Sorts [row] as [add] will, and makes its chat so a notification can open it. */
    suspend fun arrival(row: StoreRow): Arrival = db.withTransaction {
        val key = if (row.members.isEmpty()) keyOf(row.address) else row.members.map(keyOf).sorted().joinToString(",")
        val found = contacts.find(row.members.ifEmpty { listOf(row.address) })
        val flag = state.flags().firstOrNull { it.senderKey == key }
        val chat = chats.byKey(key) ?: newChat(row, key, found, flag?.blocked == true)
        val sorted = sort(
            SortInput(
                address = row.address,
                body = row.body,
                incoming = true,
                dateMs = row.dateMs,
                country = country(row.subId),
                isContact = row.members.isEmpty() && key in found,
                isGroup = row.members.isNotEmpty(),
                blocked = flag?.blocked == true,
                notScam = flag?.notScam == true,
                correction = state.userStates(listOf(fingerprint(row, key))).firstOrNull()?.category?.let(Category::of),
                senderRule = state.rules().firstOrNull { it.senderKey == key }?.category?.let(Category::of),
            ),
        )
        Arrival(chat.id, sorted.category, sorted.isOtp, sorted.scam, flag?.blocked == true, chat.mutedUntil, chat.contactName)
    }

    /** Where a download stands. [error] is a row of the error catalogue. */
    suspend fun mmsState(id: Long, newState: Int, error: Int = 0) = write { tx ->
        messages.byId(id)?.let { update(tx, it, it.copy(mmsState = newState, error = error)) }
    }

    /**
     * A downloaded picture message takes the place of its notice and keeps its id. A group is only known now,
     * so it may move to another chat.
     */
    suspend fun mmsArrived(id: Long, row: StoreRow) = write { tx ->
        val old = messages.byId(id) ?: return@write
        val key = if (row.members.isEmpty()) keyOf(row.address) else row.members.map(keyOf).sorted().joinToString(",")
        val found = contacts.find(row.members.ifEmpty { listOf(row.address) })
        val flag = state.flags().firstOrNull { it.senderKey == key }
        val before = chats.byId(old.chatId)
        // Without a sender in the message, it stays where the notice was.
        val chat = if (key.isEmpty() && before != null) before
        else chats.byKey(key) ?: newChat(row, key, found, flag?.blocked == true)
        val print = fingerprint(row, key)
        // What the user decided about the notice goes with the message.
        state.userStates(listOf(old.fingerprint)).firstOrNull()?.let { state.put(it.copy(fingerprint = print)) }
        val user = state.userStates(listOf(print)).firstOrNull()
        val sorted = sort(
            SortInput(
                address = row.address,
                body = row.body,
                incoming = true,
                dateMs = old.dateMs,
                country = country(row.subId),
                isContact = row.members.isEmpty() && key in found,
                isGroup = row.members.isNotEmpty(),
                blocked = flag?.blocked == true,
                notScam = flag?.notScam == true,
                correction = user?.category?.let(Category::of),
                senderRule = state.rules().firstOrNull { it.senderKey == key }?.category?.let(Category::of),
            ),
        )
        val new = old.copy(
            chatId = chat.id, sentMs = row.sentMs, category = sorted.category.id, rule = sorted.rule, isOtp = sorted.isOtp,
            scam = sorted.scam, fingerprint = print, author = row.author, error = 0,
            mmsState = row.mmsState, mmsBytes = row.mmsBytes, mmsExpires = row.mmsExpires, derived = false,
        )
        messages.putText(MessageText(id, row.body, extraTerms(row.body, row.members.ifEmpty { listOf(row.address) })))
        messages.update(new)
        tx.touch(old.chatId, old.category, id)
        tx.touch(new.chatId, new.category, id)
    }

    companion object {
        /** Rows sorted by an older version are sorted again. */
        const val SORT_VERSION = Sorter.VERSION

        /** Rows sorted again in one transaction. */
        const val RESORT = 300

        /** Row 2 of the sorting order in specs/engine.md. */
        private const val CORRECTION = 2

        private val UNSENT = listOf(SendState.QUEUED, SendState.SENDING, SendState.FAILED, SendState.NOT_CONFIRMED)

        private val SPACES = Regex("\\s+")
        private val AMOUNT = Regex("\\d[\\d,]*,\\d+")
        private val MIXED = Regex("[\\p{L}\\d]*(?:\\p{L}\\d|\\d\\p{L})[\\p{L}\\d]*")
        private val DIGITS = Regex("\\d+")

        fun preview(body: String): String {
            val line = body.take(400).replace(SPACES, " ").trim().take(160)
            return if (line.isNotEmpty() && line.last().isHighSurrogate()) line.dropLast(1) else line
        }

        /** What the tokenizer would miss: `XX4821` as `4821`, `1,250` as `1250`, `VM-HDFCBK` as `VMHDFCBK`. */
        fun extraTerms(body: String, addresses: List<String>): String = buildList {
            AMOUNT.findAll(body).forEach { add(it.value.replace(",", "")) }
            MIXED.findAll(body).forEach { token -> DIGITS.findAll(token.value).forEach { add(it.value) } }
            for (a in addresses) {
                add(a)
                if ('-' in a) add(a.replace("-", ""))
            }
        }.distinct().joinToString(" ")

        /** 64-bit FNV-1a over time, sender, in or out, and content. */
        fun fingerprint(row: StoreRow, senderKey: String): Long {
            var hash = -0x340d631b7bdddcdbL
            for (byte in "${row.dateMs}\u0000$senderKey\u0000${row.incoming}\u0000${row.body}\u0000${row.partsKey}".toByteArray()) {
                hash = (hash xor (byte.toLong() and 0xff)) * 0x100000001b3L
            }
            return hash
        }

        private fun senderType(address: String) = when (Senders.type(address)) {
            Senders.Type.LETTERS -> SenderType.LETTERS
            Senders.Type.SHORT_CODE -> SenderType.SHORT_CODE
            Senders.Type.NUMBER -> SenderType.NUMBER
        }

        private fun stateOf(box: Int) = when (box) {
            Sms.MESSAGE_TYPE_INBOX -> SendState.RECEIVED
            Sms.MESSAGE_TYPE_SENT -> SendState.SENT
            Sms.MESSAGE_TYPE_FAILED -> SendState.FAILED
            else -> SendState.NOT_CONFIRMED
        }
    }
}
