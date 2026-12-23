package com.grs.sms.system

import android.Manifest
import android.annotation.SuppressLint
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import android.telephony.SmsManager
import android.telephony.SubscriptionInfo
import android.telephony.SubscriptionManager
import android.telephony.TelephonyManager
import com.grs.sms.sim.SimInfo
import java.util.Locale

enum class SimState { READY, PIN, ABSENT, OTHER }

class Sims(private val context: Context) {
    /** By slot. Empty without the phone permission. */
    fun active(): List<SimInfo> = infos().map {
        val slot = it.simSlotIndex + 1
        @Suppress("DEPRECATION")
        val number = it.number?.ifBlank { null }
        SimInfo(it.subscriptionId, slot, it.displayName?.toString()?.ifBlank { null } ?: "SIM $slot", number)
    }.sortedBy { it.slot }

    @SuppressLint("MissingPermission")
    private fun infos(): List<SubscriptionInfo> {
        if (context.checkSelfPermission(Manifest.permission.READ_PHONE_STATE) != PackageManager.PERMISSION_GRANTED) return emptyList()
        return runCatching {
            context.getSystemService(SubscriptionManager::class.java)?.activeSubscriptionInfoList
        }.getOrNull().orEmpty()
    }

    /** Null when the phone asks every time. */
    fun defaultSubId(): Int? = SubscriptionManager.getDefaultSmsSubscriptionId()
        .takeIf { it != SubscriptionManager.INVALID_SUBSCRIPTION_ID }

    /** [slot] is 1 or 2. A PIN locked SIM is often not in [active], so this goes by slot. */
    fun state(slot: Int): SimState = runCatching {
        when (context.getSystemService(TelephonyManager::class.java).getSimState(slot - 1)) {
            TelephonyManager.SIM_STATE_READY -> SimState.READY
            TelephonyManager.SIM_STATE_PIN_REQUIRED, TelephonyManager.SIM_STATE_PUK_REQUIRED -> SimState.PIN
            TelephonyManager.SIM_STATE_ABSENT -> SimState.ABSENT
            else -> SimState.OTHER
        }
    }.getOrDefault(SimState.OTHER)

    /** ISO code in upper case, empty when not known. */
    fun countryIso(subId: Int): String = runCatching {
        context.getSystemService(TelephonyManager::class.java).createForSubscriptionId(subId).simCountryIso
    }.getOrNull().orEmpty().uppercase(Locale.ROOT)

    @Suppress("DEPRECATION")
    fun smsManager(subId: Int): SmsManager =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            context.getSystemService(SmsManager::class.java).createForSubscriptionId(subId)
        } else {
            SmsManager.getSmsManagerForSubscriptionId(subId)
        }
}
