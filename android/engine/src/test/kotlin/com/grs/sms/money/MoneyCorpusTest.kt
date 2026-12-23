package com.grs.sms.money

import com.grs.sms.Category
import com.grs.sms.TestJson
import com.grs.sms.sorting.CorpusSenders
import com.grs.sms.sorting.Senders
import org.junit.Assert.assertTrue
import org.junit.BeforeClass
import org.junit.Test
import java.math.BigDecimal
import java.time.LocalDate
import java.time.OffsetDateTime

/** Scores money reading and pairing against a labelled corpus file. Misses are printed only for the files that may be read. */
class MoneyCorpusTest {
    companion object {
        @BeforeClass @JvmStatic fun senders() = CorpusSenders.add()
    }

    private class Score(var right: Int = 0, var total: Int = 0) {
        val percent get() = if (total == 0) 100.0 else 100.0 * right / total
        override fun toString() = "%d/%d %.1f%%".format(right, total, percent)
    }

    private fun score(file: String, show: Boolean, hyphens: Boolean = true): Map<String, Score> {
        val all = TestJson.corpus(file).filter { it["box"] == "inbox" }
        val scores = linkedMapOf<String, Score>()
        val misses = ArrayList<String>()
        fun check(name: String, id: String, ok: Boolean, note: () -> String) {
            val s = scores.getOrPut(name) { Score() }
            s.total++
            if (ok) s.right++ else misses += "$name $id ${note()}"
        }
        val txns = ArrayList<StoredTxn>()
        val read = HashMap<Long, MoneyFacts>()
        all.forEachIndexed { i, m ->
            val sender = m["sender"] as String
            val address = if (hyphens) sender else sender.replace("-", "").uppercase()
            val country = m["country"] as String
            val at = OffsetDateTime.parse(m["time"] as String)
            val category = if (m["category"] == "transaction") Category.TRANSACTIONS else Category.valueOf((m["category"] as String).uppercase())
            val facts = MoneyReader.read(
                MoneyText(address, m["body"] as String, at.toInstant().toEpochMilli(), country, category, scam = m["scam"] == true, zone = at.offset.id),
            ) ?: return@forEachIndexed
            read[i.toLong()] = facts
            txns += StoredTxn(i.toLong(), Senders.key(address, null), Senders.header(address, country).name, at.toInstant().toEpochMilli(), facts)
        }
        val rows = Ledger.rows(txns).associateBy { it.id }
        all.forEachIndexed { i, m ->
            val id = m["id"] as String
            val expected = m["counts_in_totals"] == true
            val row = rows[i.toLong()]
            check("counted", id, (row?.counted == true) == expected) { "want=$expected got=${row?.reason} ${row?.status} | ${m["body"]}" }
            if (m["category"] != "transaction") return@forEachIndexed
            @Suppress("UNCHECKED_CAST")
            val f = m["fields"] as Map<String, Any?>? ?: return@forEachIndexed
            val got = read[i.toLong()]
            fun field(name: String, want: Any?, value: Any?, same: Boolean = want == value) =
                check(name, id, same) { "want=$want got=$value | ${m["body"]}" }
            fun money(v: Any?, currency: String?) = v?.let { BigDecimal(it.toString()).movePointRight(MoneyReader.decimals(currency)).toLong() }
            val currency = f["currency"] as String?
            if (expected) {
                field("amount", money(f["amount"], currency), got?.amount)
                field("direction", f["direction"], got?.direction?.name?.let { if (it == "OUT") "debit" else "credit" })
                field("currency", currency, row?.currency)
                f["account_ending"]?.let { field("ending", it, got?.ending) }
                f["reference"]?.let { field("reference", it, got?.reference) }
                (f["merchant"] as String?)?.let { w ->
                    val g = got?.merchant
                    field("merchant", w, g, g != null && (w.equals(g, true) || w.substringBefore('@').equals(g, true)))
                }
            } else {
                f["amount"]?.let { field("amount, not counted", money(it, currency), got?.amount) }
            }
            f["balance"]?.let { b ->
                val want = money(b, currency)
                field("balance or limit", want, got?.balance ?: got?.limit, got?.balance == want || got?.limit == want)
            }
            if (got?.balance != null) field("limit kept out of balance", false, true, !Regex("(?i)limit[^0-9]{0,12}" + "[0-9]").containsMatchIn(m["body"] as String) || got.limit != null)
            f["due_date"]?.let { field("due date", LocalDate.parse(it as String).toEpochDay(), got?.dueDay) }
        }
        println("== $file hyphens=$hyphens ${scores.entries.joinToString { "${it.key} ${it.value}" }}")
        if (show) misses.forEach { println(it) }
        return scores
    }

    @Test fun timing() {
        val inputs = TestJson.corpus("sorting_batch_a.json").map {
            MoneyText(it["sender"] as String, it["body"] as String, OffsetDateTime.parse(it["time"] as String).toInstant().toEpochMilli(), it["country"] as String, Category.TRANSACTIONS)
        }
        repeat(20) { inputs.forEach { i -> MoneyReader.read(i) } }
        val started = System.nanoTime()
        inputs.forEach { MoneyReader.read(it) }
        val micros = (System.nanoTime() - started) / 1000 / inputs.size
        println("== timing $micros us per message")
        assertTrue(micros < 2000)
    }

    @Test fun design() {
        for (file in listOf("sorting_design2.json", "sorting_design3.json", "sorting_batch_a.json", "sorting_batch_b.json")) score(file, true)
        for (hyphens in listOf(true, false)) {
            val s = score("messages.json", hyphens, hyphens)
            for (name in listOf("counted", "amount", "direction", "currency", "ending", "reference", "balance or limit", "limit kept out of balance")) {
                assertTrue(name, s.getValue(name).percent >= 98)
            }
        }
    }
}
