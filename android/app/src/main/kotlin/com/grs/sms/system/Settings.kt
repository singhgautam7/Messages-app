package com.grs.sms.system

import android.content.Context
import com.grs.sms.BuildConfig
import kotlinx.coroutines.channels.BufferOverflow
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.SharedFlow
import org.json.JSONArray
import org.json.JSONObject

/**
 * The `"store": "engine"` rows of assets/settings.json. Usable from a cold receiver: nothing is read
 * until the first call. Values are Boolean, Int, String or, for an order, a List of String.
 */
class Settings(private val context: Context) {
    private class Row(
        val type: String,
        val default: Any,
        val options: List<Any>,
        val min: Int,
        val max: Int,
        val step: Int,
        val maxLength: Int,
    ) {
        /** The value as it is stored, or null when the row does not allow it. */
        fun accept(value: Any?): Any? {
            // Dart integers arrive as Long.
            val v = if (value is Long && value in Int.MIN_VALUE..Int.MAX_VALUE) value.toInt() else value
            return when (type) {
                "toggle" -> v as? Boolean
                "choice" -> v?.takeIf { it in options }
                "text" -> (v as? String)?.takeIf { it.length <= maxLength }
                "order" -> order(v)
                // A time is minutes after midnight.
                else -> (v as? Int)?.takeIf { it in min..max && (it - min) % step == 0 }
            }
        }

        /** Every option once, in any order, hidden ones written "-name", at least one shown. */
        private fun order(v: Any?): List<String>? {
            val list = when (v) {
                is List<*> -> v
                is JSONArray -> List(v.length()) { v.opt(it) }
                else -> return null
            }
            val names = list.filterIsInstance<String>()
            return names.takeIf {
                it.size == list.size && it.size == options.size && it.map { n -> n.removePrefix("-") }.toSet<Any>() == options.toSet() &&
                    it.any { n -> !n.startsWith("-") }
            }
        }
    }

    private val rows: Map<String, Row> by lazy {
        val json = context.assets.open(ASSET).bufferedReader().use { it.readText() }
        val all = JSONArray(json)
        buildMap {
            for (i in 0 until all.length()) {
                val o = all.getJSONObject(i)
                if (o.optString("store") == "engine" && o.has("default")) put(o.getString("key"), row(o))
            }
        }
    }

    private fun row(o: JSONObject): Row {
        val type = o.getString("type")
        val options = o.optJSONArray("options")
        val time = type == "time"
        return Row(
            type = type,
            default = if (type == "order") o.getJSONArray("default").let { a -> List(a.length()) { a.getString(it) } } else o.get("default"),
            options = List(options?.length() ?: 0) { options!!.getJSONObject(it).get("v") },
            min = o.optInt("min", if (time) 0 else Int.MIN_VALUE),
            max = o.optInt("max", if (time) 24 * 60 - 1 else Int.MAX_VALUE),
            step = o.optInt("step", 1).coerceAtLeast(1),
            maxLength = o.optInt("maxLength", Int.MAX_VALUE),
        )
    }

    private val prefs by lazy { context.getSharedPreferences("engine_settings", Context.MODE_PRIVATE) }

    private val _changes = MutableSharedFlow<String>(extraBufferCapacity = 64, onBufferOverflow = BufferOverflow.DROP_OLDEST)

    /** The key of every value that changed. */
    val changes: SharedFlow<String> = _changes

    fun bool(key: String): Boolean = get(key) ?: false
    fun int(key: String): Int = get(key) ?: 0
    fun string(key: String): String = get(key) ?: ""

    /** The shown options of an order, in order. */
    fun order(key: String): List<String> = get<List<String>>(key).orEmpty().filterNot { it.startsWith("-") }

    private inline fun <reified T : Any> get(key: String): T? {
        val row = rows[key]
        val value = row?.let { value(key, it) as? T }
        if (value == null && BuildConfig.DEBUG) throw IllegalArgumentException("No ${T::class.simpleName} setting $key")
        return value
    }

    private fun value(key: String, row: Row): Any {
        val saved = prefs.all[key]
        // An order is kept as one string.
        return row.accept(if (row.type == "order") (saved as? String)?.split(",") else saved) ?: row.default
    }

    fun getAll(): Map<String, Any> = rows.mapValues { (key, row) -> value(key, row) }

    /** False when the key is unknown or the value does not fit. Saved when it returns. */
    fun set(key: String, value: Any?): Boolean {
        val v = rows[key]?.accept(value) ?: return false
        val edit = prefs.edit()
        when (v) {
            is Boolean -> edit.putBoolean(key, v)
            is Int -> edit.putInt(key, v)
            is String -> edit.putString(key, v)
            is List<*> -> edit.putString(key, v.joinToString(","))
            else -> return false
        }
        if (!edit.commit()) return false
        _changes.tryEmit(key)
        return true
    }

    fun resetAll() {
        val keys = prefs.all.keys.toList()
        prefs.edit().clear().commit()
        keys.forEach { _changes.tryEmit(it) }
    }

    private companion object {
        const val ASSET = "flutter_assets/assets/settings.json"
    }
}
