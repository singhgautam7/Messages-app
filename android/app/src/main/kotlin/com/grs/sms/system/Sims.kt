package com.grs.sms.system

import android.Manifest
import android.annotation.SuppressLint
import android.content.Context
import android.content.pm.PackageManager
import android.icu.util.TimeZone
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

    /**
     * ISO code in upper case, empty when not known. Without that SIM (none in the phone, or an old message of one
     * taken out) it is another SIM's, the network's, or the time zone's: Indian senders are read by their suffix.
     */
    fun countryIso(subId: Int): String {
        val phone = runCatching { context.getSystemService(TelephonyManager::class.java) }.getOrNull()
        return sequenceOf<() -> String?>(
            { phone?.createForSubscriptionId(subId)?.simCountryIso },
            { phone?.simCountryIso },
            { phone?.networkCountryIso },
            // "001" for a zone of no country.
            { TimeZone.getRegion(java.util.TimeZone.getDefault().id).takeIf { it.length == 2 } },
        ).firstNotNullOfOrNull { read -> runCatching(read).getOrNull()?.ifBlank { null } }.orEmpty().uppercase(Locale.ROOT)
    }

    @Suppress("DEPRECATION")
    fun smsManager(subId: Int): SmsManager =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            context.getSystemService(SmsManager::class.java).createForSubscriptionId(subId)
        } else {
            SmsManager.getSmsManagerForSubscriptionId(subId)
        }
}
