package com.grs.sms.system

import androidx.core.content.pm.ShortcutManagerCompat
import com.grs.sms.data.Fixture
import com.grs.sms.data.Kind
import com.grs.sms.data.SenderFlagEntity
import com.grs.sms.store.StoreRow
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class ShareTargetsTest {
    private val f = Fixture()
    private val settings = Settings(f.context).also { it.resetAll() }
    private val targets = ShareTargets(f.context, settings, f.db)

    private fun labels(): List<String> {
        targets.sync()
        return ShortcutManagerCompat.getDynamicShortcuts(f.context).sortedBy { it.rank }.map { it.shortLabel.toString() }
    }

    @Test fun theFourNewestPeopleAndNothingWhenItShouldBeHidden() = runBlocking {
        for (i in 1..6) {
            f.index.addReceived(StoreRow(Kind.SMS, i.toLong(), "+91980000000$i", "see you at $i", 1_700_000_000_000 + i, box = 1, read = true))
        }
        f.index.addReceived(StoreRow(Kind.SMS, 7, "VM-HDFCBK", "Your statement is ready", 1_700_000_000_100, box = 1, read = true))
        assertEquals(listOf(6, 5, 4, 3).map { "+91980000000$it" }, labels())

        f.index.setBlocked(listOf(f.db.chats().all().single { it.address == "+919800000006" }.senderKey), true)
        assertEquals(listOf(5, 4, 3, 2).map { "+91980000000$it" }, labels())

        for ((key, off, on) in listOf(
            Triple("privacy.shareTargets", false, true),
            Triple("privacy.appLock", true, false),
            Triple("notify.lockScreen", "nothing", "sender"),
        )) {
            settings.set(key, off)
            assertEquals(key, emptyList<String>(), labels())
            settings.set(key, on)
            assertEquals(4, labels().size)
        }
        assertEquals(5L, ShareTargets.chatId(ShareTargets.id(5)))
        assertEquals(null, ShareTargets.chatId("other"))
    }
}
