import CoreLocation
import RumboKit

/// The position of the iPhone. It listens while a screen shows the map, and in the background only during a trip.
@MainActor
final class LocationSource: NSObject {
    enum Access { case unknown, refused, vague, allowed }

    var onFix: ((Fix) -> Void)?
    var onAccess: ((Access) -> Void)?
    /// There has been a position since it last began to listen, so that one is where the iPhone is now.
    private(set) var fresh = false
    /// Where iOS last knew the iPhone to be, maybe some time ago.
    var last: Coordinate? { manager.location.map { Coordinate($0.coordinate) } }
    private let manager = CLLocationManager()
    private var listening = false
    private var watching = false
    private var guiding = false
    private var rehearsal: Timer?

    override init() {
        super.init()
        manager.delegate = self
        manager.activityType = .automotiveNavigation
        manager.pausesLocationUpdatesAutomatically = false
        manager.showsBackgroundLocationIndicator = true
    }

    /// A screen of the app, on the iPhone or in the car, is in front.
    func watch(_ on: Bool) {
        guard on != watching else { return }
        watching = on
        if on, manager.authorizationStatus == .notDetermined { manager.requestWhenInUseAuthorization() }
        apply()
    }

    func guide(_ on: Bool) {
        guard on != guiding else { return }
        guiding = on
        apply()
    }

    private func apply() {
        guard rehearsal == nil else { return }
        manager.desiredAccuracy = guiding ? kCLLocationAccuracyBestForNavigation : kCLLocationAccuracyBest
        manager.distanceFilter = kCLDistanceFilterNone
        manager.allowsBackgroundLocationUpdates = guiding
        if listening != (guiding || watching) { fresh = false }
        listening = guiding || watching
        if listening { manager.startUpdatingLocation() } else { manager.stopUpdatingLocation() }
        Diagnostics.log("GPS \(guiding ? "for a trip" : watching ? "for the map" : "off")")
    }

    // MARK: Made-up positions

    /// Stands still somewhere, to try the app.
    func stand(at place: Coordinate, course: Double? = nil) {
        manager.stopUpdatingLocation()
        rehearse { Fix(place, accuracy: 5, speed: 0, course: course, time: Date.timeIntervalSinceReferenceDate) }
    }

    /// Drives a route by itself, slower near the turns, from a number of metres.
    func drive(_ route: Route, from start: Double = 0, speed: Double = 13) {
        manager.stopUpdatingLocation()
        var metres = start
        rehearse {
            let toTurn = route.steps.first { $0.at > metres }.map { $0.at - metres } ?? 0
            let now = min(speed, max(5, toTurn / 5))
            metres = min(metres + now, route.length)
            guard let here = route.point(at: metres) else { return nil }
            let arrived = metres >= route.length
            return Fix(here.coordinate, accuracy: 5, speed: arrived ? 0 : now, course: here.bearing, time: Date.timeIntervalSinceReferenceDate)
        }
    }

    func stopPretending() {
        guard rehearsal != nil else { return }
        rehearsal?.invalidate()
        rehearsal = nil
        listening = false
        apply()
    }

    private func tell(_ fix: Fix) {
        fresh = true
        onFix?(fix)
    }

    private func rehearse(_ next: @escaping @MainActor () -> Fix?) {
        rehearsal?.invalidate()
        let send: @MainActor () -> Void = { [weak self] in if let fix = next() { self?.tell(fix) } }
        let timer = Timer(timeInterval: 1, repeats: true) { _ in MainActor.assumeIsolated { send() } }
        RunLoop.main.add(timer, forMode: .common) // it goes on while a list is being scrolled
        rehearsal = timer
        send()
    }
}

extension LocationSource: CLLocationManagerDelegate {
    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        MainActor.assumeIsolated {
            let access: Access
            switch self.manager.authorizationStatus {
            case .notDetermined: access = .unknown
            case .authorizedAlways, .authorizedWhenInUse: access = self.manager.accuracyAuthorization == .fullAccuracy ? .allowed : .vague
            default: access = .refused
            }
            Diagnostics.log("GPS access: \(access)")
            onAccess?(access)
            if access == .allowed || access == .vague { apply() }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let last = locations.last, last.horizontalAccuracy >= 0, abs(last.timestamp.timeIntervalSinceNow) < 15 else { return }
        // In a queue the course may point anywhere, and the GPS says so.
        let course = last.course >= 0 && last.courseAccuracy <= 30 && last.speed > 0.8 ? last.course : nil
        let fix = Fix(Coordinate(last.coordinate), accuracy: last.horizontalAccuracy, speed: last.speed, course: course, time: last.timestamp.timeIntervalSinceReferenceDate)
        MainActor.assumeIsolated {
            guard rehearsal == nil else { return }
            tell(fix)
            // Not from the beginning: iOS starts with the last place it knew, and then it would stay quiet about this one
            // until the car moves.
            if !guiding, fix.accuracy <= 30, self.manager.distanceFilter != 5 { self.manager.distanceFilter = 5 }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Diagnostics.log("GPS failed: \(error.localizedDescription)")
    }
}
