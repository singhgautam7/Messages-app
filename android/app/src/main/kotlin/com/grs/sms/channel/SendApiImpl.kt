package com.grs.sms.channel

import com.grs.sms.send.Sender

class SendApiImpl(private val sender: Sender) : SendApi {
    override suspend fun send(clientId: String, chatId: Long, text: String, subId: Long) = Result(ok = false)
    override suspend fun cancel(messageId: Long) = Result(ok = false)
    override suspend fun retry(messageId: Long, subId: Long) = Result(ok = false)
    override suspend fun deleteUnsent(messageId: Long) = Result(ok = false)
    override suspend fun sims(): List<Sim> = emptyList()
    override suspend fun lockSim(chatId: Long, subId: Long?): SimChoice = sender.simChoice(chatId)
    override suspend fun count(text: String) = PartCount(parts = 1, left = 160, unicode = false)
}
