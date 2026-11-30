package app.homeward.features.walkroute

import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.update

// PURE LOGIC: the one walk Beacon is showing, kept while the app is open. It lives outside the screens, so opening
// People or an SOS, or turning the phone, never drops it or restarts its late clock (features/watch/RouteWatch).
// Only a new route she asked for, Close and End change it. Tested in CurrentWalkTest.
object CurrentWalk {
    // `id` goes up with every new route, so the same place asked for again is a new walk.
    data class State(val way: WalkWay? = null, val id: Int = 0, val navigating: Boolean = false, val arrived: Boolean = false,
        val navigatingSince: Long = 0)

    private val _state = MutableStateFlow(State())
    val state: StateFlow<State> = _state

    fun show(way: WalkWay) = _state.update { State(way, it.id + 1) }
    fun close() = _state.update { State(id = it.id) }                              // Close on the card, and End

    fun navigate(now: Long) = _state.update { if (it.way == null) it else it.copy(navigating = true, arrived = false, navigatingSince = now) }
    fun backToCard() = _state.update { it.copy(navigating = false) } // Back, or an SOS: the same route, the same clock
    fun arrived() = _state.update { if (it.way == null) it else it.copy(arrived = true) }
}
