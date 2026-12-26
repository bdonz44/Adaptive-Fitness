import CoreLocation
import Foundation

/// One rough location fix (city-level accuracy is plenty) for the garage weather.
/// Asked only when "Garage weather" is on and the app opens.
@MainActor
final class WeatherService: NSObject, CLLocationManagerDelegate {
    static let shared = WeatherService()
    private let manager = CLLocationManager()
    private var waiting: [CheckedContinuation<CLLocation?, Never>] = []

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyReduced
    }

    var denied: Bool { [.denied, .restricted].contains(manager.authorizationStatus) }

    func location() async -> CLLocation? {
        if let l = manager.location, Date().timeIntervalSince(l.timestamp) < 6 * 3600 { return l }
        if denied { return nil }
        return await withCheckedContinuation { c in
            waiting.append(c)
            if manager.authorizationStatus == .notDetermined { manager.requestWhenInUseAuthorization() } else { manager.requestLocation() }
        }
    }

    private func finish(_ l: CLLocation?) {
        let w = waiting
        waiting = []
        for c in w { c.resume(returning: l) }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ m: CLLocationManager) {
        Task { @MainActor in
            switch m.authorizationStatus {
            case .authorizedWhenInUse, .authorizedAlways: if !waiting.isEmpty { manager.requestLocation() }
            case .denied, .restricted: finish(nil)
            default: break
            }
        }
    }

    nonisolated func locationManager(_ m: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        let l = locations.last
        Task { @MainActor in finish(l) }
    }

    nonisolated func locationManager(_ m: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in finish(nil) }
    }
}
