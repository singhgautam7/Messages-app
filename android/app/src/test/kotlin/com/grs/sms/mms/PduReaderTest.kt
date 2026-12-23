package com.grs.sms.mms

import java.io.ByteArrayOutputStream
import kotlin.random.Random
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.BeforeClass
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34]) // Robolectric needs Java 21 for SDK 36, the build runs 17.
class PduReaderTest {
    private class Wsp {
        private val out = ByteArrayOutputStream()
        fun b(vararg v: Int) = apply { v.forEach { out.write(it) } }
        fun text(s: String) = apply { out.write(s.toByteArray()); out.write(0) }
        fun raw(v: ByteArray) = apply { out.write(v) }
        fun uint(v: Int) = apply {
            for (shift in 28 downTo 7 step 7) if (v ushr shift != 0) out.write((v ushr shift and 0x7f) or 0x80)
            out.write(v and 0x7f)
        }
        /** Value-length, then the value. */
        fun sized(v: ByteArray) = apply { if (v.size < 31) out.write(v.size) else b(31).uint(v.size); raw(v) }
        fun part(type: ByteArray, data: ByteArray) = apply {
            val headers = Wsp().sized(type).bytes()
            uint(headers.size).uint(data.size).raw(headers).raw(data)
        }
        fun bytes(): ByteArray = out.toByteArray()
    }

    private fun from(number: String) = Wsp().b(0x80).text("$number/TYPE=PLMN").bytes()

    private fun notification(location: String = "http://mmsc.example/abc") = Wsp()
        .b(0x8C, 0x82, 0x98).text("T1").b(0x8D, 0x92)
        .b(0x89).sized(from("+919800000000"))
        .b(0x96).text("Hello")
        .b(0x8A, 0x80)
        .b(0x8E, 2, 0x30, 0x39)
        .b(0x88, 6, 0x80, 4, 0x70, 0, 0, 0) // absolute expiry
        .b(0x83).text(location)
        .bytes()

    private val image = ByteArray(300) { it.toByte() }

    private fun retrieved(recipients: Int = 1, parts: Int = 2): ByteArray {
        val w = Wsp().b(0x8C, 0x84, 0x98).text("T2").b(0x8D, 0x92)
            .b(0x85, 4, 0x65, 0, 0, 0)
            .b(0x89).sized(from("+919800000000"))
        repeat(recipients) { w.b(0x97).text("+9198000$it/TYPE=PLMN") }
        w.b(0x96).text("Sub").b(0x84, 0xB3).uint(parts)
        // text/plain; charset=utf-8; name=t.txt
        w.part(Wsp().b(0x83, 0x81, 0xEA, 0x85).text("t.txt").bytes(), "नमस्ते".toByteArray())
        for (i in 1 until parts) w.part(Wsp().b(0x9E, 0x85).text("p$i.jpg").bytes(), image)
        return w.bytes()
    }

    @Test fun notificationRoundTrip() {
        val n = PduReader.parse(notification()) as Pdu.Notification
        assertEquals("http://mmsc.example/abc", n.contentLocation)
        assertEquals("T1", n.transactionId)
        assertEquals("+919800000000", n.from)
        assertEquals(12345, n.size)
        assertEquals(0x70000000L * 1000, n.expiryMs)
        assertEquals("Hello", n.subject)
        assertEquals("Notification", n.toString())
    }

    @Test fun retrievedRoundTrip() {
        val r = PduReader.parse(retrieved()) as Pdu.Retrieved
        assertEquals("+919800000000", r.from)
        assertEquals(listOf("+91980000"), r.to)
        assertEquals(0x65000000L * 1000, r.dateMs)
        assertEquals("Sub", r.subject)
        val (text, picture) = r.parts
        assertEquals("text/plain", text.mime)
        assertEquals("utf-8", text.charset)
        assertEquals("t.txt", text.name)
        assertEquals("नमस्ते", String(text.bytes))
        assertEquals("image/jpeg", picture.mime)
        assertArrayEquals(image, picture.bytes)
        assertEquals("Retrieved", r.toString())
        assertEquals("Part", picture.toString())
    }

    @Test fun otherKinds() {
        val sent = PduReader.parse(Wsp().b(0x8C, 0x81, 0x98).text("T3").b(0x8D, 0x92, 0x92, 0x80).bytes())
        assertEquals(0x80, (sent as Pdu.SendResult).status)
        val report = Wsp().b(0x8C, 0x86, 0x8D, 0x92, 0x8B).text("m1").b(0x97).text("+91980")
            .b(0x85, 4, 0x65, 0, 0, 0, 0x95, 0x81).bytes()
        assertEquals("m1", (PduReader.parse(report) as Pdu.DeliveryReport).messageId)
        val read = Wsp().b(0x8C, 0x88, 0x8D, 0x92, 0x8B).text("m2").b(0x97).text("+91981")
            .b(0x89).sized(from("+91980")).b(0x85, 4, 0x65, 0, 0, 0, 0x9B, 0x80).bytes()
        assertEquals("+91980", (PduReader.parse(read) as Pdu.ReadReport).from)
    }

    @Test fun refusals() {
        assertNull(PduReader.parse(ByteArray(0)))
        assertNull(PduReader.parse(ByteArray(PduReader.MAX_BYTES + 1)))
        assertNull(PduReader.parse(notification("file:///data/x")))
        assertNull(PduReader.parse(retrieved(recipients = 101)))
        assertNull(PduReader.parse(retrieved(parts = 101)))
        assertEquals(100, (PduReader.parse(retrieved(parts = 100)) as Pdu.Retrieved).parts.size)
    }

    @Test fun deepNesting() {
        // multipart/alternative inside itself, far past the parser's limit and past a stack's.
        for (depth in listOf(10, 40, 5000)) {
            var body = Wsp().uint(1).part(Wsp().b(0x83).bytes(), "x".toByteArray()).bytes()
            repeat(depth) { body = Wsp().uint(1).part(Wsp().b(0xA6).bytes(), body).bytes() }
            val pdu = Wsp().b(0x8C, 0x84, 0x8D, 0x92, 0x85, 4, 0x65, 0, 0, 0, 0x84, 0xB3).raw(body).bytes()
            val parsed = PduReader.parse(pdu)
            if (depth > 30) assertNull(parsed)
        }
    }

    @Test(timeout = 20_000) fun mutationsNeverThrowOrHang() {
        val random = Random(20261223)
        val seeds = listOf(notification(), retrieved(), retrieved(recipients = 5, parts = 4))
        var parsed = 0
        repeat(20_000) { i ->
            var b = seeds[i % seeds.size].copyOf()
            repeat(1 + random.nextInt(6)) {
                if (b.isEmpty()) return@repeat
                val at = random.nextInt(b.size)
                when (random.nextInt(5)) {
                    0 -> b[at] = random.nextInt().toByte()
                    1 -> b = b.copyOf(at)
                    2 -> b = b.copyOfRange(0, at) + random.nextBytes(1 + random.nextInt(8)) + b.copyOfRange(at, b.size)
                    3 -> b = b.copyOfRange(0, at) + b.copyOfRange(minOf(b.size, at + 1 + random.nextInt(16)), b.size)
                    else -> b[at] = listOf(0, 31, 127, 128, 255)[random.nextInt(5)].toByte()
                }
            }
            if (PduReader.parse(b) != null) parsed++
        }
        println("fuzz: $parsed of 20000 still parsed")
    }

    companion object {
        /** Android runs without assertions, and they would end loops that only its parser has to end. */
        @BeforeClass @JvmStatic fun assertionsOff() {
            PduReaderTest::class.java.classLoader!!.setPackageAssertionStatus("com.grs.sms.mms.pdu", false)
            assertFalse(com.grs.sms.mms.pdu.PduParser::class.java.desiredAssertionStatus())
        }
    }
}
