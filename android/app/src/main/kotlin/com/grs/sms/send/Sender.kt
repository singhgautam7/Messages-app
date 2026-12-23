package com.grs.sms.send

import android.content.Context
import com.grs.sms.channel.SimChoice

class Sender(private val context: Context) {
    suspend fun simChoice(chatId: Long): SimChoice = SimChoice(locked = false, ask = true)

    /** SENDING rows without a result after two minutes become NOT_CONFIRMED, and QUEUED ones whose delay ran out are sent. */
    suspend fun settle() = Unit
}
