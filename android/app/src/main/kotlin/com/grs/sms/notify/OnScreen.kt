package com.grs.sms.notify

/** The chat the user is looking at, so a failed send there posts no notification. */
object OnScreen {
    /** 0: none. Told by the chat page. */
    @Volatile var chat = 0L

    @Volatile var foreground = false

    // ponytail: a page pushed over the chat, such as its details, still counts as the chat.
    fun shows(chatId: Long) = foreground && chatId > 0 && chat == chatId
}
