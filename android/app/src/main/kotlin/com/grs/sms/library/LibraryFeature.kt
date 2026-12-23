package com.grs.sms.library

import com.grs.sms.Feature
import com.grs.sms.Graph
import com.grs.sms.Keep
import com.grs.sms.channel.DataEvent
import com.grs.sms.system.Due

/** Recycle bin, clean-up, search history, sender rules. */
object LibraryFeature : Feature {
    val library by lazy {
        Library(
            Graph.app, Graph.db, Graph.index, Graph.store, Graph.contacts,
            setting = Graph.settings::int,
            flag = Graph.settings::bool,
            changed = {
                Graph.deriver.pruneNext.set(true)
                Graph.derive()
                Graph.events.tryEmit(DataEvent("library"))
                Graph.events.tryEmit(DataEvent("scheduled"))
                Graph.alarms.plan()
            },
            scope = Graph.scope,
            slots = Graph::slots,
        )
    }

    override val due: Due get() = library
    override val keep: Keep by lazy { LibraryKeep { Graph.db } }
}
