package app.homeward.features.walkroute

import app.homeward.device.GeoPoint
import kotlinx.serialization.ExperimentalSerializationApi
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.decodeFromStream
import java.io.InputStream
import java.util.Locale
import java.util.PriorityQueue
import kotlin.math.cos
import kotlin.math.hypot
import kotlin.math.roundToInt
import kotlin.math.roundToLong

// PURE LOGIC, no AI: Beacon's walking router. Streets from OpenStreetMap -> a graph -> the cheapest path.
// "Cheapest" = metres x a factor per street: main and lit streets cost less (busier at night), alleys and paths
// more, and anything inside an area to avoid costs 25 times as much. Same rules as the website
// (web/js/walkroute.js, web/live/js/trips.js routeTo). Tested in WalkRouterTest.

// One street from OpenStreetMap (Overpass "out geom"): its tags and its line of points.
@Serializable data class StreetPoint(val lat: Double, val lon: Double)
@Serializable data class StreetWay(val tags: Map<String, String> = emptyMap(), val geometry: List<StreetPoint?> = emptyList())
@Serializable private data class StreetsReply(val elements: List<StreetWay> = emptyList(), val remark: String? = null)

// One side of a street between two corners. `danger` = inside an area to avoid.
class StreetEdge(val to: Int, val metres: Double, val factor: Double, val danger: Boolean)
class StreetGraph(val nodes: List<GeoPoint>, val edges: List<List<StreetEdge>>)

// A walk: its line on the map, how long it is, and how much of it is inside an area to avoid.
data class WalkRoute(val path: List<GeoPoint>, val metres: Int, val minutes: Int, val dangerMetres: Int)

object WalkRouter {
    private val json = Json { ignoreUnknownKeys = true }

    // The box of streets to download: both points with a margin (metres) on every side. [south, west, north, east]
    fun box(a: GeoPoint, b: GeoPoint, marginM: Double = 700.0): List<Double> {
        val dLat = marginM / 111320 + 0.0005
        val dLng = marginM / (111320 * cos(Math.toRadians((a.lat + b.lat) / 2))) + 0.0005
        return listOf(minOf(a.lat, b.lat) - dLat, minOf(a.lng, b.lng) - dLng, maxOf(a.lat, b.lat) + dLat, maxOf(a.lng, b.lng) + dLng)
    }

    // The OpenStreetMap (Overpass) question: every street inside the box, with its points and tags.
    fun query(box: List<Double>): String =
        "[out:json][timeout:60];way[\"highway\"](${box.joinToString(",") { String.format(Locale.US, "%.6f", it) }});out geom tags;"

    // The answer as streets, or null when it isn't one. A server that ran out of time says so in "remark" and
    // sends an empty list: that is not an answer either.
    @OptIn(ExperimentalSerializationApi::class)
    fun read(answer: InputStream): List<StreetWay>? {
        val reply = runCatching { json.decodeFromStream<StreetsReply>(answer) }.getOrNull() ?: return null
        return reply.elements.takeIf { it.isNotEmpty() || reply.remark == null }
    }

    // Streets you can't or shouldn't walk on.
    private val NO_WALK = setOf("motorway", "motorway_link", "trunk_link", "construction", "proposed", "raceway", "bus_guideway", "abandoned", "platform", "corridor", "elevator")
    fun walkable(tags: Map<String, String>): Boolean {
        val highway = tags["highway"] ?: return false
        if (highway in NO_WALK) return false
        val closed = setOf("no", "private")
        return tags["foot"] !in closed && !(tags["access"] in closed && tags["foot"] !in setOf("yes", "designated", "permissive"))
    }

    // How safe a street feels at night, as a cost factor (lower = preferred).
    private val BUSY = mapOf("primary" to 0.8, "secondary" to 0.85, "tertiary" to 0.9, "primary_link" to 0.85, "secondary_link" to 0.9, "tertiary_link" to 0.9,
        "trunk" to 0.9, "pedestrian" to 0.85, "residential" to 1.15, "living_street" to 1.1, "unclassified" to 1.15, "service" to 1.6, "footway" to 1.4,
        "path" to 2.2, "track" to 2.5, "steps" to 1.8, "cycleway" to 1.5, "alley" to 2.5)
    fun safetyFactor(tags: Map<String, String>): Double {
        var f = BUSY[if (tags["service"] == "alley") "alley" else tags["highway"]] ?: 1.2
        if (tags["lit"] in setOf("yes", "24/7", "automatic")) f *= 0.8
        if (tags["lit"] == "no") f *= 1.5
        if (tags["tunnel"] in setOf("yes", "building_passage")) f *= 1.5 // underpasses: quiet after dark
        return f
    }

    // Is the point inside the shape? (ray casting; shape = [[lat, lng], ...])
    fun inside(p: GeoPoint, shape: List<List<Double>>): Boolean {
        var hit = false
        var j = shape.lastIndex
        for (i in shape.indices) {
            val (ai, bi) = shape[i]
            val (aj, bj) = shape[j]
            if ((bi > p.lng) != (bj > p.lng) && p.lat < (aj - ai) * (p.lng - bi) / (bj - bi) + ai) hit = !hit
            j = i
        }
        return hit
    }

    // The streets as a graph. `avoid` = the areas to avoid, each [[lat, lng], ...].
    fun graph(ways: List<StreetWay>, avoid: List<List<List<Double>>> = emptyList()): StreetGraph {
        val ids = HashMap<Long, Int>()
        val nodes = ArrayList<GeoPoint>()
        val edges = ArrayList<MutableList<StreetEdge>>()
        fun node(p: StreetPoint): Int = ids.getOrPut(((p.lat * 1e6).roundToLong() + 90_000_000L) * 400_000_000L + (p.lon * 1e6).roundToLong() + 180_000_000L) {
            nodes.add(GeoPoint(p.lat, p.lon)); edges.add(ArrayList(2)); nodes.size - 1
        }
        for (way in ways) {
            if (!walkable(way.tags)) continue
            val factor = safetyFactor(way.tags)
            for (i in 1 until way.geometry.size) {
                val a = node(way.geometry[i - 1] ?: continue)
                val b = node(way.geometry[i] ?: continue)
                val metres = nodes[a].metersTo(nodes[b])
                val middle = GeoPoint((nodes[a].lat + nodes[b].lat) / 2, (nodes[a].lng + nodes[b].lng) / 2)
                val danger = avoid.any { inside(middle, it) }
                edges[a].add(StreetEdge(b, metres, factor, danger)); edges[b].add(StreetEdge(a, metres, factor, danger))
            }
        }
        return StreetGraph(nodes, edges)
    }

    // An address often sits on a bit of path joined to nothing (inside a building, a courtyard). This returns
    // p -> the nearest corner to p on the biggest connected set of streets (null when there are no streets),
    // so there is always a way between the two ends.
    fun onMainStreets(g: StreetGraph): (GeoPoint) -> Int? {
        val group = IntArray(g.nodes.size) { -1 }
        var main = -1
        var mainSize = 0
        for (i in g.nodes.indices) {
            if (group[i] >= 0 || g.edges[i].isEmpty()) continue
            var size = 0
            val stack = ArrayDeque(listOf(i)); group[i] = i
            while (stack.isNotEmpty()) {
                val v = stack.removeLast(); size++
                for (e in g.edges[v]) if (group[e.to] < 0) { group[e.to] = i; stack.addLast(e.to) }
            }
            if (size > mainSize) { mainSize = size; main = i }
        }
        return { p ->
            val k = cos(Math.toRadians(p.lat))
            g.nodes.indices.filter { main >= 0 && group[it] == main }.minByOrNull { hypot(g.nodes[it].lat - p.lat, (g.nodes[it].lng - p.lng) * k) }
        }
    }

    // The cheapest path between two corners (Dijkstra). safe = false: plain metres, the shortest way.
    fun route(g: StreetGraph, from: Int, to: Int, safe: Boolean = true): WalkRoute? {
        val cost = DoubleArray(g.nodes.size) { Double.POSITIVE_INFINITY }
        val before = IntArray(g.nodes.size) { -1 }
        val via = arrayOfNulls<StreetEdge>(g.nodes.size)
        val next = PriorityQueue<Pair<Double, Int>>(compareBy { it.first })
        cost[from] = 0.0; next.add(0.0 to from)
        while (next.isNotEmpty()) {
            val (d, a) = next.poll()!!
            if (d > cost[a]) continue
            if (a == to) break
            for (e in g.edges[a]) {
                val c = d + if (safe) e.metres * e.factor * (if (e.danger) 25 else 1) else e.metres
                if (c < cost[e.to]) { cost[e.to] = c; before[e.to] = a; via[e.to] = e; next.add(c to e.to) }
            }
        }
        if (cost[to].isInfinite()) return null
        val path = ArrayList<GeoPoint>()
        var metres = 0.0
        var danger = 0.0
        var v = to
        while (v != -1) {
            path.add(g.nodes[v])
            via[v]?.let { metres += it.metres; if (it.danger) danger += it.metres }
            v = before[v]
        }
        return WalkRoute(path.reversed(), metres.roundToInt(), (metres / 80).roundToInt(), danger.roundToInt())
    }

    // The walk between two places: the one around the areas to avoid, and the shortest one to compare.
    // Null when there is no way (no streets, or the two ends are the same corner).
    fun between(g: StreetGraph, from: GeoPoint, to: GeoPoint): Pair<WalkRoute, WalkRoute?>? {
        val snap = onMainStreets(g)
        val a = snap(from) ?: return null
        val b = snap(to) ?: return null
        val safe = route(g, a, b, safe = true)?.takeIf { it.path.size >= 2 } ?: return null
        return safe to route(g, a, b, safe = false)
    }
}
