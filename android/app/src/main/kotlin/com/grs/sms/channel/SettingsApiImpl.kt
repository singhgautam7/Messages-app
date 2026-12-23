package com.grs.sms.channel

import com.grs.sms.Graph
import com.grs.sms.system.Settings
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

class SettingsApiImpl(
    private val settings: Settings,
    /** A setting that something timed reads changed. Parcels recompute by themselves (ParcelsFeature). */
    private val replan: () -> Unit = { Graph.scope.launch { Graph.alarms.plan() } },
) : SettingsApi {
    override suspend fun getAll(): Map<String, Any?> = withContext(Dispatchers.IO) { settings.getAll() }

    override suspend fun set(key: String, value: Any?): Boolean = withContext(Dispatchers.IO) {
        settings.set(key, value).also { if (it && TIMED.any(key::startsWith)) replan() }
    }

    override suspend fun resetAll() = withContext(Dispatchers.IO) {
        settings.resetAll()
        replan()
    }

    private companion object {
        val TIMED = listOf("money.", "delivery.", "send.late", "cleanup.", "otp.autoDelete")
    }
}
