import SwiftUI
import WidgetKit

// The Control Center button (also for the Lock Screen and the Action button): opens Beacon at Hold for SOS.
// It never starts an SOS.
struct SosControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "BeaconSosControl") {
            ControlWidgetButton(action: OpenBeaconSosIntent()) {
                Label("Beacon SOS", systemImage: "sos")
            }
            .tint(BeaconColors.red)
        }
        .displayName("Open Beacon SOS")
        .description("Opens Beacon. You still hold to start an SOS.")
    }
}
