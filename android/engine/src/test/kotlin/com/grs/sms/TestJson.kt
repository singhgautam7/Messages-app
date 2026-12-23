package com.grs.sms

import java.io.File

/** Reads the invented corpora. A few lines here save a test library: objects are maps, arrays are lists. */
class TestJson private constructor(private val s: String) {
    private var i = 0

    private fun ws() { while (i < s.length && s[i].isWhitespace()) i++ }
    private fun eat(c: Char) { ws(); require(s[i] == c) { "expected $c at $i" }; i++ }
    private fun peek(): Char { ws(); return s[i] }

    private fun value(): Any? = when (peek()) {
        '{' -> buildMap {
            eat('{')
            if (peek() == '}') { i++; return@buildMap }
            while (true) {
                val k = string(); eat(':'); put(k, value())
                if (peek() == ',') i++ else { eat('}'); break }
            }
        }
        '[' -> buildList {
            eat('[')
            if (peek() == ']') { i++; return@buildList }
            while (true) { add(value()); if (peek() == ',') i++ else { eat(']'); break } }
        }
        '"' -> string()
        't' -> { i += 4; true }
        'f' -> { i += 5; false }
        'n' -> { i += 4; null }
        else -> { val from = i; while (i < s.length && s[i] in "+-.eE0123456789") i++; s.substring(from, i).toBigDecimal() }
    }

    private fun string(): String {
        eat('"')
        val b = StringBuilder()
        while (s[i] != '"') {
            if (s[i] != '\\') { b.append(s[i++]); continue }
            when (val c = s[++i]) {
                'n' -> b.append('\n'); 't' -> b.append('\t'); 'r' -> b.append('\r'); 'b' -> b.append('\b'); 'f' -> b.append('\u000C')
                'u' -> { b.append(s.substring(i + 1, i + 5).toInt(16).toChar()); i += 4 }
                else -> b.append(c)
            }
            i++
        }
        i++
        return b.toString()
    }

    companion object {
        fun parse(text: String): Any? = TestJson(text).value()

        @Suppress("UNCHECKED_CAST")
        fun corpus(file: String): List<Map<String, Any?>> =
            parse(File(System.getProperty("corpus"), file).readText()) as List<Map<String, Any?>>
    }
}
