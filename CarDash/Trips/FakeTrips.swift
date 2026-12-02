import Foundation
import SwiftData

/// Fills the history with plausible trips made from the demo drive, for screenshots and
/// design work without a car. Launch argument `-fakeTrips` (replaces the history).
enum FakeTrips {
    /// Builds the trips in the background, then stores them on the main actor.
    static func generate(into container: ModelContainer, count: Int = 14) {
        Task.detached(priority: .utility) {
            var made: [(TripStats, [TripPoint])] = []
            let now = Date.now
            for i in 0..<count {
                let start = now.addingTimeInterval(-3600 - Double(i) * 0.8 * 86_400 - Double.random(in: 0...14_400))
                let duration = 6 * 60 + Int.random(in: 0..<(40 * 60))
                let offset = Int.random(in: 0..<5000)
                let pace = 1 + Int.random(in: 0..<3) // more or less stop-and-go
                var acc = TripAccumulator(start: start)
                // A wandering route from a random point around a city centre.
                var lat = 48.80 + Double.random(in: 0...0.1)
                var lon = 2.25 + Double.random(in: 0...0.2)
                var heading = Double.random(in: 0..<(2 * .pi))
                for s in 0...duration {
                    let f = DemoDrive.frame(offset + s * pace)
                    let v = DashValues.from(standard: f.standard, toyota: f.toyota)
                    let metres = (v.speed ?? 0) / 3.6
                    heading += Double.random(in: -0.08...0.08)
                    lat += metres * cos(heading) / 111_000
                    lon += metres * sin(heading) / (111_000 * cos(lat * .pi / 180))
                    acc.add(start.addingTimeInterval(Double(s)), v, location: GeoPoint(lat: lat, lon: lon))
                }
                made.append((acc.current, acc.points))
            }
            let trips = made
            await MainActor.run {
                let context = container.mainContext
                try? context.delete(model: Trip.self)
                for (stats, points) in trips { context.insert(Trip(stats: stats, points: points)) }
                try? context.save()
            }
        }
    }
}
