package com.grs.sms.compose

import com.grs.sms.Feature
import com.grs.sms.Graph
import com.grs.sms.Keep
import com.grs.sms.channel.DataEvent
import com.grs.sms.channel.compose.ComposeApi
import com.grs.sms.notify.errorWords
import com.grs.sms.system.Due
import io.flutter.plugin.common.BinaryMessenger
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject

/** Picture messages, attachments, audio, scheduling, dictation. */
object ComposeFeature : Feature {
    private val scheduler by lazy {
        Scheduler(
            Graph.db,
            send = { clientId, chatId, text, subId -> Graph.sender.send(clientId, chatId, text, subId) },
            late = { Graph.settings.string("send.late") },
            changed = {
                Graph.events.tryEmit(DataEvent("scheduled"))
                // The chat rows show the next one.
                Graph.changes.chats(emptyList(), emptyList())
                // Never waited for: the alarm's own lock may be held right now.
                Graph.scope.launch { Graph.alarms.plan() }
            },
            failed = ::notifyFailed,
            withdraw = { Graph.notifier.withdraw("late:$it") },
            accepted = { chatId, text -> Graph.index.dropDraft(chatId, text) },
        )
    }

    private val api by lazy { ComposeApiImpl(Graph.app, Media(Graph.app, Graph.db, Graph.store), Audio(Graph.app), scheduler) }

    override fun connect(messenger: BinaryMessenger, on: Boolean) {
        ComposeApi.setUp(messenger, if (on) api else null)
        if (on) Graph.scope.launch { scheduler.purge() }
    }

    override val due: Due get() = scheduler

    /** The button of a missed text's notification. */
    suspend fun sendNow(id: Long) = scheduler.sendNow(id)

    private fun notifyFailed(row: ScheduledEntity, missed: Boolean) {
        runCatching {
            val chat = Graph.db.chats().byId(row.chatId) ?: return
            val to = chat.contactName ?: chat.address
            if (missed) Graph.notifier.late(row.id, chat.id, to, row.text)
            else Graph.notifier.late(row.id, chat.id, to, row.text, errorWords(row.error))
        }
    }

    override val keep = object : Keep {
        override val name = "scheduled"

        override suspend fun save(): JSONObject = withContext(Dispatchers.IO) {
            val rows = JSONArray()
            for (row in Graph.db.scheduled().list(0)) {
                val chat = Graph.db.chats().byId(row.chatId) ?: continue
                rows.put(
                    JSONObject().put("to", chat.address).put("text", row.text).put("atMs", row.atMs)
                        .put("zone", row.zone).put("createdAt", row.createdAt),
                )
            }
            JSONObject().put("rows", rows)
        }

        override suspend fun restore(saved: JSONObject) = withContext(Dispatchers.IO) {
            val rows = saved.optJSONArray("rows") ?: return@withContext
            val have = Graph.db.scheduled().list(0).map { it.atMs to it.text }.toSet()
            val now = System.currentTimeMillis()
            for (i in 0 until rows.length()) {
                val row = rows.getJSONObject(i)
                val at = row.getLong("atMs")
                val text = row.getString("text")
                if (at to text in have) continue
                val chat = Graph.index.chatFor(row.getString("to").lines())
                Graph.db.scheduled().insert(
                    ScheduledEntity(
                        chatId = chat, text = text, atMs = at, zone = row.optString("zone"), subId = -1,
                        // A time gone by waits for the user.
                        state = if (at <= now) ScheduledState.MISSED else ScheduledState.PENDING,
                        createdAt = row.optLong("createdAt"),
                    ),
                )
            }
            Graph.events.tryEmit(DataEvent("scheduled"))
            Graph.alarms.plan()
        }
    }
}
