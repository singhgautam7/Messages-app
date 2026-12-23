package com.grs.sms.channel

import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.onStart
import kotlinx.coroutines.flow.onSubscription

class EventsApiImpl(private val source: Flow<EngineEvent>) : EventsApi {
    override fun events(): Flow<EngineEvent> {
        val start = StatusEvent("start")
        // A shared flow must be subscribed before the first event goes out, or what follows it is lost.
        return if (source is SharedFlow) source.onSubscription { emit(start) } else source.onStart { emit(start) }
    }
}
