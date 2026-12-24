package com.grs.sms.delivery

import com.grs.sms.Category
import com.grs.sms.delivery.ParcelStatus.*

private const val DAY = 86_400_000L
private const val LIVE_MS = 45 * DAY
private const val NAMED_MS = 10 * DAY
private const val RETURN_MS = 120 * DAY

/** One parcel while it is being built. */
internal class Card(val returnCard: Boolean, val born: Int) {
    val facts = ArrayList<Facts>()
    var tracking: String? = null
    var order: String? = null
    var linkedBy = LinkedBy.NONE
    val shops = HashSet<String>()
    val own = HashSet<String>()
    val mentioned = HashSet<String>()
    val items = HashSet<String>()
    val couriers = HashSet<String>()
    var lastMs = 0L
    var status: ParcelStatus? = null
    val maybe = LinkedHashSet<Card>()
    var returnOf: Card? = null
}

internal class Matcher(private val overrides: List<Override>) {
    private val cards = ArrayList<Card>()
    private val cardOf = HashMap<Long, Card>()
    private val byTracking = HashMap<String, MutableList<Card>>()
    private val byOrder = HashMap<String, MutableList<Card>>()
    private val bySender = HashMap<String, MutableList<Card>>()
    private val apart = HashMap<Long, MutableList<Long>>()
    private var couriers = emptySet<String>()
    private var born = 0

    init {
        for (o in overrides) if (o is Override.Separate) {
            apart.getOrPut(o.text) { ArrayList() } += o.other
            apart.getOrPut(o.other) { ArrayList() } += o.text
        }
    }

    /** [facts] sorted by sent time. Parcels first; codes and refunds only join what exists. */
    fun group(facts: List<Facts>): List<Card> {
        nameKinds(facts)
        val (parcels, others) = facts.partition { it.text.category == Category.DELIVERY }
        for (f in parcels) if (f.status != null || f.tracking != null || f.order != null) {
            place(f)
            applySame()
        }
        for (f in others) join(f)
        applySame()
        return cards.filter { it.facts.isNotEmpty() }
    }

    /** What an ID is called anywhere, it is everywhere. Then what its sender or its neighbour makes it, then its shape. */
    private fun nameKinds(facts: List<Facts>) {
        val kinds = HashMap<String, Id.Label>()
        // "the packet (SM-1)" is weaker than any text that calls it an order or a tracking number.
        for (f in facts.sortedBy { x -> x.ids.any { it.weak } }) for (id in f.ids) {
            if (id.label == Id.Label.TRACKING && !id.weak || id.label != Id.Label.NONE && kinds[id.value] == null) kinds[id.value] = id.label
        }
        val named = facts.flatMapTo(HashSet()) { it.names.couriers.keys }
        val carriers = facts.map { it.sender }.filterTo(HashSet()) { s -> named.any { sameName(it, s) } }
        for (f in facts) f.ids.singleOrNull()?.let { if (f.sender in carriers && it.shape != Id.Label.NONE) kinds.putIfAbsent(it.value, Id.Label.TRACKING) }
        val called = HashMap(kinds)
        for (f in facts) for (id in f.ids) if (id.shape != Id.Label.NONE && f.ids.any { it.value != id.value && called[it.value] == Id.Label.TRACKING }) {
            kinds.putIfAbsent(id.value, Id.Label.ORDER)
        }
        for (f in facts) for (id in f.ids) when (kinds[id.value] ?: id.shape) {
            Id.Label.TRACKING -> if (f.tracking == null) f.tracking = id.value
            Id.Label.ORDER -> if (f.order == null) f.order = id.value
            Id.Label.NONE -> Unit
        }
        val ordering = facts.filter { it.order != null && it.names.shops.keys.all { k -> sameName(k, it.sender) } }.mapTo(HashSet()) { it.sender }
        val tracking = facts.filter { it.tracking != null && it.names.couriers.isEmpty() && !it.names.linksAway }.mapTo(HashSet()) { it.sender }
        couriers = carriers + named + (tracking - ordering)
    }

    private fun sameName(a: String, b: String) = a == b || abbreviates(a, b) || abbreviates(b, a)

    private fun shopsOf(f: Facts): Set<String> {
        val named = f.names.shops.keys.filterNot { it in couriers }
        val self = if (f.sender in couriers) emptyList() else f.names.own.toList()
        return (named + self).toSet()
    }

    private fun sharesShop(f: Facts, c: Card): Boolean {
        val shops = shopsOf(f)
        return (shops + f.names.mentioned).any { a -> c.shops.any { sameName(a, it) } } || f.sender in c.own
    }

    /** Digits only and short: it means something only with the same shop or courier. */
    private fun scoped(id: String, f: Facts, c: Card): Boolean =
        id.length >= 10 || id.any { !it.isDigit() } || sharesShop(f, c) || c.mentioned.any { it in f.names.own }

    private fun live(f: Facts, c: Card) = f.text.sentMs - c.lastMs <= LIVE_MS

    private fun allowed(f: Facts, c: Card) = apart[f.text.id]?.none { cardOf[it] === c } != false

    private fun closed(c: Card) = c.status == DELIVERED || c.status == CANCELLED || c.status == RETURNED

    private fun couldFollow(f: Facts, c: Card): Boolean {
        val now = f.status ?: return !closed(c)
        val was = c.status ?: return true
        if (closed(c)) return now == was && f.text.sentMs - c.lastMs < DAY
        return now.step == 0 || was.step == 0 || now.step >= was.step
    }

    /** Shops that texts of somebody else name. */
    private fun shopsAgree(f: Facts, c: Card): Boolean {
        val named = f.names.shops.keys.filterNot { it in couriers || it in f.names.own }
        val others = c.facts.flatMap { it.names.shops.keys }.filterNot { it in couriers || it in f.names.own }
        return !clash(named, others)
    }

    /** Both sides name somebody, in the same script, and it is not the same one. */
    private fun clash(a: Collection<String>, b: Collection<String>): Boolean {
        val pairs = a.flatMap { x -> b.filter { isHindi(x) == isHindi(it) }.map { x to it } }
        return pairs.isNotEmpty() && pairs.none { (x, y) -> sameName(x, y) }
    }

    /** One side names a courier, the other is from another one. */
    private fun couriersAgree(f: Facts, c: Card): Boolean {
        return !clash(c.couriers, f.names.own + f.names.mentioned)
    }

    /** A short number that starts again: token 42 of another day. */
    private fun reused(id: String, f: Facts, c: Card): Boolean {
        val now = f.status?.step ?: return false
        return id.length < 10 && id.all { it.isDigit() } && now in 1..5 && (closed(c) || now < (c.status?.step ?: 0)) && f.text.sentMs - c.lastMs > DAY / 4
    }

    private fun itemsAgree(f: Facts, c: Card): Boolean {
        val words = itemWords(f.item ?: return true)
        // Names in two scripts cannot be compared.
        return words.isEmpty() || !clash(words, c.items)
    }

    private fun itemWords(item: String) = item.lowercase().split(' ', '-').filter { it.length > 2 }.map { it.removeSuffix("s") }

    private fun place(f: Facts) {
        val returns = f.returning
        val byTrack = f.tracking?.let { id ->
            byTracking[id]?.lastOrNull { live(f, it) && allowed(f, it) && scoped(id, f, it) && !reused(id, f, it) && (it.returnCard || !returns) }
        }
        val sameOrder = f.order?.let { id ->
            byOrder[id].orEmpty().filter { live(f, it) && allowed(f, it) && it.returnCard == returns && sharesShop(f, it) && !reused(id, f, it) }
        }.orEmpty()

        if (byTrack != null) {
            add(f, byTrack, LinkedBy.TRACKING)
            val other = sameOrder.singleOrNull { it !== byTrack && it.tracking == null }
            if (other != null && other.facts.none { x -> apart[x.text.id]?.any { cardOf[it] === byTrack } == true }) {
                merge(other, byTrack, LinkedBy.BOTH)
            }
            return
        }
        val fits = sameOrder.filter { f.tracking == null || it.tracking == null }
        val narrowed = if (fits.size > 1) fits.filter { itemsAgree(f, it) && couldFollow(f, it) } else fits.filterNot { otherPacket(f, it) }
        if (narrowed.size == 1) return add(f, narrowed[0], if (f.tracking != null) LinkedBy.BOTH else LinkedBy.ORDER)
        if (fits.size > 1) return create(f, fits.filter { itemsAgree(f, it) && couldFollow(f, it) })
        if (sameOrder.isNotEmpty()) return create(f, emptyList())

        val named = named(f)
        // The courier's text must name the shop. A shop naming its courier fits any parcel of that courier, so it only asks.
        if (named.size == 1 && f.tracking != null && f.names.mentioned.any { m -> named[0].shops.any { sameName(m, it) } } && couriersAgree(f, named[0]) && couldFollow(f, named[0])) return add(f, named[0], LinkedBy.NAMED)
        if (named.isNotEmpty()) return create(f, named)

        // The shop's own text that first brings the tracking number of the one order whose item it names.
        if (f.tracking != null && f.order == null && f.item != null) {
            val mine = bySender[f.sender].orEmpty().distinct().filter { c ->
                live(f, c) && allowed(f, c) && c.returnCard == returns && !closed(c) && c.tracking == null &&
                    c.items.isNotEmpty() && itemsAgree(f, c) && couldFollow(f, c)
            }
            if (mine.size == 1) return add(f, mine[0], LinkedBy.SENDER)
        }
        if (f.tracking == null && f.order == null) {
            val mine = bySender[f.sender].orEmpty().distinct().filter { live(f, it) && allowed(f, it) }
            mine.lastOrNull { c -> c.facts.any { repeat(f, it) } }?.let { return add(f, it, LinkedBy.SENDER) }
            val open = mine.filter { it.returnCard == returns && shopsAgree(f, it) && couldFollow(f, it) }
            // One open parcel: nothing may speak against it. Several: something must speak for one of them.
            open.singleOrNull()?.let { return if (itemsAgree(f, it)) add(f, it, LinkedBy.SENDER) else create(f, emptyList()) }
            val words = f.item?.let(::itemWords).orEmpty()
            open.filter { c -> words.any { a -> c.items.any { sameName(a, it) } } }.singleOrNull()?.let { return add(f, it, LinkedBy.SENDER) }
            return create(f, open)
        }
        create(f, emptyList())
    }

    private fun repeat(f: Facts, x: Facts) =
        x.sender == f.sender && x.text.body == f.text.body && f.text.sentMs - x.text.sentMs < DAY

    /** A shipped packet of an order, then an earlier stage of something else in it. */
    private fun otherPacket(f: Facts, c: Card): Boolean {
        val now = f.status?.step ?: return false
        val was = c.status?.step ?: return false
        return f.tracking == null && c.tracking != null && now in 1 until was && (f.item == null || c.items.isEmpty() || !itemsAgree(f, c))
    }

    /** Rule 4: one side names the other, and nothing they both say disagrees. */
    private fun named(f: Facts): List<Card> {
        val shops = shopsOf(f)
        return cards.filter { c ->
            c.facts.isNotEmpty() && c.returnCard == f.returning && !closed(c) && f.text.sentMs - c.lastMs <= NAMED_MS &&
                !(f.tracking != null && c.tracking != null) && !(f.order != null && c.order != null) &&
                !(f.tracking == null && c.tracking == null) && f.sender !in c.own &&
                (f.names.mentioned.any { m -> c.own.any { sameName(m, it) } || f.tracking != null && c.shops.any { sameName(m, it) } } ||
                    c.mentioned.any { m -> f.names.own.any { sameName(m, it) } }) &&
                (shops.isEmpty() || c.shops.isEmpty() || shops.any { a -> c.shops.any { sameName(a, it) } }) &&
                allowed(f, c)
        }
    }

    private fun create(f: Facts, maybe: List<Card>) {
        val c = Card(f.returning, born++)
        cards += c
        if (f.returning) {
            c.returnOf = (f.order ?: f.tracking)?.let { id ->
                (byOrder[id].orEmpty() + byTracking[id].orEmpty()).lastOrNull { !it.returnCard && sharesShop(f, it) && f.text.sentMs - it.lastMs <= RETURN_MS }
            }
        }
        add(f, c, LinkedBy.NONE)
        for (other in maybe) { c.maybe += other; other.maybe += c }
    }

    private fun add(f: Facts, c: Card, by: LinkedBy) {
        c.facts += f
        cardOf[f.text.id] = c
        if (by.rank() > c.linkedBy.rank()) c.linkedBy = by
        f.tracking?.let { if (c.tracking == null) c.tracking = it; index(byTracking, it, c) }
        f.order?.let { if (c.order == null) c.order = it; index(byOrder, it, c) }
        c.shops += shopsOf(f)
        c.own += f.names.own
        c.mentioned += f.names.mentioned
        c.couriers += f.names.couriers.keys
        f.item?.let { c.items += itemWords(it) }
        c.lastMs = maxOf(c.lastMs, f.text.sentMs)
        if (f.text.category == Category.DELIVERY) f.status?.let { c.status = it }
        bySender.getOrPut(f.sender) { ArrayList() } += c
    }

    private fun index(map: HashMap<String, MutableList<Card>>, id: String, c: Card) {
        val list = map.getOrPut(id) { ArrayList() }
        if (c !in list) list += c
    }

    private fun LinkedBy.rank() = listOf(
        LinkedBy.NONE, LinkedBy.TRACKING, LinkedBy.ORDER, LinkedBy.BOTH, LinkedBy.SENDER, LinkedBy.NAMED, LinkedBy.USER,
    ).indexOf(this)

    private fun merge(from: Card, into: Card, by: LinkedBy) {
        if (from === into) return
        val moved = from.facts.toList()
        from.facts.clear()
        for (f in moved) add(f, into, by)
        into.facts.sortWith(BY_TIME)
        if (by.rank() > into.linkedBy.rank()) into.linkedBy = by
        for (m in from.maybe) { m.maybe.remove(from); if (m !== into) { m.maybe += into; into.maybe += m } }
        into.maybe.remove(from)
        for (list in byTracking.values) list.remove(from)
        for (list in byOrder.values) list.remove(from)
        for (list in bySender.values) list.remove(from)
        for (c in cards) if (c.returnOf === from) c.returnOf = into
    }

    private fun applySame() {
        for (o in overrides) if (o is Override.Same) {
            val a = cardOf[o.text] ?: continue
            val b = cardOf[o.other] ?: continue
            if (a !== b) merge(if (a.born > b.born) a else b, if (a.born > b.born) b else a, LinkedBy.USER)
            else a.linkedBy = LinkedBy.USER
        }
    }

    /** A delivery code or a refund joins an existing parcel and never makes one. */
    private fun join(f: Facts) {
        val c = when (f.text.category) {
            Category.OTP -> codeCard(f)
            Category.TRANSACTIONS -> if (f.status == REFUNDED) refundCard(f) else null
            else -> null
        } ?: return
        c.facts += f
        c.facts.sortWith(BY_TIME)
        cardOf[f.text.id] = c
    }

    private fun around(f: Facts, c: Card) =
        c.facts.isNotEmpty() && f.text.sentMs - c.lastMs <= LIVE_MS && c.facts.first().text.sentMs - f.text.sentMs <= DAY && allowed(f, c)

    private fun codeCard(f: Facts): Card? {
        if (f.code == null) return null
        val ids = f.ids.map { it.value }.toSet()
        val byId = cards.filter { around(f, it) && (it.tracking in ids || it.order in ids) }
        if (byId.isNotEmpty()) return byId.lastOrNull()
        if (ids.isNotEmpty() || !f.aboutDelivery) return null
        val who = shopsOf(f) + f.names.mentioned + f.sender
        val open = cards.filter { c ->
            around(f, c) && !closedBefore(c, f.text.sentMs) && who.any { a -> (c.shops + c.own).any { sameName(a, it) } }
        }
        // A code is for the one at the door or the counter, when only one is.
        return open.singleOrNull() ?: open.filter { c -> c.facts.any { it.status?.step == 5 } }.singleOrNull()
    }

    private fun closedBefore(c: Card, ms: Long) =
        c.facts.any { it.text.sentMs <= ms && (it.status == DELIVERED || it.status == CANCELLED) }

    private fun refundCard(f: Facts): Card? {
        val ids = f.ids.map { it.value }.toSet()
        return cards.lastOrNull { c ->
            c.returnCard && around(f, c) && listOfNotNull(c.order, c.tracking).any { it in ids && scoped(it, f, c) }
        }
    }
}

internal val BY_TIME: Comparator<Facts> =
    compareBy<Facts>({ it.text.sentMs }, { it.text.body }, { it.text.address }, { it.text.id })
