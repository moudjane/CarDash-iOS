import CoreLocation
import MapKit
import SwiftUI

/// The trip's route on an Apple map: green where the car drove on electricity, orange with
/// the petrol engine, start and arrival markers.
struct RouteMapView: View {
    let points: [TripPoint]
    var interactive = true

    var body: some View {
        let segments = TripRoute.segments(points)
        let all = segments.flatMap(\.points)
        Map(initialPosition: .rect(Self.boundingRect(all)), interactionModes: interactive ? .all : []) {
            ForEach(Array(segments.enumerated()), id: \.offset) { _, seg in
                MapPolyline(coordinates: seg.points.map(\.coordinate))
                    .stroke(seg.electric ? Color.green : Color.orange,
                            style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
            }
            if let start = all.first {
                Marker("Départ", systemImage: "flag.fill", coordinate: start.coordinate).tint(.blue)
            }
            if let end = all.last, all.count > 1 {
                Marker("Arrivée", systemImage: "flag.checkered", coordinate: end.coordinate).tint(.red)
            }
        }
        .mapStyle(.standard(elevation: .realistic, pointsOfInterest: .excludingAll))
        .mapControlVisibility(interactive ? .automatic : .hidden)
    }

    /// The route's bounding box, with a margin so the line doesn't touch the edges.
    static func boundingRect(_ points: [GeoPoint]) -> MKMapRect {
        let rects = points.map { MKMapRect(origin: MKMapPoint($0.coordinate), size: MKMapSize(width: 0, height: 0)) }
        guard var rect = rects.first else { return .world }
        for r in rects.dropFirst() { rect = rect.union(r) }
        let margin = max(rect.width, rect.height) * 0.2 + 500
        return rect.insetBy(dx: -margin, dy: -margin)
    }
}

/// Full-screen route, opened from the trip page.
struct RouteMapSheet: View {
    let points: [TripPoint]
    let title: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            RouteMapView(points: points)
                .ignoresSafeArea(edges: .bottom)
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Fermer", systemImage: "xmark") { dismiss() }
                    }
                }
                .safeAreaInset(edge: .bottom) { RouteLegend().padding() }
        }
    }
}

struct RouteLegend: View {
    var body: some View {
        HStack(spacing: 16) {
            Label("Électrique", systemImage: "circle.fill").labelStyle(TintedIconLabel(color: .green))
            Label("Moteur thermique", systemImage: "circle.fill").labelStyle(TintedIconLabel(color: .orange))
        }
        .font(.caption.weight(.medium))
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .glassEffect(.regular, in: .capsule)
    }
}

extension GeoPoint {
    var coordinate: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: lat, longitude: lon) }
}
