package com.grs.sms.notify

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Test

/** specs/channel-api.md, rule 4: notifications use the words of the Dart table. */
class ErrorWordsTest {
    @Test fun theWordsAreTheDartOnes() {
        val dart = File("../../lib/core/errors/error_table.dart").readText()
        fun unquote(s: String) = s.drop(1).dropLast(1).replace("\\'", "'")
        val quoted = "('(?:\\\\.|[^'\\\\])*'|\"[^\"]*\")"
        val missed = Regex("const _missed = _E\\($quoted").find(dart)!!.groupValues[1]
        val table = dart.substringAfter("const _table = <_E>[").substringBefore("\n];")
        val words = Regex("(?m)^  (?:(_missed)|_E\\($quoted)").findAll(table)
            .map { unquote(if (it.groupValues[1].isNotEmpty()) missed else it.groupValues[2]) }.toList()
        assertEquals(words, ERROR_WORDS)
    }
}
