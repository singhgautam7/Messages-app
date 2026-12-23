package com.grs.sms.system

import android.content.Intent
import android.net.Uri
import com.grs.sms.channel.Launch
import kotlin.coroutines.cancellation.CancellationException

/**
 * What an intent asks the app to open. Any app can send one, so everything is checked and nothing throws.
 * Text from a link only fills the composer.
 */
class LaunchParser(private val chatFor: suspend (List<String>) -> Long) {
    suspend fun parse(intent: Intent?): Launch? = try {
        intent?.let { read(it) }
    } catch (e: CancellationException) {
        throw e
    } catch (e: Exception) {
        null
    }

    private suspend fun read(intent: Intent): Launch? {
        val uri = intent.data
        if (uri?.scheme?.lowercase() in SCHEMES) return link(uri!!, intent.getStringExtra("sms_body"))
        val chatId = intent.getLongExtra(EXTRA_CHAT_ID, 0).takeIf { it > 0 } ?: return null
        return Launch(chatId = chatId, messageId = intent.getLongExtra(EXTRA_MESSAGE_ID, 0).takeIf { it > 0 })
    }

    private suspend fun link(uri: Uri, extraBody: String?): Launch? {
        // Split while still encoded, so an encoded `?`, `,` or `&` stays part of its value.
        val rest = uri.encodedSchemeSpecificPart.orEmpty().take(MAX_LINK)
        val addresses = rest.substringBefore('?').trimStart('/').split(',', ';')
            .map { part -> Uri.decode(part).filterNot { it.isISOControl() }.trim() }
            .filter { it.isNotEmpty() && it.length <= MAX_ADDRESS }
            .distinct()
            .take(MAX_ADDRESSES)
        val body = rest.substringAfter('?', "").split('&')
            .firstOrNull { it.substringBefore('=').equals("body", ignoreCase = true) && '=' in it }
            ?.let { Uri.decode(it.substringAfter('=')) }
        val text = (body ?: extraBody)?.take(MAX_TEXT)?.ifEmpty { null }
        if (addresses.isEmpty() && text == null) return null
        return Launch(chatId = if (addresses.isEmpty()) null else chatFor(addresses), text = text)
    }

    companion object {
        const val EXTRA_CHAT_ID = "chatId"
        const val EXTRA_MESSAGE_ID = "messageId"
        private val SCHEMES = setOf("sms", "smsto", "mms", "mmsto")
        private const val MAX_LINK = 20_000
        private const val MAX_TEXT = 5_000
        private const val MAX_ADDRESS = 64
        private const val MAX_ADDRESSES = 100
    }
}
