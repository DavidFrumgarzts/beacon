package app.homeward.navigation

// Every screen in the app and its route name. Add a screen here first, then in AppNavGraph.
// Home IS the map (map-first, like Find My / Waze), so there is no separate map screen.
enum class Screen(val route: String) {
    Onboarding("onboarding"),
    Home("home"), // home?place=… makes a recommended place blink yellow; home?look=… shows another city's areas to avoid
    SosCompose("sos"),
    SosSent("sos_sent"),
    Contacts("contacts"),
    Stay("stay"), // where she is staying: add it or change it
    Ask("ask"), // Ask Beacon; the question travels as ask?q=…
    Scan("scan"), // the scan check: is this exchange board, meter or price legit?
}
