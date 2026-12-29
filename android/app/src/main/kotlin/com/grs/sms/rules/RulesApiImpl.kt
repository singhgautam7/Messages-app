package com.grs.sms.rules

import android.Manifest
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.media.RingtoneManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import com.grs.sms.Category
import com.grs.sms.Graph
import com.grs.sms.channel.DataEvent
import com.grs.sms.channel.rules.RulesApi
import com.grs.sms.channel.rules.RulesCheck
import com.grs.sms.channel.rules.RulesData
import com.grs.sms.channel.rules.RulesRule
import com.grs.sms.channel.rules.RulesSender
import com.grs.sms.channel.rules.RulesSim
import com.grs.sms.channel.rules.RulesSound
import com.grs.sms.channel.rules.RulesStyle
import com.grs.sms.notify.Notifier
import com.grs.sms.sorting.Senders
import com.grs.sms.system.Consent
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

internal fun fullScreenAllowed(context: Context) = Build.VERSION.SDK_INT < Build.VERSION_CODES.UPSIDE_DOWN_CAKE ||
    context.getSystemService(NotificationManager::class.java).canUseFullScreenIntent()

internal fun SavedRule.toChannel() = with(rule) {
    RulesRule(
        id, on, sender, senderName, chip?.id?.toLong(), text, amountAbove, currency, sim?.toLong(), from?.toLong(), to?.toLong(),
        exceptContacts, keepCodes, RulesStyle.ofRaw(style.ordinal)!!, sound, soundName, vibrate, note,
    )
}

internal fun RulesRule.toSaved() = SavedRule(
    Rule(
        id, on, sender, chip?.let { Category.of(it.toInt()) }, words?.trim()?.ifEmpty { null }, amountAbove, currency, sim?.toInt(),
        fromMinute?.toInt(), toMinute?.toInt(), exceptContacts, keepCodes, Style.entries[style.raw], sound, vibrate, note?.trim()?.ifEmpty { null },
    ),
    senderName,
    soundName,
)

class RulesApiImpl(private val context: Context) : RulesApi {
    private val store get() = RulesFeature.store

    private suspend fun <T> io(block: () -> T): T = withContext(Dispatchers.IO) { block() }

    private fun changed() = Graph.events.tryEmit(DataEvent("rules"))

    override suspend fun load(): RulesData = io {
        RulesData(
            store.list().map { it.toChannel() },
            Graph.sims.active().map { RulesSim(it.subId.toLong(), it.slot.toLong(), it.label) },
            fullScreenAllowed(context),
        )
    }

    override suspend fun save(rule: RulesRule, position: Long?): RulesRule =
        io { store.save(rule.toSaved(), position?.toInt()).toChannel() }.also { changed() }

    override suspend fun reorder(ids: List<Long>) {
        io { store.reorder(ids) }
        changed()
    }

    override suspend fun delete(id: Long) {
        io { store.delete(id) }
        changed()
    }

    override suspend fun silencesCodes(rule: RulesRule): Boolean = RuleMatcher.silencesCodes(rule.toSaved().rule)

    override suspend fun test(rule: RulesRule) = io {
        val r = rule.toSaved().rule
        // A new rule has id 0: its channel is made like any other, and goes with the next save.
        Graph.notifier.test(Outcome(r.id, r.style, r.sound, r.vibrate, r.note))
    }

    override suspend fun pickSound(current: String?): RulesSound? {
        val prompts = Graph.prompts ?: return null
        val phoneDefault = Settings.System.DEFAULT_NOTIFICATION_URI
        val result = withContext(Dispatchers.Main) {
            prompts.result(
                Intent(RingtoneManager.ACTION_RINGTONE_PICKER)
                    .putExtra(RingtoneManager.EXTRA_RINGTONE_TYPE, RingtoneManager.TYPE_NOTIFICATION)
                    .putExtra(RingtoneManager.EXTRA_RINGTONE_SHOW_DEFAULT, true)
                    .putExtra(RingtoneManager.EXTRA_RINGTONE_SHOW_SILENT, true)
                    .putExtra(RingtoneManager.EXTRA_RINGTONE_DEFAULT_URI, phoneDefault)
                    .putExtra(
                        RingtoneManager.EXTRA_RINGTONE_EXISTING_URI,
                        when (current) {
                            null -> phoneDefault
                            "" -> null
                            else -> Uri.parse(current)
                        },
                    ),
            )
        } ?: return null
        @Suppress("DEPRECATION")
        val uri = result.getParcelableExtra<Uri>(RingtoneManager.EXTRA_RINGTONE_PICKED_URI)
        return when (uri) {
            null -> RulesSound("", null)
            phoneDefault -> RulesSound(null, null)
            else -> RulesSound(uri.toString(), io { RingtoneManager.getRingtone(context, uri)?.getTitle(context) })
        }
    }

    override suspend fun sender(chatId: Long): RulesSender? = io {
        val chat = Graph.db.chats().byId(chatId) ?: return@io null
        // A business has one name behind many headers (VM-, AD-), so a rule holds the name.
        val key = if (Senders.type(chat.address) == Senders.Type.LETTERS) {
            Senders.header(chat.address, Graph.sims.countryIso(chat.lastSubId)).name.uppercase()
        } else {
            chat.senderKey
        }
        RulesSender(key, chat.contactName ?: chat.address)
    }

    override suspend fun check(): RulesCheck = io {
        val manager = context.getSystemService(NotificationManager::class.java)
        val kinds = Category.entries.map { Notifier.channel(it) }
        Graph.notifier.channels()
        RulesCheck(
            manager.areNotificationsEnabled() && !Consent.declined(context, Manifest.permission.POST_NOTIFICATIONS),
            Graph.role.held(),
            kinds.filterNot { Graph.settings.bool("notify.$it") },
            kinds.filter { manager.getNotificationChannel(it)?.importance == NotificationManager.IMPORTANCE_NONE },
            Graph.alarms.exactAllowed(),
            fullScreenAllowed(context),
        )
    }
}
