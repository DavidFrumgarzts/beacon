package app.homeward

import app.homeward.device.GeoPoint
import app.homeward.features.walkroute.CurrentWalk
import app.homeward.features.walkroute.FoundPlace
import app.homeward.features.walkroute.WalkRoute
import app.homeward.features.walkroute.WalkWay
import org.junit.Assert.*
import org.junit.Test

// The walk on the map: only a new route, Close and End change it.
class CurrentWalkTest {
    private val way = WalkWay(FoundPlace("Navy Pier", GeoPoint(0.0, 0.01)), WalkRoute(listOf(GeoPoint(0.0, 0.0), GeoPoint(0.0, 0.01)), 1113, 14, 0), null)

    @Test fun navigatingAndGoingBackKeepTheSameWalk() {
        CurrentWalk.show(way)
        val id = CurrentWalk.state.value.id
        CurrentWalk.navigate(5)
        assertTrue(CurrentWalk.state.value.navigating)
        CurrentWalk.backToCard()
        assertEquals(way to id, CurrentWalk.state.value.let { it.way to it.id }) // same id: the late clock goes on
        CurrentWalk.navigate(5)
        CurrentWalk.arrived()
        assertTrue(CurrentWalk.state.value.arrived)
        CurrentWalk.close()
        assertNull(CurrentWalk.state.value.way)
        assertFalse(CurrentWalk.state.value.navigating)
    }

    @Test fun theSamePlaceAskedForAgainIsANewWalk() {
        CurrentWalk.show(way)
        val id = CurrentWalk.state.value.id
        CurrentWalk.close()
        CurrentWalk.navigate(5) // nothing to follow
        assertFalse(CurrentWalk.state.value.navigating)
        CurrentWalk.show(way)
        assertNotEquals(id, CurrentWalk.state.value.id)
    }
}
