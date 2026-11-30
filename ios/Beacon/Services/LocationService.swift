import CoreLocation
import CoreMotion
import Foundation
import UIKit

// The phone's position, straight from GPS (works with no signal). Location is only read while
// something needs it: Home is open ("home"), an SOS she started is running ("sos"), or her people have her link and
// she hasn't paused sharing ("family"). "sos" and "family" go on in the background, and iOS then shows its own
// location indicator. If she force-quits Beacon, updates stop. When the last user stops, updates stop.
@MainActor
final class LocationService: NSObject, ObservableObject {
    @Published private(set) var lastFix: LocationFix?
    @Published private(set) var status: CLAuthorizationStatus = .notDetermined
    // Which way the phone points, in degrees from north (the compass). nil until the phone says, or where there
    // is no compass (the simulator): the arrow on the map then points up.
    @Published private(set) var heading: Double?
    var onFix: ((LocationFix) -> Void)?
    // Every reading, not one per 10 m, so the walking map moves smoothly. Only drawn: alerts, the late clock and
    // an SOS still go by lastFix. nil unless `closeUp` is on.
    @Published private(set) var closeFix: LocationFix?
    var closeUp = false { didSet { if !closeUp, closeFix != nil { closeFix = nil } } }

    private let manager = CLLocationManager()
    // Asks "where now?" when the updates go quiet. Its own manager: asking on `manager` could end its live updates.
    private let probe = CLLocationManager()
    private var heartbeat: Task<Void, Never>?
    private let motion = CMMotionManager()   // how the phone is held, so the arrow shows where she faces (Logic/Facing.swift)
    private var users: Set<String> = []
    private var inBackground = false
    private var minMove = 10.0
    private var watching: [NSObjectProtocol] = []
    // Without this mode in Info.plist, asking for background updates would crash.
    private let canRunInBackground = (Bundle.main.object(forInfoDictionaryKey: "UIBackgroundModes") as? [String])?.contains("location") ?? false
    // The compass's last reading, and which motion reading agrees with it (saved: learned once per phone).
    private var compass: (degrees: Double, at: Date)?
    private var calibration = Facing.Calibration(saved: UserDefaults.standard.integer(forKey: LocationService.readingKey))
    static let readingKey = "beacon.facing.reading"

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
        status = manager.authorizationStatus
        manager.pausesLocationUpdatesAutomatically = false
        manager.showsBackgroundLocationIndicator = true
        probe.delegate = self
        probe.desiredAccuracy = kCLLocationAccuracyNearestTenMeters
        // Standing still can mean no updates at all, and then "hasn't moved for 5 minutes" could never be noticed.
        heartbeat = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 45_000_000_000)
                self?.askIfQuiet()
            }
        }
        // The compass only moves the arrow on the map: off in the background.
        for (name, background) in [(UIApplication.didEnterBackgroundNotification, true), (UIApplication.willEnterForegroundNotification, false)] {
            watching.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.inBackground = background; self?.apply() }
            })
        }
    }

    var allowed: Bool { status == .authorizedWhenInUse || status == .authorizedAlways }

    func askPermission() { manager.requestWhenInUseAuthorization() }

    func start(for user: String) {
        users.insert(user)
        apply()
    }

    // Starts, changes or stops the updates to fit who needs them now.
    private func apply() {
        let sos = users.contains("sos"), family = users.contains("family"), onMap = users.contains("home") && !inBackground
        guard !users.isEmpty, allowed else { stopCompass(); manager.stopUpdatingLocation(); return }
        if canRunInBackground { manager.allowsBackgroundLocationUpdates = sos || family; probe.allowsBackgroundLocationUpdates = sos || family }
        // With a distance filter iOS goes silent while she stands still, and "hasn't moved" could never be noticed. So
        // there is none here: didUpdateLocations passes on a move of minMove metres, or one fix every 20 s. If it
        // still goes silent, askIfQuiet asks.
        manager.distanceFilter = kCLDistanceFilterNone
        minMove = sos ? 0 : onMap ? 10 : 30
        manager.desiredAccuracy = sos || onMap ? kCLLocationAccuracyBest : kCLLocationAccuracyNearestTenMeters
        manager.startUpdatingLocation()
        if onMap || (sos && !inBackground) { startCompass() } else { stopCompass() }
    }

    private func askIfQuiet() {
        guard !users.isEmpty, allowed, lastFix.map({ Clock.nowMillis - $0.takenAtMillis > 40_000 }) ?? true else { return }
        probe.requestLocation()
    }

    private func stopCompass() { manager.stopUpdatingHeading(); motion.stopDeviceMotionUpdates() }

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
                // Two ways to read the matrix (rows or columns); Facing.Calibration learns which, and whether it is
                // half turned, from the compass while the phone lies flat.
                let rows = Facing.degrees(top: .init(x: r.m21, y: r.m22, z: r.m23), back: .init(x: -r.m31, y: -r.m32, z: -r.m33), gravityZ: g.z)
                let columns = Facing.degrees(top: .init(x: r.m12, y: r.m22, z: r.m32), back: .init(x: -r.m13, y: -r.m23, z: -r.m33), gravityZ: g.z)
                MainActor.assumeIsolated {
                    guard let self else { return }
                    guard let i = self.calibration.chosen else {
                        if g.z < -0.8, let compass = self.compass, Date().timeIntervalSince(compass.at) < 10 {
                            self.calibration.vote(rows: rows, columns: columns, compass: compass.degrees)
                            if let chosen = self.calibration.chosen { UserDefaults.standard.set(chosen + 1, forKey: Self.readingKey) }
                        }
                        return   // until then the compass moves the arrow (didUpdateHeading)
                    }
                    guard let raw = i % 2 == 0 ? rows : columns else { return }
                    let d = Facing.Calibration.turned(raw, i)
                    if let old = self.heading, Facing.Calibration.apart(d, old) < 2 { return }
                    self.heading = d
                }
            }
        }
        guard CLLocationManager.headingAvailable() else { return }
        manager.headingFilter = 1
        manager.startUpdatingHeading()
    }

    func stop(for user: String) {
        users.remove(user)
        apply()
    }
}

extension LocationService: CLLocationManagerDelegate {
    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let last = locations.last else { return }
        let fix = LocationFix(point: GeoPoint(lat: last.coordinate.latitude, lng: last.coordinate.longitude),
                              takenAtMillis: Millis(last.timestamp.timeIntervalSince1970 * 1000),
                              accuracyMeters: last.horizontalAccuracy >= 0 ? last.horizontalAccuracy : nil)
        Task { @MainActor in
            if self.closeUp, fix.takenAtMillis >= self.closeFix?.takenAtMillis ?? 0 { self.closeFix = fix }
            if let old = self.lastFix, fix.takenAtMillis - old.takenAtMillis < 20_000, old.point.meters(to: fix.point) < self.minMove { return }
            self.lastFix = fix
            self.onFix?(fix)
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            self.status = status
            self.apply()
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateHeading newHeading: CLHeading) {
        let degrees = newHeading.trueHeading >= 0 ? newHeading.trueHeading : newHeading.magneticHeading
        guard newHeading.headingAccuracy >= 0 else { return } // the compass can't tell right now
        Task { @MainActor in
            self.compass = (degrees, Date())
            if self.calibration.chosen == nil { self.heading = degrees }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {}
}
