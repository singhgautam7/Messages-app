package com.grs.sms.safety

import android.util.AtomicFile
import com.grs.sms.Keep
import java.io.File
import org.json.JSONObject

/**
 * Every keep in one small file in app storage, for when Room's database is found corrupt or was made new.
 * The database says nothing when that happens, so a mark in it does: without the mark it is new.
 */
class Snapshot(
    file: File,
    private val keeps: () -> List<Keep>,
    private val marked: () -> Boolean,
    private val mark: () -> Unit,
    /** Chats to pin and archive exist only after the import. */
    private val imported: () -> Boolean,
) {
    private val file = AtomicFile(file)

    suspend fun sync() {
        if (!marked()) {
            read()?.let { saved -> for (keep in keeps()) saved.optJSONObject(keep.name)?.let { keep.restore(it) } }
            // Until then nothing is written over the file.
            if (!imported()) return
            mark()
        }
        write()
    }

    private fun read(): JSONObject? = runCatching { JSONObject(String(file.readFully())) }.getOrNull()

    private suspend fun write() {
        val all = JSONObject()
        for (keep in keeps()) all.put(keep.name, keep.save())
        val bytes = all.toString().toByteArray()
        if (runCatching { file.readFully().contentEquals(bytes) }.getOrDefault(false)) return
        val out = file.startWrite()
        try {
            out.write(bytes)
            file.finishWrite(out)
        } catch (e: Exception) {
            file.failWrite(out)
        }
    }
}
