package com.grs.sms.send

import android.telephony.SmsMessage
import java.text.Normalizer

private fun gsm(text: CharSequence) = SmsMessage.calculateLength(text, false)[3] == SmsMessage.ENCODING_7BIT

private val MARKS = Regex("\\p{Mn}+")

private fun simpler(c: Char): String = when (c) {
    '\u2018', '\u2019', '\u201A', '\u2032' -> "'"
    '\u201C', '\u201D', '\u201E', '\u2033' -> "\""
    '\u2013', '\u2014' -> "-"
    '\u2026' -> "..."
    '\u00A0' -> " "
    else -> Normalizer.normalize(c.toString(), Normalizer.Form.NFD).replace(MARKS, "")
}

/** Accented letters and curly quotes as GSM characters, only when the whole text then fits GSM. */
fun plainChars(text: String): String {
    if (gsm(text)) return text
    val out = buildString { for (c in text) if (gsm(c.toString())) append(c) else append(simpler(c)) }
    return if (gsm(out)) out else text
}
