import SwiftUI
import WidgetKit

// Everything Beacon shows outside the app. It only draws and opens the app; nothing here starts, sends or ends an SOS.
@main
struct BeaconWidgetsBundle: WidgetBundle {
    var body: some Widget {
        SosLiveActivity()
        WalkLiveActivity()
        BeaconWidget()
        BeaconLockWidget()
        SosControl()
    }
}
