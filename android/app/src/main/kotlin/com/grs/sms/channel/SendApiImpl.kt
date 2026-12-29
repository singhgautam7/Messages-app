package com.grs.sms.channel

import com.grs.sms.notify.OnScreen
import com.grs.sms.send.Sender
import com.grs.sms.system.Sims

class SendApiImpl(private val sender: Sender, private val sims: Sims) : SendApi {
    override fun onScreen(chatId: Long) {
        OnScreen.chat = chatId
    }

    override suspend fun send(clientId: String, chatId: Long, text: String, subId: Long) = sender.send(clientId, chatId, text, subId)
    // Too late to cancel is ok=false with no errorId: channel-api.md has no id for it.
    override suspend fun cancel(messageId: Long) = sender.cancel(messageId)
    override suspend fun retry(messageId: Long, subId: Long) = sender.retry(messageId, subId)
    override suspend fun deleteUnsent(messageId: Long) = sender.deleteUnsent(messageId)
    override suspend fun sims(): List<Sim> = sender.sims().map { it.copy(typed = sims.isTyped(it.subId.toInt(), it.number)) }
    override suspend fun setSimNumber(subId: Long, number: String) = sims.setNumber(subId.toInt(), number)
    override suspend fun lockSim(chatId: Long, subId: Long?): SimChoice = sender.lockSim(chatId, subId)
    override suspend fun count(text: String) = sender.count(text)
}
