package com.grs.sms.parcels

import com.grs.sms.Feature
import com.grs.sms.Graph
import com.grs.sms.Keep
import com.grs.sms.channel.DataEvent
import com.grs.sms.channel.parcels.ParcelsApi
import com.grs.sms.data.Derived
import com.grs.sms.data.DerivedRow
import com.grs.sms.system.Due
import com.grs.sms.system.Moment
import io.flutter.plugin.common.BinaryMessenger
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject

/** Delivery cards. */
object ParcelsFeature : Feature {
    val parcels by lazy {
        Parcels(
            { Graph.db },
            {
                val s = Graph.settings
                ParcelRules(s.string("delivery.closeAfter") == "now", s.int("delivery.hideFood"), s.bool("delivery.askArrived"), s.string("delivery.cards"))
            },
            { Graph.events.tryEmit(DataEvent("parcels")) },
        )
    }

    /** Recomputes and moves the alarm. Never call it from inside [due]: the alarm holds its own lock there. */
    private suspend fun refresh() {
        parcels.recompute()
        Graph.alarms.plan()
    }

    private var watching = false

    override fun connect(messenger: BinaryMessenger, on: Boolean) {
        ParcelsApi.setUp(messenger, if (on) ParcelsApiImpl(Graph.db, parcels) else null)
        if (on && !watching) {
            watching = true
            Graph.scope.launch(Dispatchers.IO) { Graph.settings.changes.collect { if (it.startsWith("delivery.")) refresh() } }
        }
    }

    override val derived: Derived = object : Derived {
        override fun update(rows: List<DerivedRow>) = parcels.collect(rows)
        override fun prune() = parcels.prune()
        override suspend fun settled() = withContext(Dispatchers.IO) { refresh() }
    }

    override val due: Due = object : Due {
        override suspend fun next(): Moment? = withContext(Dispatchers.IO) { parcels.next()?.let { Moment(it) } }
        override suspend fun run(nowMs: Long) = withContext(Dispatchers.IO) { parcels.run { id, title -> Graph.notifier.askArrived(id, title) } }
    }

    override val keep: Keep = object : Keep {
        override val name = "parcels"

        override suspend fun save(): JSONObject = withContext(Dispatchers.IO) {
            JSONObject().put("overrides", JSONArray(Graph.db.parcels().overrides().map {
                JSONObject().put("kind", it.kind).put("print", it.print).put("other", it.other).put("at", it.atMs)
            }))
        }

        override suspend fun restore(saved: JSONObject) = withContext(Dispatchers.IO) {
            val all = saved.optJSONArray("overrides") ?: return@withContext
            for (i in 0 until all.length()) {
                val o = all.getJSONObject(i)
                Graph.db.parcels().add(ParcelOverrideEntity(kind = o.getInt("kind"), print = o.getLong("print"), other = o.optLong("other"), atMs = o.getLong("at")))
            }
            refresh()
        }
    }
}
