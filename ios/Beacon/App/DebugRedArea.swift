import Foundation

// DEBUG BUILDS ONLY, and only where it was turned on: a red area the user marked on Broadway at York Street, New Haven.
// It is nobody's finding that the place is dangerous, so it is never in a release build or in shared data. It works
// like every other red area, including real alerts. Launch once with `-testDangerArea YES` to turn it on; it stays
// on, also when Beacon is opened from its icon, until a launch with `-testDangerArea NO`.
enum DebugRedArea {
    static let area = AvoidArea(id: "debug-broadway", name: "Broadway at York Street, marked by you", why: "You marked this area.",
                                origin: AvoidArea.markedByYou,
                                rings: [[[41.3106, -72.9309], [41.3115, -72.9309], [41.3115, -72.9295], [41.3106, -72.9295]]],
                                fromHour: 0, toHour: 24)

    static let isOn: Bool = {
        #if DEBUG
        let defaults = UserDefaults.standard, key = "testDangerAreaOn"
        if defaults.volatileDomain(forName: UserDefaults.argumentDomain)["testDangerArea"] != nil {
            defaults.set(defaults.bool(forKey: "testDangerArea"), forKey: key)
        }
        return defaults.bool(forKey: key)
        #else
        return false
        #endif
    }()

    static func added(to areas: [AvoidArea], on: Bool = isOn) -> [AvoidArea] { on ? areas + [area] : areas }
}
