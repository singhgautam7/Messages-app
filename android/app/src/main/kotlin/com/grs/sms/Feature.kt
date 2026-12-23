package com.grs.sms

import com.grs.sms.data.Derived
import com.grs.sms.system.Due
import io.flutter.plugin.common.BinaryMessenger
import org.json.JSONObject

/** One feature's connections. Each feature owns one object of this kind, and [Graph.features] lists them. */
interface Feature {
    /** Connects or disconnects the feature's channels. */
    fun connect(messenger: BinaryMessenger, on: Boolean) {}

    /** What it works out from messages. */
    val derived: Derived? get() = null

    /** What it wants the one alarm for. */
    val due: Due? get() = null

    /** What the user decided here, for backups and the snapshot. */
    val keep: Keep? get() = null
}

/** Keyed by message fingerprint, sender or parcel key, never by a row id: those change on another phone. */
interface Keep {
    val name: String
    suspend fun save(): JSONObject

    /** Adds to what is there. Safe to repeat. */
    suspend fun restore(saved: JSONObject)
}
