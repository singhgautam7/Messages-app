package com.grs.sms.sim

import com.grs.sms.sim.SimSetting.ASK
import com.grs.sms.sim.SimSetting.SIM1
import com.grs.sms.sim.SimSetting.SIM2
import com.grs.sms.sim.SimSetting.SYSTEM
import org.junit.Assert.assertEquals
import org.junit.Test

class SimPickerTest {
    private val a = SimInfo(subId = 11, slot = 1, label = "A")
    private val b = SimInfo(subId = 22, slot = 2, label = "B")
    private val two = listOf(b, a) // out of slot order on purpose
    private val useA = SimPick.Use(a)
    private val useB = SimPick.Use(b)

    private class Case(
        val name: String, val want: SimPick, val active: List<SimInfo>, val lock: Int? = null, val last: Int? = null,
        val setting: SimSetting = SYSTEM, val default: Int? = null, val newChat: Boolean = false, val lockedSlot: Int? = null,
    )

    @Test fun table() {
        listOf(
            Case("no sim", SimPick.None, emptyList()),
            Case("no sim beats lock", SimPick.None, emptyList(), lock = 11),
            Case("lock wins over all", useB, two, lock = 22, last = 11, setting = SIM1, default = 11),
            Case("locked sim gone", SimPick.LockedMissing(null), two, lock = 33, last = 11, default = 11),
            Case("locked slot known", SimPick.LockedMissing(2), listOf(a), lock = 22, lockedSlot = 2),
            Case("one sim", useA, listOf(a), last = 22, setting = SIM2, default = 22, newChat = true),
            Case("one sim, ask", useA, listOf(a), setting = ASK, newChat = true),
            Case("one sim, locked to it", useA, listOf(a), lock = 11),
            Case("last received", useB, two, last = 22, setting = SIM1, default = 11),
            Case("last received beats ask", useB, two, last = 22, setting = ASK, newChat = true),
            Case("last gone falls to setting", useB, two, last = 33, setting = SIM2),
            Case("sim1", useA, two, setting = SIM1, default = 22, newChat = true),
            Case("sim2", useB, two, setting = SIM2, default = 11),
            Case("ask new chat", SimPick.Ask, two, setting = ASK, default = 11, newChat = true),
            Case("ask old chat takes default", useB, two, setting = ASK, default = 22),
            Case("ask old chat, no default", useA, two, setting = ASK),
            Case("system default", useB, two, default = 22, newChat = true),
            Case("system asks every time, new", SimPick.Ask, two, default = -1, newChat = true),
            Case("system asks every time, old", useA, two, default = -1),
            Case("system default not present", useA, two, default = 33),
            Case("wanted slot absent takes default", useB, listOf(b, SimInfo(33, 3, "C")), setting = SIM1, default = 22),
        ).forEach {
            assertEquals(it.name, it.want, pickSim(it.active, it.lock, it.last, it.setting, it.default, it.newChat, it.lockedSlot))
        }
    }

    @Test fun settingValues() {
        assertEquals(listOf(SYSTEM, SIM1, SIM2, ASK, SYSTEM), listOf("system", "sim1", "sim2", "ask", "?").map(SimSetting::of))
    }
}
