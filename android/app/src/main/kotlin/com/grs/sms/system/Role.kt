package com.grs.sms.system

import android.app.role.RoleManager
import android.content.Context
import android.content.Intent

/** Whether Messages is the SMS app. Check [held] before every read, write, send and download. */
class Role(private val context: Context) {
    private val prefs by lazy { context.getSharedPreferences("engine_system", Context.MODE_PRIVATE) }
    private val manager get() = context.getSystemService(RoleManager::class.java)

    fun held(): Boolean {
        val held = manager?.isRoleHeld(RoleManager.ROLE_SMS) == true
        if (held && !wasHeld) prefs.edit().putBoolean(WAS_HELD, true).apply()
        return held
    }

    /** True after the role was held once: without it now, the role was lost. */
    val wasHeld: Boolean get() = prefs.getBoolean(WAS_HELD, false)

    fun requestIntent(): Intent? = manager?.createRequestRoleIntent(RoleManager.ROLE_SMS)

    private companion object {
        const val WAS_HELD = "wasHeld"
    }
}
