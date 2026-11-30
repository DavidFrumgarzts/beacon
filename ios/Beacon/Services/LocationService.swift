import CoreLocation
import CoreMotion
import Foundation

// The phone's position, straight from GPS (works with no signal). Location is only read while
// something needs it: Home is open ("home") or an SOS she started is running ("sos"). When the last
// user stops, updates stop.
@MainActor
final class LocationService: NSObject, ObservableObject {
    @Published private(set) var lastFix: LocationFix?
    @Published private(set) var status: CLAuthorizationStatus = .notDetermined
    // Which way the phone points, in degrees from north (the compass). nil until the phone says, or where there
    // is no compass (the simulator): the arrow on the map then points up.
    @Published private(set) var heading: Double?
    var onFix: ((LocationFix) -> Void)?

    private let manager = CLLocationManager()
    private let motion = CMMotionManager()   // how the phone is held, so the arrow shows where she faces (Logic/Facing.swift)
    private var users: Set<String> = []

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
        status = manager.authorizationStatus
    }

    var allowed: Bool { status == .authorizedWhenInUse || status == .authorizedAlways }

    func askPermission() { manager.requestWhenInUseAuthorization() }

    func start(for user: String) {
        users.insert(user)
        // An SOS wants every move; the map is fine with a fix every 10 m.
        manager.distanceFilter = users.contains("sos") ? kCLDistanceFilterNone : 10
        if allowed { manager.startUpdatingLocation(); startCompass() }
    }

    // The arrow follows where she faces. Best source: the phone's motion sensors with north as reference, which
    // work flat or upright. Without them (no such sensors): the plain compass, right only while the phone lies flat.
    private func startCompass() {
        let frames = CMMotionManager.availableAttitudeReferenceFrames()
        let frame: CMAttitudeReferenceFrame? = frames.contains(.xTrueNorthZVertical) ? .xTrueNorthZVertical : frames.contains(.xMagneticNorthZVertical) ? .xMagneticNorthZVertical : nil
        if motion.isDeviceMotionAvailable, let frame {
            guard !motion.isDeviceMotionActive else { return }
            motion.deviceMotionUpdateInterval = 0.1
            motion.startDeviceMotionUpdates(using: frame, to: .main) { [weak self] m, _ in
                guard let m else { return }
                let r = m.attitude.rotationMatrix, g = m.gravity
                // The matrix turns directions between "north, west, up" and the phone's own axes. Which way round is
                // checked against gravity (known in both), so the arrow can't come out mirrored.
                let rows = abs(-r.m13 - g.x) + abs(-r.m23 - g.y) + abs(-r.m33 - g.z) <= abs(-r.m31 - g.x) + abs(-r.m32 - g.y) + abs(-r.m33 - g.z)
                let top = rows ? Facing.Vector(x: r.m21, y: r.m22, z: r.m23) : Facing.Vector(x: r.m12, y: r.m22, z: r.m32)
                let back = rows ? Facing.Vector(x: -r.m31, y: -r.m32, z: -r.m33) : Facing.Vector(x: -r.m13, y: -r.m23, z: -r.m33)
                guard let d = Facing.degrees(top: top, back: back, gravityZ: g.z) else { return }
                MainActor.assumeIsolated {
                    guard let self else { return }
                    if let old = self.heading, abs((d - old + 540).truncatingRemainder(dividingBy: 360) - 180) < 2 { return }
                    self.heading = d
                }
            }
            return
        }
        guard CLLocationManager.headingAvailable() else { return }
        manager.headingFilter = 3
        manager.startUpdatingHeading()
    }

    func stop(for user: String) {
        users.remove(user)
        if users.isEmpty { manager.stopUpdatingLocation(); manager.stopUpdatingHeading(); motion.stopDeviceMotionUpdates() } else { start(for: users.first!) }
    }
}

extension LocationService: CLLocationManagerDelegate {
    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let last = locations.last else { return }
        let fix = LocationFix(point: GeoPoint(lat: last.coordinate.latitude, lng: last.coordinate.longitude),
                              takenAtMillis: Millis(last.timestamp.timeIntervalSince1970 * 1000),
                              accuracyMeters: last.horizontalAccuracy >= 0 ? last.horizontalAccuracy : nil)
        Task { @MainActor in
            self.lastFix = fix
            self.onFix?(fix)
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            self.status = status
            if self.allowed, !self.users.isEmpty { self.manager.startUpdatingLocation(); self.startCompass() }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateHeading newHeading: CLHeading) {
        let degrees = newHeading.trueHeading >= 0 ? newHeading.trueHeading : newHeading.magneticHeading
        guard newHeading.headingAccuracy >= 0 else { return } // the compass can't tell right now
        Task { @MainActor in self.heading = degrees }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {}
}
