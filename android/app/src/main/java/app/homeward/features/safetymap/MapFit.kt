package app.homeward.features.safetymap

import app.homeward.device.GeoPoint

// PURE LOGIC: the box the map must show so that a set of points (a walk, another city's areas) lands in the part
// of the screen that Home's top bar and bottom bar leave free. The map's middle is already moved to the middle of
// that free part (SafetyMapView), so the box only has to be taller: by as much as the bars take. Tested in MapFitTest.
object MapFit {
    data class Box(val north: Double, val south: Double, val east: Double, val west: Double)

    fun box(points: List<GeoPoint>, heightPx: Int, topCoveredPx: Int, bottomCoveredPx: Int, margin: Double = 1.25): Box {
        val midLat = (points.maxOf { it.lat } + points.minOf { it.lat }) / 2
        val midLng = (points.maxOf { it.lng } + points.minOf { it.lng }) / 2
        val free = if (heightPx <= 0) 1.0 else ((heightPx - topCoveredPx - bottomCoveredPx).toDouble() / heightPx).coerceIn(0.3, 1.0)
        val halfLat = (points.maxOf { it.lat } - points.minOf { it.lat }) / 2 * margin / free
        val halfLng = (points.maxOf { it.lng } - points.minOf { it.lng }) / 2 * margin
        return Box(north = (midLat + halfLat).coerceAtMost(85.0), south = (midLat - halfLat).coerceAtLeast(-85.0), east = midLng + halfLng, west = midLng - halfLng)
    }
}
