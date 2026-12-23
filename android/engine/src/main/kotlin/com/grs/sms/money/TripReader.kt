package com.grs.sms.money

import com.grs.sms.Category
import com.grs.sms.sorting.Senders
import com.grs.sms.sorting.normalise
import com.grs.sms.sorting.words
import java.time.Instant
import java.time.ZoneId

/** A booked train, flight or bus with a date, for the reminder the evening before. No date, no trip. */
object TripReader {
    private val BOOKED = words("\\b(?:pnr|ticket|booking|booked|confirmed|boarding pass|itinerary|e-?ticket|doj|seat|web check[- ]?in)\\b|टिकट")
    private val NOT_A_TRIP = words("cancel|delayed|running late|rescheduled to be|refund|\\boffer\\b|\\d% off|movie|show\\b|table|check-?up|appointment|hotel")
    private val BUS = words("\\bbus\\b|redbus|volvo")
    private val FLIGHT = words("flight|airline|airways|\\bair\\b|boarding pass|web check|\\b(?:indigo|vistara|akasa|spicejet|emirates)\\b|\\bfly")
    private val TRAIN = words("\\btrain\\b|\\btrn\\b|\\bdoj\\b|rail|irctc|ट्रेन")
    private val ROUTE = Regex("(?<![A-Z])([A-Z]{3}) ?(?:-|–|→|>| to ) ?([A-Z]{3})(?![A-Z])")
    private val CITY = Regex("(?<![A-Za-z])(?:from ([A-Z][a-z]{2,15}) )?to ([A-Z][a-z]{2,15})(?![a-z])")
    private val SERVICE = words("\\b(?:train|trn|flight)(?: no\\.?)? ?:? ?([a-z0-9]{2}[ -]?\\d{2,5}|\\d{4,5})\\b")
    private val TIME = words("(?<![\\d:])([01]?\\d|2[0-3]):([0-5]\\d)(?: ?([ap])\\.?m\\b\\.?)?")

    fun read(input: MoneyText): Trip? {
        if (input.isOtp || input.scam || input.category != Category.OTHERS) return null
        if (Senders.type(input.address) == Senders.Type.NUMBER) return null
        val text = normalise(input.body.take(2000))
        if (!BOOKED.containsMatchIn(text) || NOT_A_TRIP.containsMatchIn(text)) return null
        val kind = when {
            BUS.containsMatchIn(text) -> TripKind.BUS
            FLIGHT.containsMatchIn(text) -> TripKind.FLIGHT
            TRAIN.containsMatchIn(text) -> TripKind.TRAIN
            else -> return null
        }
        val received = Instant.ofEpochMilli(input.timeMs).atZone(ZoneId.of(input.zone)).toLocalDate()
        val day = Dates.find(text, received, input.country).filter { it.spelled }.mapNotNull { it.day(true) }.firstOrNull { !it.isBefore(received) } ?: return null
        val minute = TIME.find(text)?.destructured?.let { (h, m, half) ->
            val hour = if (half.isEmpty()) h.toInt() else h.toInt() % 12 + if (half.equals("p", true)) 12 else 0
            hour * 60 + m.toInt()
        }
        val route = ROUTE.find(text)?.let { "${it.groupValues[1]}-${it.groupValues[2]}" }
            ?: CITY.find(text)?.let { m -> listOf(m.groupValues[1], m.groupValues[2]).filter { it.isNotEmpty() }.joinToString("-").let { if (m.groupValues[1].isEmpty()) "to $it" else it } }
        val title = listOfNotNull(kind.name.lowercase().replaceFirstChar { it.uppercase() }, SERVICE.find(text)?.groupValues?.get(1), route).joinToString(" ")
        return Trip(kind, day.toEpochDay(), minute, title)
    }
}
