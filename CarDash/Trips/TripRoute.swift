import Foundation

/// A trip's route as stretches of the same driving mode, for the map: electric (green) or
/// petrol engine (orange). Consecutive stretches share their boundary point, so the line
/// on the map has no gap where the mode changes.
struct RouteSegment: Sendable, Equatable {
    let electric: Bool
    let points: [GeoPoint]
}

enum TripRoute {
    /// Points without a position (no GPS fix, or a trip recorded before GPS) are skipped.
    static func segments(_ points: [TripPoint]) -> [RouteSegment] {
        var out: [RouteSegment] = []
        var current: [GeoPoint] = []
        var electric = false
        for p in points {
            guard let loc = p.location else { continue }
            // Stopped points keep the mode of the stretch they are in (a red light is not "petrol").
            let ev = (p.speed ?? 0) < TripAccumulator.movingKmh ? electric : p.isEV
            if current.isEmpty {
                electric = ev
                current = [loc]
            } else if ev == electric {
                current.append(loc)
            } else {
                current.append(loc)
                out.append(RouteSegment(electric: electric, points: current))
                electric = ev
                current = [loc]
            }
        }
        if current.count >= 2 { out.append(RouteSegment(electric: electric, points: current)) }
        return out
    }

    /// Whether the trip has enough positions to draw a route.
    static func hasRoute(_ points: [TripPoint]) -> Bool {
        points.lazy.filter { $0.location != nil }.prefix(2).count == 2
    }
}
