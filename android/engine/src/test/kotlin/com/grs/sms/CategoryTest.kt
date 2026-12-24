package com.grs.sms

import org.junit.Assert.assertEquals
import org.junit.Test

class CategoryTest {
    /** Stored ids. Changing one would move people's messages to another chip. */
    @Test
    fun idsNeverChange() = assertEquals(
        listOf(1, 2, 3, 4, 5, 6, 7, 8),
        listOf(Category.PERSONAL, Category.TRANSACTIONS, Category.DELIVERY, Category.OTP, Category.PROMOTIONAL, Category.GOVERNMENT, Category.OTHERS, Category.BILLS).map { it.id },
    )
}

class TestJsonTest {
    @Test
    fun readsTheCorpus() {
        val rows = TestJson.corpus("messages.json")
        assertEquals(438, rows.size)
        assertEquals("m0001", rows[0]["id"])
        assertEquals(listOf("a\"\u0939\n", null, true, 1.5.toBigDecimal()), TestJson.parse("[\"a\\\"\\u0939\\n\", null, true, 1.5]"))
    }
}
