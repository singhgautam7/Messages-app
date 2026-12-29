package com.grs.sms.money

import com.grs.sms.Feature
import com.grs.sms.Graph
import com.grs.sms.Keep
import com.grs.sms.channel.DataEvent
import com.grs.sms.channel.money.MoneyApi
import com.grs.sms.data.Derived
import com.grs.sms.data.DerivedRow
import com.grs.sms.data.Importer
import com.grs.sms.system.Due
import com.grs.sms.system.Moment
import io.flutter.plugin.common.BinaryMessenger
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONObject

/** Transactions, accounts, upcoming bills and bookings. */
object MoneyFeature : Feature {
    val store by lazy { MoneyStore(Graph.db) }

    override fun connect(messenger: BinaryMessenger, on: Boolean) {
        MoneyApi.setUp(messenger, if (on) MoneyApiImpl(Graph.app, store, Graph.db, ::changed) else null)
    }

    /** After a change the user made. */
    private suspend fun changed() {
        Graph.events.tryEmit(DataEvent("money"))
        Graph.alarms.plan()
    }

    override val derived: Derived = object : Derived {
        override fun update(rows: List<DerivedRow>) = store.update(rows)

        override fun prune() = store.prune()

        override suspend fun settled() = withContext(Dispatchers.IO) {
            if (!store.settle()) return@withContext
            store.snap()
            changed()
        }
    }

    override val due: Due = object : Due {
        /** None while the history is still being read: the text that says a bill is paid may not be in yet. */
        private fun pending(): List<Reminder> {
            val state = Graph.db.state()
            if (state.value(Importer.DONE) != 1L) return emptyList()
            return store.reminders(
                Graph.settings.bool("money.upcomingReminder"), Graph.settings.bool("money.travelReminders"), Graph.settings.int("money.reminderTime"),
                state.value(Importer.READ_AT) ?: 0,
            )
        }

        override suspend fun next() = withContext(Dispatchers.IO) { pending().minOfOrNull { it.atMs }?.let { Moment(it) } }

        override suspend fun run(nowMs: Long) = withContext(Dispatchers.IO) {
            pending().filter { it.atMs <= nowMs }.forEach {
                Graph.notifier.reminder("money:${it.key}", it.title, it.text, Graph.db.messages().byId(it.messageId)?.chatId)
                store.reminded(it.key)
            }
        }
    }

    override val keep: Keep = object : Keep {
        override val name = "money"

        override suspend fun save(): JSONObject = withContext(Dispatchers.IO) { store.save() }

        override suspend fun restore(saved: JSONObject) = withContext(Dispatchers.IO) {
            store.restore(saved)
            Graph.events.tryEmit(DataEvent("money"))
            Unit
        }
    }
}
