package com.grs.sms.delivery

import com.grs.sms.Category
import com.grs.sms.TestJson
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.OffsetDateTime
import kotlin.random.Random

@Suppress("UNCHECKED_CAST")
class PropertyAndSpeedTest {
    private fun scenarios() = TestJson.corpus("delivery_design.json").map { s ->
        (s["messages"] as List<Map<String, Any?>>).mapIndexed { i, m ->
            val sent = OffsetDateTime.parse(m["sent"] as String)
            val category = when (m["category"]) {
                "delivery" -> Category.DELIVERY
                "otp" -> Category.OTP
                "transaction" -> Category.TRANSACTIONS
                else -> Category.OTHERS
            }
            ParcelText(
                i + 1L, m["sender"] as String, m["body"] as String, sent.toInstant().toEpochMilli(), category,
                m["contact"] as Boolean, m["country"] as String, sent.offset.totalSeconds / 60,
            )
        }
    }

    private fun shape(parcels: List<Parcel>) = parcels.map {
        listOf(it.texts, it.status, it.statusMs, it.state, it.linkedBy, it.shop, it.courier, it.item, it.expectedDay,
            it.code, it.returnOf, it.sameOrderAs, it.maybeSame.sorted(), it.steps.map { s -> s.status to s.texts })
    }

    @Test fun arrivalOrderChangesNothing() {
        val random = Random(7)
        for (texts in scenarios()) {
            val whole = shape(ParcelMatcher.match(texts, emptyList(), at(24)))
            repeat(20) { assertEquals(whole, shape(ParcelMatcher.match(texts.shuffled(random), emptyList(), at(24)))) }
            val fed = ArrayList<ParcelText>()
            var last = emptyList<Parcel>()
            for (t in texts.shuffled(random)) {
                fed += t
                last = ParcelMatcher.match(fed, emptyList(), at(24))
            }
            assertEquals(whole, shape(last))
        }
    }

    @Test fun twoThousandTextsUnderHalfASecond() {
        val shops = listOf("LUMORA", "ZARIKA", "MEGHKT", "TIKONA", "NRDWCK")
        val words = listOf("shipped", "in transit", "out for delivery", "delivered")
        val texts = List(2000) { i ->
            val body = when (i % 3) {
                0 -> "Your order AB-${10000 + i / 4} is ${words[i % 4]}. Expected by 24 Dec."
                1 -> "Parcel AWB ZZ${100000000 + i / 2} from Lumora ${words[i % 4]}"
                else -> "Your order is ${words[i % 4]} today"
            }
            sms(body, "VM-${shops[i % 5]}-S", at(1) + i * 600_000L)
        }
        ParcelMatcher.match(texts.take(200), emptyList(), at(23))
        val ms = (1..3).minOf { timed { ParcelMatcher.match(texts, emptyList(), at(23)) } }
        println("2000 texts: $ms ms")
        assertTrue("$ms ms", ms < 500)
    }

    @Test fun hostileTextUnder50Ms() {
        val bodies = listOf(
            "a".repeat(10_000), "A1-".repeat(3_400), "delivered ".repeat(1_000), "out for ".repeat(1_300),
            "Your Order ".repeat(900), "1/".repeat(5_000), "डिलीवरी ".repeat(1_200), "https://track/" + "/A1".repeat(3_000),
        )
        for (body in bodies) ParcelMatcher.match(listOf(sms(body)), emptyList(), at(23))
        for (body in bodies) {
            val ms = (1..3).minOf { timed { ParcelMatcher.match(listOf(sms(body)), emptyList(), at(23)) } }
            assertTrue("$ms ms for ${body.take(20)}", ms < 50)
        }
    }

    private fun timed(block: () -> Unit): Long {
        val from = System.nanoTime()
        block()
        return (System.nanoTime() - from) / 1_000_000
    }
}
