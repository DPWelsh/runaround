import CoreLocation
import Observation

/// Tracks the run with the phone's GPS, including while the screen is off.
@Observable
final class Recorder: NSObject, CLLocationManagerDelegate {
    var here: CLLocation?
    var denied = false
    private let manager = CLLocationManager()
    private weak var store: AppStore?
    private var last: CLLocation?

    func attach(_ store: AppStore) {
        self.store = store
        manager.delegate = self
        manager.activityType = .fitness
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.distanceFilter = 5
        manager.requestWhenInUseAuthorization()
        manager.startUpdatingLocation()
    }

    func start(plan: RunPlan) {
        last = nil
        store?.active = RunSession(planID: plan.id, planTitle: plan.title)
        manager.allowsBackgroundLocationUpdates = true
        manager.pausesLocationUpdatesAutomatically = false
        manager.showsBackgroundLocationIndicator = true
        manager.startUpdatingLocation()
    }

    func pause() {
        guard store?.active?.pausedAt == nil else { return }
        store?.active?.pausedAt = Date()
    }

    func resume() {
        guard let since = store?.active?.pausedAt else { return }
        store?.active?.pausedSeconds = (store?.active?.pausedSeconds ?? 0) + Date().timeIntervalSince(since)
        store?.active?.pausedAt = nil
        last = nil // do not count the ground covered while paused
    }

    func finish() -> RunSession? {
        resume()
        manager.allowsBackgroundLocationUpdates = false
        guard var session = store?.active else { return nil }
        session.endedAt = Date()
        store?.active = nil
        store?.sessions.append(session)
        return session
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        denied = manager.authorizationStatus == .denied || manager.authorizationStatus == .restricted
        if !denied { manager.startUpdatingLocation() }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        for fix in locations where fix.horizontalAccuracy >= 0 && fix.horizontalAccuracy <= 30 {
            here = fix
            guard let active = store?.active, !active.paused else { continue }
            if let last { store?.active?.metres += fix.distance(from: last) }
            last = fix
            store?.active?.points.append(TrackPoint(
                lat: fix.coordinate.latitude, lon: fix.coordinate.longitude, alt: fix.altitude, t: fix.timestamp))
        }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {}
}
