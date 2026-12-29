package com.grs.sms.notify

import android.app.PendingIntent
import android.content.Context
import android.text.SpannableString
import android.text.Spanned
import android.text.format.DateFormat
import android.text.style.ForegroundColorSpan
import android.util.TypedValue
import android.view.View
import android.widget.RemoteViews
import com.grs.sms.R
import java.util.Date

/**
 * The collapsed and expanded views of boards N1 to N3, N7 and N8. Text views and a few drawables only.
 * The expanded one always holds the complete message.
 */
internal class Layouts(private val context: Context, codeSize: String = "") {
    /** "Code size" scales the digits inside cells that keep their size, so the height never changes. Null: as drawn. */
    private val scale = when (codeSize) {
        "normal" -> 0.8f
        "xlarge" -> 1.2f
        else -> null
    }

    class Pair(val small: RemoteViews, val big: RemoteViews)

    /** ponytail: a guess at what fits under Android's height limit, not a measurement: second lines go first. */
    private fun tight(body: String) = body.length > 160 || context.resources.configuration.fontScale > 1.15f

    private fun views(layout: Int) = RemoteViews(context.packageName, layout)

    private fun RemoteViews.text(id: Int, value: CharSequence?) {
        setViewVisibility(id, if (value.isNullOrEmpty()) View.GONE else View.VISIBLE)
        setTextViewText(id, value ?: "")
    }

    private fun RemoteViews.note(note: String?) {
        setViewVisibility(R.id.note_box, if (note == null) View.GONE else View.VISIBLE)
        if (note != null) setTextViewText(R.id.note, note)
    }

    private fun RemoteViews.cells(code: String, cell: Int) {
        removeAllViews(R.id.cells)
        code.forEachIndexed { i, digit ->
            // In threes, as the board groups them.
            if (i > 0 && i % 3 == 0 && code.length >= 6) addView(R.id.cells, views(R.layout.n_cell_gap))
            val view = views(cell).apply { setTextViewText(R.id.cell, digit.toString()) }
            scale?.let { view.setTextViewTextSize(R.id.cell, TypedValue.COMPLEX_UNIT_DIP, drawn(cell) * it) }
            addView(R.id.cells, view)
        }
    }

    /** The text size in the cell's layout file, in dp. */
    private fun drawn(cell: Int) = when (cell) {
        R.layout.n_cell_big -> 30f
        R.layout.n_cell_big_narrow -> 26f
        R.layout.n_cell -> 22f
        else -> 20f
    }

    fun otp(code: String, money: MoneyLine?, from: String, body: String, timeMs: Long, note: String?, copy: PendingIntent? = null): Pair {
        val wide = code.length <= 6
        val bare = copy != null && (context.resources.configuration.screenWidthDp < 390 || !wide)
        val small = views(R.layout.n_otp)
        // Slimmer beside the copy icon, so the amount and the shop keep their room.
        small.cells(code, if (wide && copy == null) R.layout.n_cell else R.layout.n_cell_narrow)
        small.text(R.id.amount, money?.amount)
        small.text(R.id.party, money?.party?.let { context.getString(R.string.notify_at, it) } ?: from)
        // Android shows no buttons on a collapsed notification, so this one is part of the picture.
        if (copy != null) {
            small.setViewVisibility(R.id.copy, View.VISIBLE)
            small.setOnClickPendingIntent(R.id.copy, copy)
            // A narrow phone has no room for them: the expanded view says them. Invisible, so the icon stays at the end.
            if (bare) small.setViewVisibility(R.id.side, View.INVISIBLE)
        }
        val big = views(R.layout.n_otp_big)
        big.note(note)
        big.cells(code, if (wide && !tight(body)) R.layout.n_cell_big else R.layout.n_cell_big_narrow)
        big.text(R.id.purpose, money?.party?.let { context.getString(R.string.notify_to_pay, money.amount, it) })
        val until = validMinutes(body)?.let { DateFormat.getTimeFormat(context).format(Date(timeMs + it * 60_000L)) }
        val sender = if (until == null) context.getString(R.string.notify_from, from) else context.getString(R.string.notify_from_until, from, until)
        big.text(R.id.sub, sender.takeUnless { tight(body) && (!bare || body.length > 160) })
        big.text(R.id.body, body)
        return Pair(small, big)
    }

    fun money(m: MoneyLine, body: String, note: String?): Pair {
        val amount = signed(m)
        val tile = if (m.incoming) R.drawable.n_box_in else R.drawable.n_box_out
        val arrow = if (m.incoming) R.drawable.n_ic_in else R.drawable.n_ic_out
        fun RemoteViews.tile() {
            setImageViewResource(R.id.tile, arrow)
            setInt(R.id.tile, "setBackgroundResource", tile)
            setContentDescription(R.id.tile, context.getString(if (m.incoming) R.string.notify_in else R.string.notify_out))
        }
        val small = views(R.layout.n_money)
        small.tile()
        small.text(R.id.amount, amount)
        small.text(R.id.party, m.party?.let { context.getString(if (m.incoming) R.string.notify_from_party else R.string.notify_to, it) })
        small.text(R.id.bank, m.bank)
        small.text(R.id.account, m.account)
        val big = views(R.layout.n_money_big)
        big.note(note)
        big.tile()
        big.text(R.id.amount, amount)
        big.text(
            R.id.party,
            m.party?.let { context.getString(if (m.incoming) R.string.notify_in_from else R.string.notify_out_to, it) }
                ?: context.getString(if (m.incoming) R.string.notify_in else R.string.notify_out),
        )
        val where = listOfNotNull(m.bank, m.account?.let { context.getString(R.string.notify_account, it) }, m.means).joinToString(", ")
        big.text(R.id.sub, where.takeUnless { tight(body) })
        big.text(R.id.body, body)
        return Pair(small, big)
    }

    fun parcel(line: ParcelLine, note: String?): Pair {
        fun RemoteViews.common() {
            setImageViewResource(R.id.tile, R.drawable.n_ic_truck)
            setInt(R.id.tile, "setBackgroundResource", R.drawable.n_box_delivery)
            for ((i, id) in STEPS.withIndex()) {
                setViewVisibility(id, if (i < line.steps) View.VISIBLE else View.GONE)
                setImageViewResource(id, if (i < line.done) R.drawable.n_step_on else R.drawable.n_step_off)
            }
        }
        val small = views(R.layout.n_parcel)
        small.common()
        small.text(R.id.title, "${line.title}, ${line.status.replaceFirstChar(Char::lowercase)}")
        small.text(R.id.`when`, line.expected)
        val tight = tight(line.body)
        val big = views(R.layout.n_parcel_big)
        big.note(note)
        big.common()
        big.text(R.id.title, line.status)
        big.text(R.id.`when`, listOfNotNull(line.title, line.expected).joinToString(", "))
        big.setViewVisibility(R.id.extras, if (tight) View.GONE else View.VISIBLE)
        for ((box, id, value) in listOf(
            Triple(R.id.code_box, R.id.code, line.code),
            Triple(R.id.cash_box, R.id.cash, line.cash),
            Triple(R.id.tracking_box, R.id.tracking, line.tracking),
        )) {
            big.setViewVisibility(box, if (value == null) View.GONE else View.VISIBLE)
            big.setTextViewText(id, value ?: "")
        }
        big.text(R.id.body, line.body)
        return Pair(small, big)
    }

    /** "Looks like a scam". The link is greyed, plain text. */
    fun scam(from: String, body: String, note: String?): Pair {
        fun RemoteViews.head() {
            setImageViewResource(R.id.tile, R.drawable.n_ic_scam)
            setInt(R.id.tile, "setBackgroundResource", R.drawable.n_box_scam)
            text(R.id.title, context.getString(R.string.notify_scam))
            text(R.id.sub, context.getString(R.string.notify_scam_from, from))
        }
        val small = views(R.layout.n_scam).apply { head() }
        val big = views(R.layout.n_scam_big)
        big.note(note)
        big.head()
        val grey = SpannableString(body)
        val colour = context.getColor(R.color.n_variant)
        LINK.findAll(body).forEach { grey.setSpan(ForegroundColorSpan(colour), it.range.first, it.range.last + 1, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE) }
        big.text(R.id.body, grey)
        return Pair(small, big)
    }

    /** A kind without a layout of its own that carries a rule's note. */
    fun noted(title: String, body: String, note: String): Pair {
        val small = views(R.layout.n_text)
        small.text(R.id.title, note)
        small.text(R.id.sub, body)
        val big = views(R.layout.n_text_big)
        big.note(note)
        big.text(R.id.title, title)
        big.text(R.id.body, body)
        return Pair(small, big)
    }

    companion object {
        private val STEPS = intArrayOf(R.id.step0, R.id.step1, R.id.step2, R.id.step3, R.id.step4, R.id.step5)
        private val LINK = Regex("(?:https?://|www\\.)\\S+")

        private val VALID = Regex("\\b(?:valid (?:for|up ?to)(?: the)?(?: next)?|expires? in) (\\d{1,3}) ?(?:minutes?|mins?)\\b", RegexOption.IGNORE_CASE)

        /** How long the text itself says its code works. Null when it doesn't, or says two different things. */
        fun validMinutes(body: String): Int? =
            VALID.findAll(body).map { it.groupValues[1].toInt() }.distinct().singleOrNull()?.takeIf { it > 0 }

        /** An arrow and a sign: colour never says it alone. */
        fun signed(m: MoneyLine) = (if (m.incoming) "+" else "−") + m.amount
    }
}
