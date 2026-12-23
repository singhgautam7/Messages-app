package com.grs.sms.safety

import com.grs.sms.Category
import com.grs.sms.Keep
import com.grs.sms.data.Changes
import com.grs.sms.data.Db
import com.grs.sms.data.Index
import com.grs.sms.data.Place
import com.grs.sms.data.SenderFlagEntity
import com.grs.sms.data.SenderRuleEntity
import com.grs.sms.data.UserStateEntity
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject

/**
 * What the user decided in the index itself: stars, moved messages, sender rules, blocked senders, and pinned,
 * archived, muted, SIM locked and half written chats. Keyed by fingerprint and sender.
 */
class CoreKeep(private val db: Db, private val index: Index, private val changes: Changes) : Keep {
    override val name = NAME

    override suspend fun save(): JSONObject = withContext(Dispatchers.IO) {
        val state = db.state()
        JSONObject()
            .put(
                USER,
                JSONArray().also { a ->
                    db.safety().userStates().forEach {
                        a.put(JSONObject().put("f", it.fingerprint).put("star", it.starred).put("cat", it.category ?: -1).put("at", it.changedAt))
                    }
                },
            )
            .put(
                "rules",
                JSONArray().also { a -> state.rules().forEach { a.put(JSONObject().put("s", it.senderKey).put("cat", it.category).put("at", it.createdAt)) } },
            )
            .put(
                "flags",
                JSONArray().also { a ->
                    state.flags().forEach {
                        a.put(JSONObject().put("s", it.senderKey).put("blocked", it.blocked).put("notScam", it.notScam).put("at", it.changedAt))
                    }
                },
            )
            .put(
                "chats",
                JSONArray().also { a ->
                    db.safety().decidedChats().forEach {
                        a.put(
                            JSONObject().put("s", it.senderKey).put("pinned", it.pinned).put("archived", it.place == Place.ARCHIVED)
                                .put("muted", it.mutedUntil).putOpt("sim", it.simLock).put("draft", it.draft ?: "").put("draftAt", it.draftAt),
                        )
                    }
                },
            )
    }

    /** A newer decision on this phone wins. Chats that are not here yet are skipped, so it can be run again. */
    override suspend fun restore(saved: JSONObject) = withContext(Dispatchers.IO) {
        val state = db.state()
        val users = saved.objects(USER).map {
            UserStateEntity(it.getLong("f"), it.optBoolean("star"), it.optInt("cat", -1).takeIf { c -> c >= 0 }, it.optLong("at"))
        }
        users.chunked(500).forEach { chunk ->
            val here = state.userStates(chunk.map { it.fingerprint }).associateBy { it.fingerprint }
            chunk.forEach { new -> if ((here[new.fingerprint]?.changedAt ?: -1) < new.changedAt) state.put(new) }
            // Messages already indexed take it up through the index, which keeps the lists right.
            val messages = db.safety().messages(chunk.map { it.fingerprint }).groupBy { it.fingerprint }
            val starred = chunk.filter { it.starred }.flatMap { messages[it.fingerprint].orEmpty() }.filter { !it.starred }
            if (starred.isNotEmpty()) index.setStarred(starred.map { it.id }, true)
            chunk.filter { it.category != null }.groupBy { it.category!! }.forEach { (category, list) ->
                val ids = list.flatMap { messages[it.fingerprint].orEmpty() }.filter { it.category != category }.map { it.id }
                if (ids.isNotEmpty()) index.setCategory(ids, Category.of(category))
            }
        }
        val rules = state.rules().associateBy { it.senderKey }
        saved.objects("rules").forEach {
            val key = it.getString("s")
            if ((rules[key]?.createdAt ?: -1) < it.optLong("at")) state.put(SenderRuleEntity(key, it.getInt("cat"), it.optLong("at")))
        }
        val flags = state.flags().associateBy { it.senderKey }
        saved.objects("flags").forEach {
            val key = it.getString("s")
            if ((flags[key]?.changedAt ?: -1) < it.optLong("at")) {
                state.put(SenderFlagEntity(key, it.optBoolean("blocked"), it.optBoolean("notScam"), it.optLong("at")))
            }
        }
        if (db.safety().block() > 0) changes.chats(emptyList(), emptyList())
        // Rules and blocks reach the messages already here.
        val senders = (saved.objects("rules") + saved.objects("flags")).mapNotNull { db.chats().byKey(it.getString("s"))?.id }.distinct()
        senders.chunked(500).flatMap { db.messages().idsOf(it, Category.ALL) }.chunked(Index.RESORT).forEach { index.resort(it) }
        saved.objects("chats").forEach {
            val chat = db.chats().byKey(it.getString("s")) ?: return@forEach
            val ids = listOf(chat.id)
            if (it.optBoolean("pinned") && !chat.pinned) index.setPinned(ids, true)
            if (it.optBoolean("archived") && chat.place == Place.NORMAL) index.setArchived(ids, true)
            if (it.optLong("muted") != 0L && chat.mutedUntil == 0L) index.setMuted(ids, it.getLong("muted"))
            if (it.has("sim") && chat.simLock == null) index.setSimLock(chat.id, it.getInt("sim"))
            val draft = it.optString("draft")
            if (draft.isNotEmpty() && chat.draft == null) index.saveDraft(chat.id, draft)
        }
    }

    private fun JSONObject.objects(key: String): List<JSONObject> {
        val a = optJSONArray(key) ?: return emptyList()
        return List(a.length()) { a.getJSONObject(it) }
    }

    companion object {
        const val NAME = "core"
        const val USER = "user"
    }
}
