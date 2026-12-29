package com.grs.sms.system

import android.Manifest
import android.annotation.SuppressLint
import android.content.Context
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
    private val allowed get() = Consent.allowed(context, Manifest.permission.READ_PHONE_STATE)

    /** By slot. Without the phone permission only the one Android sends from, so that sending still works. */
    fun active(): List<SimInfo> = if (!allowed) listOfNotNull(unnamed()) else infos().map {
        val slot = it.simSlotIndex + 1
        SimInfo(it.subscriptionId, slot, it.displayName?.toString()?.ifBlank { null } ?: "SIM $slot", number(it))
    }.sortedBy { it.slot }

    /** What any app may know. With two SIMs and no default for texts, the phone's own default. */
    private fun unnamed(): SimInfo? {
        val subId = defaultSubId() ?: SubscriptionManager.getDefaultSubscriptionId()
        val slot = SubscriptionManager.getSlotIndex(subId) + 1
        return if (slot < 1 || state(slot) == SimState.ABSENT) null else SimInfo(subId, slot, "SIM $slot", typed.getString("$subId", null)?.ifBlank { null })
    }

    /** Whether [subId] is known to be out of the phone. Without the phone permission nobody knows. */
    fun missing(subId: Int) = allowed && active().let { all -> all.isNotEmpty() && all.none { it.subId == subId } }

    /** Many carriers write no number on the SIM. Then what the network told the phone, then what the user typed. */
    @Suppress("DEPRECATION")
    @SuppressLint("MissingPermission", "HardwareIds")
    private fun number(info: SubscriptionInfo): String? = sequenceOf(
        { info.number },
        // Allowed for the SMS app without the phone numbers permission.
        { context.getSystemService(TelephonyManager::class.java).createForSubscriptionId(info.subscriptionId).line1Number },
        { typed.getString(info.subscriptionId.toString(), null) },
    ).firstNotNullOfOrNull { read -> runCatching(read).getOrNull()?.ifBlank { null } }

    private val typed get() = context.getSharedPreferences("sim_numbers", Context.MODE_PRIVATE)

    fun isTyped(subId: Int, number: String?) = !number.isNullOrBlank() && typed.getString(subId.toString(), null) == number

    /** An empty [number] takes it back. */
    fun setNumber(subId: Int, number: String) = typed.edit().putString(subId.toString(), number.trim()).apply()

    @SuppressLint("MissingPermission")
    private fun infos(): List<SubscriptionInfo> =
        runCatching { context.getSystemService(SubscriptionManager::class.java)?.activeSubscriptionInfoList }.getOrNull().orEmpty()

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
