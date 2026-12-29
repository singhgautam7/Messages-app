package com.grs.sms.compose

import android.content.ClipData
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.ImageDecoder
import android.graphics.PixelFormat
import android.graphics.PorterDuff
import android.media.MediaMetadataRetriever
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.ContactsContract
import android.provider.ContactsContract.CommonDataKinds.Phone
import com.grs.sms.channel.compose.ComposeContact
import com.grs.sms.channel.compose.ComposeNumber
import android.provider.MediaStore
import android.provider.OpenableColumns
import android.webkit.MimeTypeMap
import androidx.core.content.FileProvider
import com.grs.sms.channel.compose.ComposeFile
import com.grs.sms.data.Db
import com.grs.sms.data.Kind
import com.grs.sms.mms.MmsLimits
import com.grs.sms.mms.Pdu
import com.grs.sms.store.SmsStore
import com.grs.sms.store.StorePart
import java.io.ByteArrayOutputStream
import java.io.File
import java.util.Locale

/**
 * The longest side and JPEG quality that fit [maxBytes]: quality first, then size. Null when even a tiny picture is
 * too big.
 */
internal fun fit(maxBytes: Int, maxSide: Int, encode: (side: Int, quality: Int) -> ByteArray): ByteArray? {
    var side = maxSide
    while (side >= 160) {
        for (quality in intArrayOf(90, 75, 60, 45)) {
            val bytes = encode(side, quality)
            if (bytes.size <= maxBytes) return bytes
        }
        side = side * 3 / 4
    }
    return null
}

/** `300 KB`, `1.2 MB`. */
internal fun sizeWords(bytes: Int): String =
    if (bytes >= 1_000_000) String.format(Locale.US, "%.1f MB", bytes / 1_048_576.0) else "${bytes / 1024} KB"

/** Room left for the headers and the words in a picture message. */
internal const val OVERHEAD = 3 * 1024

/** Files on their way to and from picture messages. Everything here blocks: never the main thread. */
class Media(private val context: Context, private val db: Db, private val store: SmsStore) {
    private val resolver get() = context.contentResolver
    private val dir get() = File(context.cacheDir, "compose")

    /** A new folder per file, so names are kept and never clash. */
    fun target(name: String): File {
        val safe = name.substringAfterLast('/').substringAfterLast('\\').takeLast(80).trimStart('.').ifEmpty { "file" }
        val folder = File(dir, "${System.currentTimeMillis()}-${System.nanoTime() % 1_000_000}").apply { mkdirs() }
        return File(folder, safe)
    }

    /** Yesterday's leftovers. */
    fun clean(nowMs: Long = System.currentTimeMillis()) {
        dir.listFiles()?.filter { nowMs - it.lastModified() > 86_400_000 }?.forEach { it.deleteRecursively() }
    }

    fun uri(file: File): Uri = FileProvider.getUriForFile(context, "${context.packageName}.mms", file)

    private fun mimeOf(name: String) =
        MimeTypeMap.getSingleton().getMimeTypeFromExtension(name.substringAfterLast('.', "").lowercase()) ?: "application/octet-stream"

    fun file(file: File, mime: String = mimeOf(file.name)) = ComposeFile(file.path, mime, file.name, file.length())

    /**
     * A copy of [source] that fits a message. Pictures are made smaller, everything else is refused (null) when too
     * big. [pictureSize] is `mms.pictureSize`.
     */
    fun prepare(source: Uri, limits: MmsLimits, pictureSize: String, typed: String? = null): ComposeFile? {
        val mime = (typed ?: resolver.getType(source) ?: mimeOf(source.lastPathSegment.orEmpty())).lowercase()
        var name = displayName(source) ?: source.lastPathSegment?.substringAfterLast('/') ?: "file"
        if ('.' !in name) MimeTypeMap.getSingleton().getExtensionFromMimeType(mime)?.let { name = "$name.$it" }
        val max = limits.maxBytes - OVERHEAD
        // A GIF that fits keeps moving.
        if (mime.startsWith("image/") && mime != "image/gif") return picture(source, name, limits, pictureSize, max)
        val out = target(name)
        if (copy(source, out, max)) return file(out, mime)
        out.delete()
        return if (mime == "image/gif") picture(source, name, limits, pictureSize, max) else null
    }

    private fun picture(source: Uri, name: String, limits: MmsLimits, pictureSize: String, max: Int): ComposeFile? {
        val (share, side) = when (pictureSize) {
            "smaller" -> 2 to 1280
            "smallest" -> 4 to 640
            else -> 1 to 2048
        }
        val bytes = shrink(source, max / share, minOf(side, maxOf(limits.maxWidth, limits.maxHeight))) ?: return null
        val out = target(name.substringBeforeLast('.') + ".jpg")
        out.writeBytes(bytes)
        return file(out, "image/jpeg")
    }

    /** Never decodes more than [maxSide] by [maxSide], whatever the file claims. */
    fun shrink(source: Uri, maxBytes: Int, maxSide: Int): ByteArray? = try {
        var bitmap: Bitmap? = null
        var decoded = 0
        val result = fit(maxBytes, maxSide) { side, quality ->
            if (decoded != side) {
                bitmap?.recycle()
                bitmap = ImageDecoder.decodeBitmap(ImageDecoder.createSource(resolver, source)) { decoder, header, _ ->
                    val w = header.size.width
                    val h = header.size.height
                    require(w > 0 && h > 0 && w.toLong() * h <= 200_000_000L)
                    decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
                    val scale = side.toDouble() / maxOf(w, h)
                    if (scale < 1) decoder.setTargetSize((w * scale).toInt().coerceAtLeast(1), (h * scale).toInt().coerceAtLeast(1))
                    // JPEG has no see-through: white, not black.
                    decoder.setPostProcessor { canvas -> canvas.drawColor(Color.WHITE, PorterDuff.Mode.DST_OVER); PixelFormat.OPAQUE }
                }
                decoded = side
            }
            ByteArrayOutputStream().also { bitmap!!.compress(Bitmap.CompressFormat.JPEG, quality, it) }.toByteArray()
        }
        bitmap?.recycle()
        result
    } catch (e: Exception) {
        null
    } catch (e: OutOfMemoryError) {
        null
    }

    /** False when it is larger than [max] or can't be read. */
    private fun copy(source: Uri, out: File, max: Int): Boolean = runCatching {
        resolver.openInputStream(source)!!.use { input ->
            out.outputStream().use { output ->
                val buffer = ByteArray(16 * 1024)
                var total = 0L
                while (true) {
                    val n = input.read(buffer)
                    if (n < 0) return@use true
                    total += n
                    if (total > max) return@use false
                    output.write(buffer, 0, n)
                }
                @Suppress("UNREACHABLE_CODE") true
            }
        }
    }.getOrDefault(false)

    private fun displayName(uri: Uri): String? = runCatching {
        resolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { if (it.moveToFirst()) it.getString(0) else null }
    }.getOrNull()

    /**
     * The parts to send. When together they are over the limit, the pictures share what the rest leaves.
     * Null when that is not enough.
     */
    fun parts(files: List<File>, textBytes: Int, limits: MmsLimits): List<Pdu.Part>? {
        val max = limits.maxBytes - OVERHEAD - textBytes
        val pictures = files.filter { mimeOf(it.name).startsWith("image/") }
        val rest = files.filter { it !in pictures }.sumOf { it.length() }
        val over = files.sumOf { it.length() } > max
        val share = if (pictures.isEmpty()) 0 else ((max - rest) / pictures.size).toInt()
        if (over && (pictures.isEmpty() || share <= 0)) return null
        return files.map { f ->
            var mime = mimeOf(f.name)
            var name = f.name
            val bytes = if (over && f in pictures) {
                mime = "image/jpeg"
                name = name.substringBeforeLast('.') + ".jpg"
                shrink(Uri.fromFile(f), share, 2048) ?: return null
            } else {
                f.readBytes()
            }
            Pdu.Part(mime, name, null, bytes)
        }
    }

    // ── what is already in a message ──

    private fun partUri(partId: Long): Uri = Uri.parse("content://mms/part/$partId")

    private fun partsOf(messageId: Long): Pair<Long, List<StorePart>>? {
        val message = db.messages().byId(messageId)?.takeIf { it.kind == Kind.MMS } ?: return null
        return message.fingerprint to store.parts(message.providerId).orNull().orEmpty()
    }

    /** A copy of one attachment, made once. */
    fun attachment(messageId: Long, partId: Long): Pair<File, String>? {
        val (print, parts) = partsOf(messageId) ?: return null
        val part = parts.firstOrNull { it.partId == partId } ?: return null
        var name = part.name ?: "file$partId"
        if ('.' !in name) MimeTypeMap.getSingleton().getExtensionFromMimeType(part.mime)?.let { name = "$name.$it" }
        val safe = name.substringAfterLast('/').substringAfterLast('\\').takeLast(80).trimStart('.').ifEmpty { "file" }
        // By fingerprint, as Android uses part ids again.
        val out = File(dir, "p${print}_$partId").apply { mkdirs() }.resolve(safe)
        if (!out.exists() && !copy(partUri(partId), out, Int.MAX_VALUE)) {
            out.delete()
            return null
        }
        return out to part.mime
    }

    fun videoFrame(messageId: Long, partId: Long, maxPx: Int): String? {
        val (print, parts) = partsOf(messageId) ?: return null
        if (parts.none { it.partId == partId }) return null
        val out = File(context.cacheDir, "thumbs").apply { mkdirs() }.resolve("v${print}_${partId}_$maxPx.webp")
        if (out.exists()) return out.path
        val reader = MediaMetadataRetriever()
        return try {
            reader.setDataSource(context, partUri(partId))
            val frame = reader.getScaledFrameAtTime(0, MediaMetadataRetriever.OPTION_CLOSEST_SYNC, maxPx, maxPx) ?: return null
            @Suppress("DEPRECATION") // WEBP_LOSSY needs Android 11.
            out.outputStream().use { frame.compress(Bitmap.CompressFormat.WEBP, 85, it) }
            frame.recycle()
            out.path
        } catch (e: Exception) {
            null
        } finally {
            reader.release()
        }
    }

    fun partIds(messageId: Long): List<Long> = partsOf(messageId)?.second?.map { it.partId }.orEmpty()

    /** Into the phone's own folders. No storage permission is needed for files we add. */
    fun save(file: File, mime: String): Boolean {
        val (collection, folder) = when {
            mime.startsWith("image/") -> MediaStore.Images.Media.EXTERNAL_CONTENT_URI to Environment.DIRECTORY_PICTURES
            mime.startsWith("video/") -> MediaStore.Video.Media.EXTERNAL_CONTENT_URI to Environment.DIRECTORY_MOVIES
            mime.startsWith("audio/") -> MediaStore.Audio.Media.EXTERNAL_CONTENT_URI to Environment.DIRECTORY_MUSIC
            else -> MediaStore.Downloads.EXTERNAL_CONTENT_URI to Environment.DIRECTORY_DOWNLOADS
        }
        val values = ContentValues().apply {
            put(MediaStore.MediaColumns.DISPLAY_NAME, file.name)
            put(MediaStore.MediaColumns.MIME_TYPE, mime)
            put(MediaStore.MediaColumns.RELATIVE_PATH, "$folder/Messages")
            put(MediaStore.MediaColumns.IS_PENDING, 1)
        }
        val uri = runCatching { resolver.insert(collection, values) }.getOrNull() ?: return false
        return runCatching {
            resolver.openOutputStream(uri)!!.use { out -> file.inputStream().use { it.copyTo(out) } }
            resolver.update(uri, ContentValues().apply { put(MediaStore.MediaColumns.IS_PENDING, 0) }, null, null)
            true
        }.getOrElse { resolver.delete(uri, null, null); false }
    }

    // ── intents ──

    fun view(file: File, mime: String): Intent = Intent(Intent.ACTION_VIEW)
        // Contact apps import a card from this type.
        .setDataAndType(uri(file), if (mime.equals("text/vcard", true)) "text/x-vcard" else mime)
        .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)

    fun share(file: File, mime: String): Intent {
        val uri = uri(file)
        val send = Intent(Intent.ACTION_SEND).setType(mime).putExtra(Intent.EXTRA_STREAM, uri)
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        send.clipData = ClipData.newRawUri(null, uri)
        return Intent.createChooser(send, null).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
    }

    fun shareText(text: String): Intent =
        Intent.createChooser(Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, text), null)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)

    fun addContact(number: String): Intent = Intent(Intent.ACTION_INSERT_OR_EDIT)
        .setType(ContactsContract.Contacts.CONTENT_ITEM_TYPE)
        .putExtra(ContactsContract.Intents.Insert.PHONE, number)
        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)

    fun contactPicker(): Intent = Intent(Intent.ACTION_PICK, ContactsContract.Contacts.CONTENT_URI)

    /** Name and numbers of a picked contact, the default number first. The same number in two forms (by [keyOf]) is one. */
    fun contact(uri: Uri, keyOf: (String) -> String): ComposeContact? = runCatching {
        val (id, name) = resolver.query(uri, arrayOf(ContactsContract.Contacts._ID, ContactsContract.Contacts.DISPLAY_NAME), null, null, null)
            ?.use { if (it.moveToFirst()) it.getString(0) to it.getString(1).orEmpty() else null } ?: return null
        val numbers = resolver.query(
            Phone.CONTENT_URI, arrayOf(Phone.NUMBER, Phone.TYPE, Phone.LABEL), "${Phone.CONTACT_ID}=?", arrayOf(id),
            "${Phone.IS_SUPER_PRIMARY} DESC",
        )?.use { c ->
            buildList {
                while (c.moveToNext()) {
                    val number = c.getString(0)?.trim()
                    if (number.isNullOrEmpty()) continue
                    add(ComposeNumber(number, Phone.getTypeLabel(context.resources, c.getInt(1), c.getString(2)).toString()))
                }
            }
        }.orEmpty()
        ComposeContact(uri.toString(), name, numbers.distinctBy { keyOf(it.number) })
    }.getOrNull()

    /** The system's picker for [source] (`photos`, `video` or `file`). */
    fun picker(source: String): Intent {
        val type = when (source) { "photos" -> "image/*"; "video" -> "video/*"; else -> "*/*" }
        return when {
            source != "file" && Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU ->
                Intent(MediaStore.ACTION_PICK_IMAGES).setType(type).putExtra(MediaStore.EXTRA_PICK_IMAGES_MAX, 10)
            else -> Intent(Intent.ACTION_OPEN_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType(type)
                .putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true)
        }
    }

    /** The card of a picked contact. */
    fun vcard(contact: Uri): Pair<Uri, String>? = runCatching {
        resolver.query(contact, arrayOf(ContactsContract.Contacts.LOOKUP_KEY, ContactsContract.Contacts.DISPLAY_NAME), null, null, null)?.use {
            if (!it.moveToFirst()) return@use null
            Uri.withAppendedPath(ContactsContract.Contacts.CONTENT_VCARD_URI, it.getString(0)) to "${it.getString(1) ?: "contact"}.vcf"
        }
    }.getOrNull()

    fun prepareCard(contact: Uri, limits: MmsLimits): ComposeFile? {
        val (uri, name) = vcard(contact) ?: return null
        val out = target(name)
        if (!copy(uri, out, limits.maxBytes - OVERHEAD)) {
            out.delete()
            return null
        }
        return file(out, "text/x-vcard")
    }
}
