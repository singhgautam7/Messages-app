package com.grs.sms.rules

import android.app.Notification
import android.app.NotificationManager
import android.database.sqlite.SQLiteDatabase
import android.view.View
import android.view.ViewGroup
import android.widget.TextView
import com.grs.sms.Category
import com.grs.sms.notify.MoneyLine
import com.grs.sms.notify.Notifier
import com.grs.sms.notify.ParcelLine
import com.grs.sms.notify.Post
import com.grs.sms.receive.Harness
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class RulesTest {
    private val h = Harness()
    private val manager = h.context.getSystemService(NotificationManager::class.java)
    private val store = RuleStore(h.context, h.f.db, h.f.contacts.keyOf, { "IN" }, money = { _, _, _ -> money })
    private val money = MoneyLine("₹12,480", false, "Northway", "XX4821", "card bill", 1_248_000, "INR")
    private val bank = "Rs.12,480.00 debited from A/c XX4821 towards credit card XX2291."
    private val notifier = Notifier(h.context, h.settings, money = { _, _, _ -> money })

    private fun add(rule: Rule, name: String? = null) = store.save(SavedRule(rule, name)).rule

    private fun receive(body: String, sender: String = "+919800000001", at: Long = h.f.clock) =
        with(h) { receiver(rule = store::outcome).receive(sms(sender, body, at)) }

    /** Every row of every table, as text. */
    private fun dump(db: SQLiteDatabase, skip: Set<String>): String {
        val tables = db.rawQuery("SELECT name FROM sqlite_master WHERE type='table'", null).use { c ->
            buildList { while (c.moveToNext()) add(c.getString(0)) }
        }
        return (tables - skip).sorted().joinToString("\n") { table ->
            db.rawQuery("SELECT * FROM `$table`", null).use { c ->
                table + buildList { while (c.moveToNext()) add((0 until c.columnCount).joinToString("|") { if (c.getType(it) == 4) "blob" else c.getString(it).orEmpty() }) }.sorted()
            }
        }
    }

    /** The proof of "rules change notifications only": the same messages leave the same data behind, with and without them. */
    @Test fun noRuleWritesAnythingButNotifications() {
        val texts = listOf("see you", bank, "123456 is your OTP", "big sale today")
        fun run(withRules: Boolean): String {
            val other = Harness()
            val rules = RuleStore(other.context, other.f.db, other.f.contacts.keyOf, { "IN" }, money = { _, _, _ -> money })
            if (withRules) Style.entries.forEachIndexed { i, style ->
                rules.save(SavedRule(Rule(text = listOf("see", "debited", "OTP", "sale", "you")[i], style = style, note = "n")))
            }
            texts.forEachIndexed { i, t -> with(other) { receiver(rule = rules::outcome).receive(sms("+91980000000$i", t, f.clock + i)) } }
            val db = other.f.db.openHelper.writableDatabase
            val index = db.query("SELECT name FROM sqlite_master WHERE type='table'").use { c -> buildList { while (c.moveToNext()) add(c.getString(0)) } }
                .filterNot { it == "notification_rule" || it.startsWith("sqlite") || it.startsWith("android") || it.startsWith("room") || it.startsWith("message_fts_") }
                .joinToString("\n") { t ->
                    db.query("SELECT * FROM `$t`").use { c ->
                        t + buildList { while (c.moveToNext()) add((0 until c.columnCount).joinToString("|") { c.getString(it).orEmpty() }) }.sorted()
                    }
                }
            return index + dump(other.f.fake.db, emptySet())
        }
        assertEquals(run(false), run(true))
    }

    @Test fun aLoudRulePassesAMutedChatAndUsesItsOwnChannel() {
        receive("one")
        val chat = h.f.db.chats().all().single()
        h.f.db.chats().update(chat.copy(mutedUntil = -1))
        h.notifier.withdraw(h.shown.single().tag)
        receive("two", at = h.f.clock + 1)
        assertEquals(0, h.shown.size)
        add(Rule(sender = chat.senderKey, style = Style.LOUD))
        receive("three", at = h.f.clock + 2)
        assertTrue(h.only.channelId.startsWith("rule:"))
    }

    @Test fun dontNotifyIsSilenceAndAFailingRuleIsNot() {
        add(Rule(text = "sale", style = Style.NONE))
        receive("big sale")
        assertEquals(0, h.shown.size)
        assertEquals(1, h.stored())
        with(h) { receiver(rule = { _, _ -> error("x") }).receive(sms("+919800000001", "big sale", f.clock + 1)) }
        assertEquals("big sale", h.text(h.only))
    }

    @Test fun aNewSoundMakesANewChannelAndTheRuleTakesItsChannelsWithIt() {
        fun ids() = manager.notificationChannels.map { it.id }.filter { it.startsWith("rule:") }
        val rule = add(Rule(style = Style.NORMAL, sound = "content://a"), "Northway Bank")
        val first = ids().single()
        assertEquals("Rule: Northway Bank", manager.getNotificationChannel(first).name.toString())
        store.save(SavedRule(rule.copy(sound = "content://b")))
        assertTrue(ids().single() != first)
        store.delete(rule.id)
        assertTrue(ids().isEmpty())
    }

    @Test fun orderAndRestore() {
        val a = add(Rule(text = "a"))
        val b = add(Rule(text = "b"))
        store.reorder(listOf(b.id, a.id))
        assertEquals(listOf("b", "a"), store.list().map { it.rule.text })
        // Undo puts it back where it was.
        val saved = store.list().first()
        store.delete(b.id)
        store.save(saved, 0)
        assertEquals(listOf("b", "a"), store.list().map { it.rule.text })
    }

    private fun words(view: View): List<String> = when (view) {
        is ViewGroup -> if (view.visibility != View.VISIBLE) emptyList() else (0 until view.childCount).flatMap { words(view.getChildAt(it)) }
        is TextView -> if (view.visibility != View.VISIBLE) emptyList() else listOf(view.text.toString())
        else -> emptyList()
    }

    @Suppress("DEPRECATION")
    private fun big(n: Notification) = words(n.bigContentView.apply(h.context, null))

    @Test fun theCustomLayoutsInflateAndHoldTheWholeMessage() {
        val long = "482913 is your OTP. " + "Do not share it. ".repeat(20)
        notifier.post(Post(Category.OTP, "VM-BLUKRT", "VM-BLUKRT", long, 1, ref = 2, isOtp = true))
        assertTrue(long in big(h.only))
        assertEquals(listOf("4", "8", "2", "9", "1", "3"), big(h.only).filter { it.length == 1 })
        h.notifier.withdraw(h.shown.single().tag)

        notifier.post(Post(Category.TRANSACTIONS, "Northway", "Northway", bank, 1, ref = 4, rule = Outcome(1, Style.NORMAL, null, true, "Check this")))
        assertTrue(big(h.only).containsAll(listOf("−₹12,480", "Check this", bank)))
        assertEquals("−₹12,480 to card bill", h.title(h.only))
        h.notifier.withdraw(h.shown.single().tag)

        // Its parcel takes the plain one over, and nothing on a locked phone names the code or the tracking ID.
        notifier.post(Post(Category.DELIVERY, "SwiftEx", "SwiftEx", "Out for delivery. Code 7314", 1, ref = 6))
        notifier.parcel(9, ParcelLine(9, "Desk lamp", "Out for delivery", "SW00098811", "today", 5, code = "7314", ref = 6, address = "SwiftEx", body = "Out. Code 7314"), false)
        assertEquals("parcel:9", h.shown.single().tag)
        assertTrue(big(h.only).containsAll(listOf("7314", "SW00098811", "Out. Code 7314")))
        val locked = listOf(Notification.EXTRA_TITLE, Notification.EXTRA_TEXT).joinToString { h.only.publicVersion.extras.getCharSequence(it).toString() }
        assertFalse("7314" in locked || "SW00098811" in locked)
    }

    @Test fun aLayoutThatFailsLeavesThePlainTemplate() {
        val broken = Notifier(h.context, h.settings, money = { _, _, _ -> error("x") })
        broken.post(Post(Category.TRANSACTIONS, "Northway", "Northway", bank, 1, ref = 4))
        assertNull(h.only.contentView)
        assertEquals(bank, h.text(h.only))
    }
}
