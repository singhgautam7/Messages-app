package com.grs.sms.delivery

/** Who a text is from, who it names and what it says is inside, by where the unknown words stand. */
internal class Names(
    /** The sender's header and the name it signs with. */
    val own: Set<String>,
    val shops: Map<String, String>,
    val couriers: Map<String, String>,
    /** Every other name the text writes next to a parcel, and every other sender in the set. */
    val mentioned: Set<String>,
    val self: String?,
    val item: String?,
    /** The site its links go to is somebody else's. */
    val linksAway: Boolean,
)

private val ENDINGS = listOf("express", "logistics", "courier", "couriers")

internal fun isHindi(word: String) = word.isNotEmpty() && word[0] in 'ऀ'..'ॿ'

private fun bare(name: String) = fold(name).filter { it.isLetterOrDigit() || isMark(it) }

/** Names compare without case, spaces, punctuation and common endings. */
internal fun nameKey(name: String): String {
    var key = bare(name)
    for (end in ENDINGS) if (key.length > end.length + 2) key = key.removeSuffix(end)
    return key
}

/** A header is a name with letters left out, or with its country added: SWFTEX is SwiftEx, AJIOIN is Ajio. */
internal fun abbreviates(header: String, name: String): Boolean {
    if (name.length >= 4 && header.length - name.length in 1..2 && header.startsWith(name)) return true
    if (header.length < 4 || name.isEmpty() || header[0] != name[0]) return false
    // It may stop at the first word of a longer name.
    var i = 0
    for ((at, c) in name.withIndex()) if (header[i] == c && ++i == header.length) return i * 2 > at
    return false
}

private val POSSESSIVE = setOf("ka", "ki", "ke", "का", "की", "के")
internal val FROM = setOf("se", "से")
private val YOURS = setOf("your", "ur", "aapka", "aapki", "aapke", "apka", "apki", "apke", "आपका", "आपकी", "आपके", "the")
private val CARRIED_BY = setOf("via", "with", "through", "by", "to")
private val HOLDS = setOf("paas", "haath", "hath", "ko", "को", "पास", "हाथ", "करेगा", "karega")
private val NUMBERED = setOf("awb", "tracking", "track", "waybill", "docket", "trk")

internal fun namesIn(sentences: List<Sentence>, hosts: List<String>, sender: String, headers: Set<String>): Names {
    val shops = LinkedHashMap<String, String>()
    val couriers = LinkedHashMap<String, String>()
    val items = ArrayList<Pair<Int, String>>()
    val written = HashSet<String>()
    var self: String? = null
    fun own(key: String) = key == sender || abbreviates(sender, key)
    fun meet(name: String) {
        for (key in setOf(nameKey(name), bare(name))) {
            if (own(key) && name.length > (self?.length ?: 0)) self = name
            for (h in headers) if (h != sender && (h == key || abbreviates(h, key))) { written += h; written += key }
        }
    }
    for (s in sentences) {
        val w = s.words
        for (i in w.indices) if (!w[i].isId) {
            val two = w.getOrNull(i + 1)?.takeIf { it.part == w[i].part && !it.isId }
            if (w[i].isUnknown) meet(w[i].raw)
            if (two != null && two.raw[0].isUpperCase() && (w[i].isPlace && two.isUnknown || w[i].isUnknown && (two.isUnknown || two.has(Say.SELLER) || two.has(Say.COURIER)))) meet(w[i].raw + " " + two.raw)
        }
    }
    if (self == null) for (host in hosts) meet(host)
    val signed = signature(sentences)
    if (self == null) self = signed
    val isSelf = { name: String -> own(nameKey(name)) || name == signed }

    for ((n, s) in sentences.withIndex()) if (!s.question) for (run in runs(s.words)) {
        val w = s.words
        fun low(i: Int) = w.getOrNull(i)?.let { it.low }.orEmpty()
        val name = w.subList(run.first, run.last + 1).joinToString(" ") { it.raw }
        val before = w.getOrNull(run.first - 1)
        val next = w.getOrNull(run.last + 1)?.takeIf { it.part == w[run.first].part }
        val then = w.getOrNull(run.last + 2)
        val isName = name[0].isUpperCase() || isHindi(name)
        val goods = { x: Word? -> x != null && (x.has(Say.ORDER) || x.has(Say.THING)) }
        val known = written.contains(nameKey(name)) || isSelf(name)
        val from = low(run.first - 1) == "from" && w.getOrNull(run.first - 2).let { goods(it) || it?.isId == true || it?.isUnknown == true } ||
            before?.has(Say.SELLER) == true && !before.has(Say.HUB) && !before.has(Say.POINT)
        val carried = low(run.first - 1) in CARRIED_BY && before?.part == w[run.first].part && w.getOrNull(run.first - 2).let { p ->
            p?.event != Say.GET && !(low(run.first - 1) == "with" && goods(p)) && (low(run.first - 1) != "to" || w.take(run.first).lastOrNull { it.event != null }?.event == Say.GIVE)
        }
        val held = low(run.last + 1) in FROM && w.drop(run.last + 2).any { it.event == Say.SEND } ||
            low(run.last + 1) in HOLDS || low(run.last + 1) in POSSESSIVE && low(run.last + 2) in HOLDS
        val titled = w[run.first].enclosed && next?.has(Say.THING) == true && next.raw[0].isUpperCase()
        when {
            isName && (from || low(run.last + 1) in FROM && then?.event == Say.REACH) -> shops.putIfAbsent(nameKey(name), name)
            isName && !isSelf(name) && (carried || held || titled || next != null && (next.has(Say.COURIER) || low(run.last + 1) in NUMBERED || next.isTracking)) ->
                couriers.putIfAbsent(nameKey(name), name)
            isName && (next?.has(Say.THING) == true || low(run.last + 1) in POSSESSIVE && then?.has(Say.THING) == true ||
                w[run.first].enclosed && w.drop(run.last + 1).take(2).any { it.isId && !it.isTracking }) -> shops.putIfAbsent(nameKey(name), name)
            isName && (goods(next) && (known || low(run.first - 1) in YOURS || isHindi(w[run.first].raw)) || known && low(run.last + 1) in POSSESSIVE) ->
                shops.putIfAbsent(nameKey(name), name)
            known || signed?.contains(name) == true -> Unit
            else -> itemRank(w, run, next)?.let { items += (it * 100 + n) to name }
        }
    }
    val hosted = hosts.filterNot { isSelf(it) }.map(::nameKey)
    val own = setOfNotNull(sender, self?.let(::nameKey), signed?.let(::nameKey))
    return Names(own, shops, couriers, written + shops.keys + couriers.keys + hosted - own, self, items.minByOrNull { it.first }?.second, hosted.isNotEmpty())
}

/** "SwiftEx: ..." or "... - SwiftEx" or a last sentence that is only a name. */
private fun signature(sentences: List<Sentence>): String? {
    fun name(words: List<Word>) = words.takeIf { it.size in 1..3 && it.any { x -> x.isUnknown } && it.none { x -> x.isId || x.event != null || x.has(Say.ORDER) || x.has(Say.THING) } }
        ?.takeIf { it.all { x -> x.raw[0].isUpperCase() || isHindi(x.raw) } }?.joinToString(" ") { it.raw }
    val first = sentences.firstOrNull() ?: return null
    if (first.signs) name(first.words.takeWhile { it.part == 0 })?.let { return it }
    val last = sentences.last()
    val end = last.words.takeLastWhile { it.part == last.words.last().part }
    return if (last.dashed || end.size == last.words.size && sentences.size > 1) name(end) else null
}

/** Unknown words that stand together. */
private fun runs(w: List<Word>): List<IntRange> {
    val out = ArrayList<IntRange>()
    var i = 0
    while (i < w.size) {
        if (!w[i].isUnknown) { i++; continue }
        var end = i
        val start = if (i > 1 && w[i - 1].part == w[i].part && w[i - 1].isPlace && (w[i].raw[0].isUpperCase() || w[i].enclosed && w[i - 1].enclosed)) i - 1 else i
        while (end + 1 < w.size && end - i < 3 && w[end + 1].part == w[i].part &&
            (w[end + 1].isUnknown || w[end + 1].has(Say.SELLER) && w[end + 1].raw[0].isUpperCase())
        ) end++
        out += start..end
        i = end + 1
    }
    return out
}

/** How sure the place makes it that these words are the thing itself, the lowest first. Null when they are not. */
private fun itemRank(w: List<Word>, run: IntRange, next: Word?): Int? {
    val part = w[run.first].part
    val whole = w.filter { it.part == part }
    // In brackets, only what is inside them speaks: "SW123456 (Desk lamp) is out".
    if (w[run.first].enclosed) {
        // "(Desk lamp)": a place word that is part of the name does not count.
        val inside = whole.filter { it.enclosed } - w.slice(run).toSet()
        return if (inside.none { it.event != null || it.isId && it.raw.length > 6 || it.says.any { s -> s in PLACES } }) 0 else null
    }
    val before = w.getOrNull(run.first - 1)
    val follow = w.drop(run.last + 1).takeWhile { it.part == part || it.enclosed }.firstOrNull { x -> !x.has(Say.STOP) && !x.has(Say.WE) && !x.has(Say.TODAY) && !x.enclosed && !x.isId }
    val told = w.any { it.event != null && it.event != Say.CONFIRM || it.has(Say.READY) }
    val mine = before != null && before.low in YOURS && told && (next == null || !next.has(Say.POINT) && !next.has(Say.HUB) && next.low !in INSIDE)
    val goods = next != null && (next.has(Say.ORDER) || next.has(Say.THING)) || next != null && next.low in POSSESSIVE &&
        w.getOrNull(run.last + 2)?.let { it.has(Say.ORDER) || it.has(Say.THING) } == true
    val happens = follow?.event != null && follow.event != Say.PICK && follow.event != Say.REACH || follow?.has(Say.READY) == true
    val arrives = follow?.event == Say.REACH && (before == null || mine)
    return when {
        mine && before.raw != "the" -> 1
        goods -> 2
        (happens || arrives) && (before == null || before.part != part || before.low in POSSESSIVE) -> 3
        before?.event in setOf(Say.SEND, Say.PACK, Say.BRING) && before?.part != part -> 4
        else -> null
    }
}

private val INSIDE = setOf("me", "mein", "pe", "par", "में", "पर", "on", "at", "in")
private val PLACES = setOf(Say.DOOR, Say.HUB, Say.POINT, Say.ABSENT, Say.MONEY, Say.LABEL, Say.THING, Say.ORDER)
