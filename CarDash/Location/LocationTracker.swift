import CoreLocation
import Foundation

/// Follows the phone's position while a live OBD session runs, to draw the trip's route.
/// Uses the iOS 17+ async location API tuned for driving; a background activity session
/// keeps it going when the screen locks (blue pill in the status bar).
@MainActor
@Observable
final class LocationTracker {

    enum Status: Equatable {
        case notStarted
        case active
        case denied          // the user refused location for the app
        case unavailable     // no fix (tunnel, airplane mode…)
    }

    private(set) var status = Status.notStarted
    private(set) var latest: CLLocation?

    private var task: Task<Void, Never>?
    private var service: CLServiceSession?
    private var background: CLBackgroundActivitySession?

    /// The latest position if it is recent enough to belong to the current frame.
    func currentCoordinate(at now: Date = .now) -> GeoPoint? {
        guard let l = latest, now.timeIntervalSince(l.timestamp) < 5, l.horizontalAccuracy >= 0, l.horizontalAccuracy < 100 else {
            return nil
        }
        return GeoPoint(lat: l.coordinate.latitude, lon: l.coordinate.longitude)
    }

    func start() {
        guard task == nil else { return }
        service = CLServiceSession(authorization: .whenInUse) // asks for permission the first time
        background = CLBackgroundActivitySession()
        task = Task { [weak self] in
            do {
                for try await update in CLLocationUpdate.liveUpdates(.automotiveNavigation) {
                    guard let self else { return }
                    if update.authorizationDenied || update.authorizationDeniedGlobally {
                        self.status = .denied
                    } else if let location = update.location {
                        self.latest = location
                        self.status = .active
                    } else if update.locationUnavailable {
                        self.status = .unavailable
                    }
                }
            } catch {
                self?.status = .unavailable
            }
        }
    }

    func stop() {
        task?.cancel()
        task = nil
        background?.invalidate()
        background = nil
        service?.invalidate()
        service = nil
        latest = nil
        if status != .denied { status = .notStarted }
    }
}

/// A GPS position, without CoreLocation so trip maths stay plain values.
struct GeoPoint: Codable, Sendable, Equatable {
    var lat: Double
    var lon: Double
}
