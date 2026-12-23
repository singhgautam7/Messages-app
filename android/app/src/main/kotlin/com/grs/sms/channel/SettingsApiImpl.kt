package com.grs.sms.channel

import com.grs.sms.system.Settings
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

class SettingsApiImpl(private val settings: Settings) : SettingsApi {
    override suspend fun getAll(): Map<String, Any?> = withContext(Dispatchers.IO) { settings.getAll() }

    override suspend fun set(key: String, value: Any?): Boolean = withContext(Dispatchers.IO) { settings.set(key, value) }

    override suspend fun resetAll() = withContext(Dispatchers.IO) { settings.resetAll() }
}
