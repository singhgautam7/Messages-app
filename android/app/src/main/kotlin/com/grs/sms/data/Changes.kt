package com.grs.sms.data

import com.grs.sms.channel.Chip
import com.grs.sms.channel.ChatsEvent
import com.grs.sms.channel.EngineEvent
import com.grs.sms.channel.ImportEvent
import com.grs.sms.channel.ThreadEvent
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.channels.BufferOverflow
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.asSharedFlow
import kotlinx.coroutines.launch

/** What changed, never the content. */
class Changes(private val scope: CoroutineScope, private val gatherMs: Long = 100) {
    private val flow = MutableSharedFlow<EngineEvent>(extraBufferCapacity = 256, onBufferOverflow = BufferOverflow.DROP_OLDEST)
    val events: SharedFlow<EngineEvent> = flow.asSharedFlow()

    private val chatIds = LinkedHashSet<Long>()
    private val chips = sortedSetOf<Int>()
    private var everything = false
    private var pending = false

    /** An empty [ids] means everything. */
    @Synchronized
    fun chats(ids: Collection<Long>, categories: Collection<Int>) {
        if (ids.isEmpty()) everything = true
        chatIds += ids
        chips += categories
        if (pending) return
        pending = true
        scope.launch {
            delay(gatherMs)
            flow.tryEmit(take())
        }
    }

    @Synchronized
    private fun take(): ChatsEvent {
        val event = ChatsEvent(
            if (everything) emptyList() else chatIds.toList(),
            chips.mapNotNull { Chip.ofRaw(it) },
        )
        chatIds.clear()
        chips.clear()
        everything = false
        pending = false
        return event
    }

    fun thread(chatId: Long, messageIds: List<Long>) {
        flow.tryEmit(ThreadEvent(chatId, messageIds))
    }

    fun importing(done: Int, total: Int) {
        flow.tryEmit(ImportEvent(done.toLong(), total.toLong()))
    }
}
