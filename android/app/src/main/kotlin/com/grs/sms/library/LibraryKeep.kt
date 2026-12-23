package com.grs.sms.library

import androidx.room.withTransaction
import com.grs.sms.Keep
import com.grs.sms.data.Db
import com.grs.sms.data.Index
import com.grs.sms.data.Place
import com.grs.sms.data.SenderFlagEntity
import com.grs.sms.data.SenderRuleEntity
import com.grs.sms.data.UserStateEntity
import org.json.JSONArray
import org.json.JSONObject

/** Stars, moves, sender rules, blocks, pins, mutes, archive, SIM lock, drafts and searches, by fingerprint or sender. */
class LibraryKeep(private val db: () -> Db, private val index: () -> Index) : Keep {
    override val name = "library"

    override suspend fun save(): JSONObject {
        val db = db()
        fun <T> array(list: List<T>, to: (T) -> JSONObject) = JSONArray(list.map(to))
        return db.withTransaction {
            JSONObject()
                .put("messages", array(db.state().allUserStates().filter { it.starred || it.category != null }) {
                    JSONObject().put("print", it.fingerprint).put("starred", it.starred).putOpt("category", it.category)
                })
                .put("rules", array(db.state().rules()) { JSONObject().put("sender", it.senderKey).put("category", it.category) })
                .put("flags", array(db.state().flags()) {
                    JSONObject().put("sender", it.senderKey).put("blocked", it.blocked).put("notScam", it.notScam)
                })
                .put("chats", array(
                    db.chats().all().filter { it.pinned || it.mutedUntil != 0L || it.place == Place.ARCHIVED || it.simLock != null || it.draft != null },
                ) {
                    JSONObject().put("sender", it.senderKey).put("pinned", it.pinned).put("muted", it.mutedUntil)
                        .put("archived", it.place == Place.ARCHIVED).putOpt("sim", it.simLock).putOpt("draft", it.draft)
                })
                .put("searches", array(db.library().searchRows()) { JSONObject().put("q", it.query).put("at", it.at) })
        }
    }

    override suspend fun restore(saved: JSONObject) {
        val db = db()
        val index = index()
        fun each(key: String, block: (JSONObject) -> Unit) {
            val list = saved.optJSONArray(key) ?: return
            for (i in 0 until list.length()) block(list.getJSONObject(i))
        }
        val now = System.currentTimeMillis()
        val prints = ArrayList<Long>()
        val blocked = ArrayList<String>()
        db.withTransaction {
            each("messages") {
                val print = it.getLong("print")
                prints += print
                db.state().put(UserStateEntity(print, it.optBoolean("starred"), if (it.has("category")) it.getInt("category") else null, now))
            }
            each("rules") { db.state().put(SenderRuleEntity(it.getString("sender"), it.getInt("category"), now)) }
            each("flags") {
                db.state().put(SenderFlagEntity(it.getString("sender"), it.optBoolean("blocked"), it.optBoolean("notScam"), now))
                if (it.optBoolean("blocked")) blocked += it.getString("sender")
            }
            each("searches") { db.library().put(SearchEntity(it.getString("q"), it.getLong("at"))) }
            db.library().trimSearches(20)
        }
        index.setBlocked(blocked, true)
        // ponytail: pins and drafts of a sender with no message here yet are dropped. Restore messages first.
        val chats = ArrayList<Pair<Long, JSONObject>>()
        each("chats") { o -> db.chats().byKey(o.getString("sender"))?.let { chats += it.id to o } }
        for ((id, o) in chats) {
            if (o.optBoolean("pinned")) index.setPinned(listOf(id), true)
            if (o.optLong("muted") != 0L) index.setMuted(listOf(id), o.getLong("muted"))
            if (o.optBoolean("archived")) index.setArchived(listOf(id), true)
            if (o.has("sim")) index.setSimLock(id, o.getInt("sim"))
            if (o.has("draft")) index.saveDraft(id, o.getString("draft"))
        }
        val here = prints.chunked(500).flatMap(db.messages()::byPrints)
        val starred = db.state().allUserStates().filter { it.starred }.map { it.fingerprint }.toSet()
        index.setStarred(here.filter { it.fingerprint in starred }.map { it.id }, true)
        // Rules, flags and moves reach the messages already here.
        var after = 0L
        while (true) {
            val ids = db.messages().idsAfter(after, Index.RESORT)
            if (ids.isEmpty()) break
            index.resort(ids)
            after = ids.last()
        }
    }
}
