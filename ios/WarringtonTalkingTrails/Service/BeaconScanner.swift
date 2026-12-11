//  BeaconScanner
//
//  Created by Kevin Grainer on 4/16/20.
//  Copyright © 2020 Chariot Solutions. All rights reserved.
//

import CoreLocation

// Plain value type between CoreLocation and the rest of the app, so beacon
// handling can be exercised without real radio (see FakeBeacon below).
/// Identifies one physical beacon. In v5 every beacon has its own Major.
struct BeaconID: Hashable, CustomStringConvertible {
    let major: Int
    let minor: Int
    var description: String { "\(major)/\(minor)" }
}

struct RangedBeacon: Identifiable {
    let minor: Int
    let major: Int
    let accuracy: Double          // estimated meters; < 0 means unknown/very far
    let proximityDescription: String
    let timestamp: Date

    var id: BeaconID { BeaconID(major: major, minor: minor) }

    init(minor: Int, major: Int, accuracy: Double, proximityDescription: String, timestamp: Date = Date()) {
        self.minor = minor
        self.major = major
        self.accuracy = accuracy
        self.proximityDescription = proximityDescription
        self.timestamp = timestamp
    }

    init(from beacon: CLBeacon) {
        let proximity: String
        switch beacon.proximity {
        case .unknown: proximity = "Unknown"
        case .far: proximity = "Far"
        case .near: proximity = "Near"
        case .immediate: proximity = "Immediate"
        @unknown default: proximity = "UNKNOWN"
        }
        self.init(minor: beacon.minor.intValue,
                  major: beacon.major.intValue,
                  accuracy: beacon.accuracy,
                  proximityDescription: proximity,
                  timestamp: beacon.timestamp)
    }

    var hasKnownProximity: Bool { proximityDescription != "Unknown" }
}

class BeaconScanner: NSObject, CLLocationManagerDelegate, ObservableObject {

    @Published var beacons: [RangedBeacon] = []   // publish for the debug view
    @Published var locationPermissionDenied = false

    // CoreLocation ranges the iBeacon frames configured in the trail data.
    typealias Region = (uuid: String, major: CLBeaconMajorValue, minor: CLBeaconMinorValue)
    private var constraints: [CLBeaconIdentityConstraint] = []

    // Ranging reports arrive per constraint, so detections are accumulated per
    // constraint and merged; an empty cycle for one park must not clear a live
    // detection from the other.
    private var detectionsByConstraint: [String: [RangedBeacon]] = [:]

    // Tracks whether scanning is on so regions arriving mid-scan (park data
    // loads after a screen has already started scanning) can start ranging
    // without waiting for the next stop/start cycle.
    private var scanning = false

    private static func key(for constraint: CLBeaconIdentityConstraint) -> String {
        "\(constraint.uuid.uuidString)-\(constraint.major.map(String.init) ?? "any")-\(constraint.minor.map(String.init) ?? "any")"
    }

    private var lastNearbyBeaconId: BeaconID?

    // While simulated beacons are active (debug builds), real scan results are
    // ignored so they can't overwrite the fakes.
    private var simulationActive = false

    // must see a beacon at least this many times before notifying
    private let MIN_SEEN_COUNT = 3
    // number of times a beacon has been seen since the last notification was sent
    private var beaconSeenCount: [BeaconID: Int] = [:]

    // wait at least this long before notifing the user of a beacon again
    private let MIN_NOTIFICATION_SECONDS: Double = 60
    // last time a notification was sent for a beacon
    private var lastNotificationCache: [BeaconID: Date] = [:]

    var locationManager: CLLocationManager = CLLocationManager();
    var authorizationStatus: CLAuthorizationStatus = CLAuthorizationStatus.notDetermined

    static let shared = BeaconScanner()

    private override init () {
        super.init()

        locationManager.delegate = self
    }

    // Replaces the ranged regions with the server-provided set. May be called
    // from any thread (park data decodes on a URLSession queue); the swap is
    // applied on the main thread like every other locationManager touch.
    func updateBeaconRegions(_ regions: [Region]) {
        DispatchQueue.main.async {
            let newConstraints = Array(Set(regions.compactMap { region -> CLBeaconIdentityConstraint? in
                guard let uuid = UUID(uuidString: region.uuid) else {
                    print("BeaconScanner: ignoring unparseable uuid \(region.uuid)")
                    return nil
                }
                return CLBeaconIdentityConstraint(uuid: uuid, major: region.major, minor: region.minor)
            }))
            if self.scanning {
                self.constraints.forEach { self.locationManager.stopRangingBeacons(satisfying: $0) }
                newConstraints.forEach { self.locationManager.startRangingBeacons(satisfying: $0) }
            }
            self.constraints = newConstraints
            // Keys derive from the constraints, so stale entries would linger.
            self.detectionsByConstraint.removeAll()
        }
    }

    func startScanning() {
        print("\(type(of:self)): \(#function)")
        logAuthorizationStatus()

        scanning = true
        lastNearbyBeaconId = nil
        detectionsByConstraint.removeAll()
        // possibly reset lastNotificationCache and/or beaconSeenCount too, need to test

        // Constraints may still be empty here — the park files (and their site
        // sections) load asynchronously, and updateBeaconRegions starts ranging
        // the moment they land.
        if CLLocationManager.isRangingAvailable() {
            locationManager.requestWhenInUseAuthorization()
            constraints.forEach { locationManager.startRangingBeacons(satisfying: $0) }
            locationManager.startUpdatingLocation()
        } else {
            print("Beacon ranging is not available on this device")
        }
    }

    func stopScanning() {
        print("\(type(of:self)): \(#function)")
        scanning = false
        locationManager.stopUpdatingLocation()
        constraints.forEach { locationManager.stopRangingBeacons(satisfying: $0) }
        detectionsByConstraint.removeAll()
    }

    private func getClosestBeacon(beacons: [RangedBeacon]) -> RangedBeacon? {
        // remove beacons with unknown proximity
        let filteredBeacons = beacons.filter({ $0.hasKnownProximity })
        // sort by distance (accuracy), with anything below zero at the end (really far ones show accuracy of -1)
        let sortedBeacons = filteredBeacons.sorted(by: {($0.accuracy < 0 ? 999 : $0.accuracy) < ($1.accuracy < 0 ? 999 : $1.accuracy)})

        return sortedBeacons.first
    }

    private func process(_ beacon: RangedBeacon) {
        let beaconId = beacon.id
        guard landmarkService.getLandmark(byBeacon: beaconId) != nil else { return }

        // increase the seen count
        if let count = beaconSeenCount[beaconId] {
            beaconSeenCount[beaconId] = count + 1
        } else {
            beaconSeenCount[beaconId] = 1
        }

        // get it again with the new count
        if let count = beaconSeenCount[beaconId] {

            if count >= MIN_SEEN_COUNT && notLastNearbyBeacon(beacon) {

                if enoughTimeSinceLastNotification(beacon: beacon) {
                    print("\(beaconId) is new")
                    lastNearbyBeaconId = beaconId
                    UserData.shared.updateLocation(beacon: beaconId)
                    beaconSeenCount.removeAll()  // reset the count
                }

            }
        }

    }

    private func notLastNearbyBeacon(_ beacon: RangedBeacon) -> Bool {
        lastNearbyBeaconId != beacon.id
    }

    private func enoughTimeSinceLastNotification(beacon: RangedBeacon) -> Bool {

        let beaconId = beacon.id

        if let lastNotification: Date = lastNotificationCache[beaconId] {
            if (beacon.timestamp.timeIntervalSince(lastNotification) < MIN_NOTIFICATION_SECONDS) {
                return false
            }
        }

        lastNotificationCache[beaconId] = beacon.timestamp
        return true
    }

    private func logAuthorizationStatus() {

        switch(authorizationStatus) {
        case .authorizedWhenInUse:
             print("Location permissions are authorizedWhenInUse")
        case .notDetermined:
            print("Location permissions have not been determined yet")
        case .denied:
            print("Location permissions are denied")
        case .restricted:
            print("Location permissions are restricted")
        default:
            print("Unexpected CLAuthorizationStatus \(authorizationStatus.rawValue)")
        }

    }

    // MARK: CLLocationManagerDelegate

    func locationManager(_ manager: CLLocationManager, didChangeAuthorization status: CLAuthorizationStatus) {
        authorizationStatus = status
        locationPermissionDenied = status == .denied || status == .restricted
        logAuthorizationStatus()
    }

    func locationManager(_ manager: CLLocationManager, didRange beacons: [CLBeacon], satisfying beaconConstraint: CLBeaconIdentityConstraint) {

        if simulationActive { return }

        // Store this constraint's cycle, then merge across all constraints —
        // the closest beacon overall decides, and an empty cycle for one park
        // leaves the other park's live detection intact.
        detectionsByConstraint[BeaconScanner.key(for: beaconConstraint)] = beacons.map { RangedBeacon(from: $0) }
        let ranged = detectionsByConstraint.values.flatMap { $0 }

        if let beacon = getClosestBeacon(beacons: ranged) {
            print("Closest: \(beacon.minor) \(beacon.proximityDescription) \(String(format:"%.2f", beacon.accuracy))")

            // An accuracy of under 30m triggers (was proximity near/immediate)
            if beacon.accuracy > 0 && beacon.accuracy < 30 {
                process(beacon)
            }
        } else {
            lastNearbyBeaconId = nil
        }

        #if DEBUG
        // copy into published var for debug view
        self.beacons = ranged.sorted(by: {($0.accuracy < 0 ? 999 : $0.accuracy) < ($1.accuracy < 0 ? 999 : $1.accuracy)})
        #endif

    }

    func locationManager(_ manager: CLLocationManager, rangingBeaconsDidFailFor region: CLBeaconRegion, withError error: Error) {

        logAuthorizationStatus()

        if authorizationStatus == CLAuthorizationStatus.authorizedWhenInUse {
            // The user granted location permission, Bluetooth is probably disabled
            print("Ranging failed. The user has granted location permission, so Bluetooth is probably disabled.")

            // Start the Bluetooth service so the user is prompted to enable Bluetooth
            let _ = BluetoothService.shared

        } else {
            // The user DID NOT grant location permission, the app will not be very usable
            print("Ranging failed because the user did NOT grant location permission.")
            // The app will show an Alert on startup
        }

    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        UserData.shared.updateCurrentLocation(location: location)
    }

}

#if DEBUG
// MARK: - Fake beacons (debug builds only)
//
// The simulator cannot range real iBeacons, so debug builds register the
// `warringtontalkingtrails://` URL scheme (declared in Info.plist, handled by
// WarringtonTalkingTrailsApp's .onOpenURL) and fake detections can be driven from the
// command line — or just use the ios/simulate_beacon.sh wrapper:
//
//   xcrun simctl openurl booted "warringtontalkingtrails://fakebeacon?major=17&minor=1016&distance=2.5"
//   xcrun simctl openurl booted "warringtontalkingtrails://fakebeacon/clear"
//
// Injection bypasses the seen-count/cooldown debouncing on purpose (dev loops
// shouldn't wait 60s); the debounce logic still governs real radio.
extension BeaconScanner {

    func injectSimulatedBeacon(_ beacon: BeaconID, accuracy: Double) {
        print("FakeBeacon: injecting \(beacon) accuracy=\(accuracy)")
        simulationActive = true
        beacons = [RangedBeacon(minor: beacon.minor, major: beacon.major, accuracy: accuracy, proximityDescription: "Simulated")]
        UserData.shared.updateLocation(beacon: beacon)
    }

    func clearSimulatedBeacons() {
        print("FakeBeacon: clearing")
        simulationActive = false
        beacons = []
        lastNearbyBeaconId = nil
    }
}

enum FakeBeacon {
    static func handle(url: URL) {
        guard url.scheme == "warringtontalkingtrails", url.host == "fakebeacon" else { return }
        if url.path == "/clear" {
            BeaconScanner.shared.clearSimulatedBeacons()
            return
        }
        let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        func number(_ name: String) -> Int? {
            components?.queryItems?.first(where: { $0.name == name })?.value.flatMap(Int.init)
        }
        guard let major = number("major"), let minor = number("minor") else {
            print("FakeBeacon: needs 'major' and 'minor' query items in \(url)")
            return
        }
        let distance = components?.queryItems?.first(where: { $0.name == "distance" })?.value
            .flatMap(Double.init) ?? 1.0
        BeaconScanner.shared.injectSimulatedBeacon(BeaconID(major: major, minor: minor), accuracy: distance)
    }
}
#endif
