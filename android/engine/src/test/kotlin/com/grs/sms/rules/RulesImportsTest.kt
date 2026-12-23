package com.grs.sms.rules

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** Rules change notifications only: the package can reach nothing that stores or moves a message. */
class RulesImportsTest {
    @Test fun importsNothingThatCanTouchAMessage() {
        val files = File("src/main/kotlin/com/grs/sms/rules").listFiles().orEmpty()
        assertTrue(files.isNotEmpty())
        val allowed = setOf("com.grs.sms.Category", "java.text.Normalizer", "java.util.Locale")
        for (file in files) {
            val text = file.readText()
            val imports = text.lineSequence().filter { it.startsWith("import ") }.map { it.removePrefix("import ").trim() }.toSet()
            assertEquals(file.name, emptySet<String>(), imports - allowed)
            // Nor by a full name.
            assertTrue(file.name, listOf("com.grs.sms.data", "com.grs.sms.store", "androidx.").none { it in text })
        }
    }
}
