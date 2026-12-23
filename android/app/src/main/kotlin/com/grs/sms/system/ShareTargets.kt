package com.grs.sms.system

import android.content.Context
import android.content.Intent
import androidx.core.app.Person
import androidx.core.content.pm.ShortcutInfoCompat
import androidx.core.content.pm.ShortcutManagerCompat
import androidx.core.graphics.drawable.IconCompat
import com.grs.sms.Category
import com.grs.sms.R
import com.grs.sms.data.Db
import com.grs.sms.data.SenderType
import com.grs.sms.notify.openChat
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.FlowPreview
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.debounce
import kotlinx.coroutines.flow.merge
import kotlinx.coroutines.flow.onStart
import kotlinx.coroutines.launch

/** Recent Personal chats as long-lived sharing shortcuts, for the share sheet and the app's long press. */
class ShareTargets(private val context: Context, private val settings: Settings, private val db: Db) {
    @OptIn(FlowPreview::class)
    fun watch(scope: CoroutineScope, events: Flow<Any>) {
        scope.launch(Dispatchers.IO, CoroutineStart.UNDISPATCHED) {
            merge(events, settings.changes).onStart { emit(Unit) }.debounce(3_000).collect { runCatching { sync() } }
        }
    }

    /** Publishes what should be there now, and takes away the rest. */
    fun sync() {
        val wanted = wanted()
        val published = ShortcutManagerCompat.getDynamicShortcuts(context)
        // Long-lived ones live on in Android's cache after they stop being dynamic.
        val cached = runCatching { ShortcutManagerCompat.getShortcuts(context, ShortcutManagerCompat.FLAG_MATCH_CACHED) }
            .getOrDefault(emptyList())
        val gone = (published + cached).map { it.id }.distinct() - wanted.map { it.id }.toSet()
        if (gone.isNotEmpty()) {
            ShortcutManagerCompat.removeDynamicShortcuts(context, gone)
            ShortcutManagerCompat.removeLongLivedShortcuts(context, gone)
        }
        // Android limits how often they can be set.
        val before = published.sortedBy { it.rank }.map { it.id to it.shortLabel.toString() }
        if (wanted.map { it.id to it.shortLabel.toString() } != before) ShortcutManagerCompat.setDynamicShortcuts(context, wanted)
    }

    private fun wanted(): List<ShortcutInfoCompat> {
        // A chat's name is content: nothing behind the app lock, or with notifications showing nothing.
        val hidden = !settings.bool("privacy.shareTargets") || settings.bool("privacy.appLock") ||
            settings.string("notify.lockScreen") == "nothing"
        if (hidden) return emptyList()
        val chats = db.chats()
        // Archived and blocked chats are not in these, and a deleted one has no summary.
        val rows = chats.pinned(Category.PERSONAL.id, false) +
            chats.page(Category.PERSONAL.id, false, Long.MAX_VALUE, Long.MAX_VALUE, LOOK)
        val most = minOf(MOST, ShortcutManagerCompat.getMaxShortcutCountPerActivity(context))
        return rows.filter { (it.type == SenderType.NUMBER || it.type == SenderType.GROUP) && !it.scam }
            .sortedByDescending { it.lastDate }
            .take(most)
            .mapIndexed { rank, row ->
                val id = id(row.chatId)
                val name = row.contactName ?: row.address.replace("\n", ", ")
                // ponytail: the app's icon for each. Contact photos when someone asks.
                val icon = IconCompat.createWithResource(context, R.mipmap.ic_launcher)
                ShortcutInfoCompat.Builder(context, id)
                    .setShortLabel(name)
                    .setLongLived(true)
                    .setRank(rank)
                    .setIcon(icon)
                    .setPerson(Person.Builder().setName(name).setKey(id).build())
                    .setCategories(setOf(CATEGORY))
                    .setIntent(openChat(context, row.chatId).setAction(Intent.ACTION_VIEW))
                    .build()
            }
    }

    companion object {
        /** As in res/xml/shortcuts.xml. */
        const val CATEGORY = "com.grs.sms.category.SHARE_TARGET"
        private const val MOST = 4
        private const val LOOK = 30

        fun id(chatId: Long) = "chat:$chatId"

        fun chatId(id: String?): Long? = id?.takeIf { it.startsWith("chat:") }?.drop(5)?.toLongOrNull()?.takeIf { it > 0 }
    }
}
