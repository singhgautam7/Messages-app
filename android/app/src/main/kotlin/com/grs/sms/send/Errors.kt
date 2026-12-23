package com.grs.sms.send

/** Rows of the study's `07`, by number. */
internal const val ROLE_LOST = 2
internal const val NO_PERMISSION = 3
internal const val NO_SIM = 12
internal const val SIM_PIN = 13
internal const val AIRPLANE = 14
internal const val SEND_LIMIT = 19
internal const val SIM_GONE = 16
internal const val LOCKED_SIM_GONE = 17
internal const val WHICH_SIM = 18
internal const val RADIO_OFF = 23
internal const val PHONE_BUSY = 25
internal const val BAD_NUMBER = 27
internal const val BAD_CONTENT = 28
internal const val SIM_PROBLEM = 30
internal const val NOT_SENT = 33
internal const val PARTLY_SENT = 34
internal const val NOT_CONFIRMED = 35
internal const val NOT_DELIVERED_ERROR = 36
internal const val MMS_NO_NETWORK = 38
internal const val MMS_FAILED = 39
internal const val MMS_NOT_ALLOWED = 40
internal const val MMS_NOT_READY = 41
internal const val MMS_DATA_OFF = 37
internal const val MMS_SIM = 42
internal const val MMS_TOO_BIG = 43
internal const val MMS_REFUSED = 44

private fun row(error: Int, vararg codes: Int) = codes.map { it to error }

/** Every `SmsManager.RESULT_*` a sent broadcast can carry, API 29 to 36 (study 07, table C). */
internal val SEND_ERRORS: Map<Int, Int> = listOf(
    row(RADIO_OFF, 2, 9, 100, 27, 25),
    row(24, 4, 17, 116, 135),
    // 5 and 106 are the sending limit. Sender says E-19 only when more separate texts are waiting.
    row(PHONE_BUSY, 101, 132, 22, 13, 105, 118, 136, 121, 123, 29, 5, 106),
    row(26, 10, 102, 112, 122, 30),
    row(BAD_NUMBER, 11, 19, 104, 110),
    row(BAD_CONTENT, 3, 14, 18, 107, 109),
    row(29, 6),
    row(SIM_PROBLEM, 120, 129, 130, 126, 127, 133, 134, 128),
    row(31, 20, 117, 24, 114, 33),
    row(ROLE_LOST, 32),
    row(32, 23, 119, 137),
    row(21, 7, 28),
    row(22, 8),
    row(NOT_SENT, 1, 12, 15, 16, 21, 31, 103, 108, 111, 113, 115, 124, 125, 131, 26),
    // RESULT_ERROR_NONE is neither success (that is Activity.RESULT_OK) nor a failure.
    row(NOT_CONFIRMED, 0),
).flatten().toMap()

internal fun errorFor(resultCode: Int): Int = SEND_ERRORS[resultCode] ?: NOT_SENT
