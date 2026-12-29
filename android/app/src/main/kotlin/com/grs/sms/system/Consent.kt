package com.grs.sms.system

import android.content.Context
import android.content.pm.PackageManager

/**
 * What the user said no to. Android grants contacts, phone, the microphone and notifications to whichever app becomes the SMS app,
 * also over a "Don't allow", so a no is kept here and every use asks [allowed] instead of Android alone.
 */
object Consent {
    private fun prefs(context: Context) = context.getSharedPreferences("consent", Context.MODE_PRIVATE)

    /** [permission] is a name from `Manifest.permission`. */
    fun declined(context: Context, permission: String): Boolean {
        val prefs = prefs(context)
        // Sent to Android's page to allow it, and it is allowed now: the no is over.
        if (prefs.getBoolean(PAGE + permission, false) &&
            context.checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED
        ) {
            set(context, permission, declined = false)
        }
        return prefs.getBoolean(permission, false)
    }

    fun allowed(context: Context, permission: String): Boolean =
        context.checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED && !declined(context, permission)

    fun set(context: Context, permission: String, declined: Boolean) {
        prefs(context).edit().putBoolean(permission, declined).remove(PAGE + permission).apply()
    }

    /** The user was sent to Android's page to allow [permission]. Granted there, it is no longer declined. */
    fun sentToSettings(context: Context, permission: String) =
        prefs(context).edit().putBoolean(PAGE + permission, true).apply()

    private const val PAGE = "page:"
}
