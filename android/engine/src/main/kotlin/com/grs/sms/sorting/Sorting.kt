package com.grs.sms.sorting

import com.grs.sms.Category

/** What the sorter needs to know about one message. The caller looks the facts up, so this stays pure. */
class SortInput(
    /** As Android gave it. */
    val address: String,
    val body: String,
    val incoming: Boolean,
    val dateMs: Long,
    /** Upper case ISO country of the receiving SIM, or empty. */
    val country: String,
    val isContact: Boolean = false,
    val isGroup: Boolean = false,
    val blocked: Boolean = false,
    /** The user said this sender is not a scam. */
    val notScam: Boolean = false,
    val correction: Category? = null,
    val senderRule: Category? = null,
    /** For a sent message: category of the newest received one in the chat. */
    val chatCategory: Category? = null,
) {
    override fun toString() = "SortInput"
}

/** [rule] is the row number in specs/engine.md, "Sorting order". The flags are read before any rule or correction. */
class Sorted(val category: Category, val rule: Int, val isOtp: Boolean, val scam: Boolean)
