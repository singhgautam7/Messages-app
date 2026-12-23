package com.grs.sms.library

import com.grs.sms.Keep
import com.grs.sms.data.Db
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject

/** Search history. What the user decided about messages and chats is safety/CoreKeep's. */
class LibraryKeep(private val db: () -> Db) : Keep {
    override val name = "library"

    override suspend fun save(): JSONObject = withContext(Dispatchers.IO) {
        JSONObject().put("searches", JSONArray(db().library().searchRows().map { JSONObject().put("q", it.query).put("at", it.at) }))
    }

    override suspend fun restore(saved: JSONObject) = withContext(Dispatchers.IO) {
        val list = saved.optJSONArray("searches") ?: return@withContext
        val dao = db().library()
        for (i in 0 until list.length()) list.getJSONObject(i).let { dao.put(SearchEntity(it.getString("q"), it.getLong("at"))) }
        dao.trimSearches(20)
    }
}
