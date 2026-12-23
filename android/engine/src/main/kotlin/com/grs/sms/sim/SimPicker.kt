package com.grs.sms.sim

/** An active SIM. [slot] is 1 or 2. */
class SimInfo(val subId: Int, val slot: Int, val label: String, val number: String? = null) {
    override fun toString() = "SimInfo"
}

/** `send.simNewChats` in assets/settings.json. */
enum class SimSetting {
    SYSTEM, SIM1, SIM2, ASK;

    companion object {
        fun of(value: String): SimSetting = entries.firstOrNull { it.name.equals(value, ignoreCase = true) } ?: SYSTEM
    }
}

sealed interface SimPick {
    data class Use(val sim: SimInfo) : SimPick
    data object Ask : SimPick
    data class LockedMissing(val slot: Int?) : SimPick
    data object None : SimPick
}

/**
 * Which SIM a chat sends from. [chatLock], [lastReceived] and [systemDefault] are subscription ids.
 * A missing locked SIM is never swapped for another. [lockedSlot] is only passed back, when the caller knows it.
 */
fun pickSim(
    active: List<SimInfo>,
    chatLock: Int?,
    lastReceived: Int?,
    setting: SimSetting,
    systemDefault: Int?,
    newChat: Boolean,
    lockedSlot: Int? = null,
): SimPick {
    if (active.isEmpty()) return SimPick.None
    fun bySubId(id: Int?) = active.firstOrNull { it.subId == id }

    if (chatLock != null) return bySubId(chatLock)?.let(SimPick::Use) ?: SimPick.LockedMissing(lockedSlot)
    active.singleOrNull()?.let { return SimPick.Use(it) }
    bySubId(lastReceived)?.let { return SimPick.Use(it) }

    if (setting == SimSetting.ASK && newChat) return SimPick.Ask
    val wanted = when (setting) {
        SimSetting.SIM1 -> active.firstOrNull { it.slot == 1 }
        SimSetting.SIM2 -> active.firstOrNull { it.slot == 2 }
        SimSetting.SYSTEM, SimSetting.ASK -> null
    } ?: bySubId(systemDefault)
    if (wanted != null) return SimPick.Use(wanted)
    return if (newChat) SimPick.Ask else SimPick.Use(active.minBy { it.slot })
}
