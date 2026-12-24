package com.grs.sms.report

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Test

class MaskTest {
    @Test fun aBankTextKeepsItsShapeOnly() = assertEquals(
        "Rs.#,###.## debited from A/c XX#### on ##/##/## to [name] by UPI. Ref ############.",
        mask("Rs.2,450.00 debited from A/c XX4821 on 08/01/27 to Blue Lotus Cafe by UPI. Ref 700812450913."),
    )

    @Test fun linksIdsAndCodesGo() = assertEquals(
        "Pay [id] at [link] or [link] . Code #### , order #########",
        mask("Pay blue.cafe@okbank at https://swiftex.example/t/99?x=1 or swiftex.in/abc . Code 7314 , order SWX0098KT"),
    )

    /** Whatever the wording, nothing from the list of private things is left. */
    @Test fun nothingPrivateIsLeft() {
        val names = listOf("Meera", "मीरा", "MEERA", "Blue-Lotus", "O'Brien", "Zoya.Khan")
        val numbers = listOf("+91 90000 00118", "482913", "XX4821", "2,450.00", "ABCDE1234F", "९८७६")
        for (n in names) for (d in numbers) {
            val out = mask("Dear $n, your code is $d. Call $n on $d")
            for (bit in n.split('-', '.', '\'').filter { it.length > 1 }) assertFalse(out, out.contains(bit, ignoreCase = true))
            assertFalse(out, out.any(Char::isDigit))
        }
    }
}
