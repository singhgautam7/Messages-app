package com.grs.sms.channel

import io.flutter.plugin.common.BinaryMessenger

/** Connects every API of pigeons/api.dart. A null one stays unanswered. */
class Channels(
    private val system: SystemApi,
    private val settings: SettingsApi,
    private val events: EventsApi,
    private val chats: ChatsApi?,
    private val thread: ThreadApi?,
    private val send: SendApi?,
) {
    fun setUp(messenger: BinaryMessenger) = connect(messenger, true)

    fun tearDown(messenger: BinaryMessenger) = connect(messenger, false)

    private fun connect(messenger: BinaryMessenger, on: Boolean) {
        SystemApi.setUp(messenger, system.takeIf { on })
        SettingsApi.setUp(messenger, settings.takeIf { on })
        EventsApi.setUp(messenger, events.takeIf { on })
        ChatsApi.setUp(messenger, chats.takeIf { on })
        ThreadApi.setUp(messenger, thread.takeIf { on })
        SendApi.setUp(messenger, send.takeIf { on })
    }
}
