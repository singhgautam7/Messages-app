package com.grs.sms

import android.content.Context
import com.grs.sms.channel.ChatsApi
import com.grs.sms.channel.EngineEvent
import com.grs.sms.channel.SendApi
import com.grs.sms.channel.ThreadApi
import com.grs.sms.system.Role
import com.grs.sms.system.Settings
import com.grs.sms.system.Sims
import com.grs.sms.system.Timings
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.channels.BufferOverflow
import kotlinx.coroutines.flow.MutableSharedFlow

/** The singletons, each made on first use. */
object Graph {
    /** Set by [App] before any component runs. */
    lateinit var app: Context

    val scope by lazy { CoroutineScope(SupervisorJob() + Dispatchers.Default) }
    val settings by lazy { Settings(app) }
    val role by lazy { Role(app) }
    val sims by lazy { Sims(app) }
    val timings by lazy { Timings(app) }

    /** What the UI listens to. Emit with `tryEmit`. */
    val events by lazy { MutableSharedFlow<EngineEvent>(extraBufferCapacity = 64, onBufferOverflow = BufferOverflow.DROP_OLDEST) }

    // Replace each with `val x by lazy { ... }` when its implementation exists.
    val chatsApi: ChatsApi? = null
    val threadApi: ThreadApi? = null
    val sendApi: SendApi? = null

    /** Done and total of the import. */
    var importProgress: () -> Pair<Long, Long> = { 0L to 0L }
}
