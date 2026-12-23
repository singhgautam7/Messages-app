package com.grs.sms.rules

import com.grs.sms.Feature
import com.grs.sms.Graph
import com.grs.sms.Keep
import com.grs.sms.channel.rules.RulesApi
import com.grs.sms.notify.parcelLine
import io.flutter.plugin.common.BinaryMessenger
import org.json.JSONArray
import org.json.JSONObject

/** Notification rules and the full screen alert. */
object RulesFeature : Feature {
    val store by lazy { RuleStore(Graph.app, Graph.db, Graph.contacts.keyOf, Graph.sims::countryIso) }

    override fun connect(messenger: BinaryMessenger, on: Boolean) {
        RulesApi.setUp(messenger, if (on) RulesApiImpl(Graph.app) else null)
    }

    /** The parcel an announced message belongs to takes its notification over, without a sound. */
    suspend fun enrich(ref: Long) {
        val message = Graph.db.messages().byProvider((ref and 1).toInt(), ref shr 1) ?: return
        val line = parcelLine(message.id) ?: return
        Graph.notifier.parcel(line.parcelId, line, silent = true)
    }

    override val keep: Keep = object : Keep {
        override val name = "rules"

        override suspend fun save() = JSONObject().put("rules", JSONArray(store.list().map { it.json() }))

        override suspend fun restore(saved: JSONObject) {
            val all = saved.optJSONArray("rules") ?: return
            val have = store.list().map { it.copy(rule = it.rule.copy(id = 0)).json().toString() }.toMutableSet()
            for (i in 0 until all.length()) {
                val next = runCatching { SavedRule.of(0, all.getJSONObject(i)) }.getOrNull() ?: continue
                if (have.add(next.json().toString())) store.save(next)
            }
        }
    }
}
