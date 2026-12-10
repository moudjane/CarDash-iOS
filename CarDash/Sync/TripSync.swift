import Foundation
import SwiftData

/// Sends the recorded trips to the CarDash server with `PUT /trips/{id}` (see the API contract
/// in the CarDash-Web repo). The PUT replaces a trip with the same id, so sending twice is harmless.
///  - A trip is to send while `syncedAt` is nil; any change to it (`Trip.update`) resets it.
///  - Runs when a drive ends, when the app comes back to the foreground, and from Settings.
///  - The trip being recorded is skipped: it is sent once finished.
///  - A failure (server off, phone away from the network) stops the run; the next one retries.
@MainActor
@Observable
final class TripSync {
    enum Status: Equatable {
        case idle
        case sending(left: Int)
        case done(Date)
        case failed(String)
    }

    private(set) var status = Status.idle

    /// Base URL with the `/api` prefix, e.g. `https://cardash.example.com/api`.
    /// A new server has none of the trips: changing it marks them all to send again.
    var serverURL: String {
        didSet {
            guard serverURL != oldValue else { return }
            UserDefaults.standard.set(serverURL, forKey: "serverURL")
            markAllToSend()
        }
    }
    var apiKey: String {
        didSet { Keychain.set(apiKey, for: "apiKey") }
    }

    var isConfigured: Bool { baseURL != nil && !apiKey.isEmpty }

    private let context: ModelContext
    private let recordingID: () -> UUID?
    private var running = false

    init(context: ModelContext, recordingID: @escaping () -> UUID?) {
        self.context = context
        self.recordingID = recordingID
        serverURL = UserDefaults.standard.string(forKey: "serverURL") ?? ""
        apiKey = Keychain.get("apiKey") ?? ""
    }

    // MARK: Sync

    private func markAllToSend() {
        let sent = FetchDescriptor<Trip>(predicate: #Predicate { $0.syncedAt != nil })
        guard let trips = try? context.fetch(sent), !trips.isEmpty else { return }
        for trip in trips { trip.syncedAt = nil }
        try? context.save()
    }

    func syncPending() {
        guard isConfigured, !running else { return }
        running = true
        Task {
            await run()
            running = false
        }
    }

    private func run() async {
        let descriptor = FetchDescriptor<Trip>(predicate: #Predicate { $0.syncedAt == nil },
                                               sortBy: [SortDescriptor(\.start)])
        let current = recordingID()
        let todo = ((try? context.fetch(descriptor)) ?? []).filter { $0.id != current }
        for (i, trip) in todo.enumerated() {
            status = .sending(left: todo.count - i)
            do {
                let body = try Self.encoder.encode(TripPayload(trip))
                try await Self.send(try request("PUT", path: "trips/\(trip.id.uuidString.lowercased())", body: body))
                trip.syncedAt = .now
                try? context.save()
            } catch {
                status = .failed(error.localizedDescription)
                return
            }
        }
        status = .done(.now)
    }

    /// Checks the URL and the key with `GET /trips`.
    func testConnection() async -> String {
        do {
            try await Self.send(try request("GET", path: "trips"))
            return "Connecté"
        } catch {
            return error.localizedDescription
        }
    }

    // MARK: HTTP

    private var baseURL: URL? {
        let text = serverURL.trimmingCharacters(in: .whitespaces)
        guard let url = URL(string: text), url.scheme == "http" || url.scheme == "https", url.host() != nil else { return nil }
        return url
    }

    private func request(_ method: String, path: String, body: Data? = nil) throws -> URLRequest {
        guard let baseURL else { throw SyncError("Adresse du serveur invalide") }
        var r = URLRequest(url: baseURL.appending(path: path), timeoutInterval: 20)
        r.httpMethod = method
        r.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        if let body {
            r.httpBody = body
            r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        return r
    }

    nonisolated private static func send(_ request: URLRequest) async throws {
        let (_, response) = try await URLSession.shared.data(for: request)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        switch code {
        case 200..<300: return
        case 401: throw SyncError("Clé d'API refusée")
        case 404: throw SyncError("Adresse introuvable (oubli de /api ?)")
        default: throw SyncError("Le serveur a répondu \(code)")
        }
    }

    nonisolated static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601 // 2026-12-03T08:12:00Z
        return e
    }()
}

struct SyncError: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

/// A trip in the server's JSON format: long field names, `fuelSource` in capitals.
/// Nil optionals are left out of the JSON; the server reads them as null.
struct TripPayload: Encodable, Sendable {
    let startedAt: Date
    let endedAt: Date
    let distanceKm: Double
    let movingSeconds: Double
    let evSeconds: Double
    let evKm: Double
    let engineSeconds: Double
    let maxSpeed: Double
    let fuelUsedLitres: Double
    let kwhOut: Double
    let kwhRegen: Double
    let maxKw: Double
    let maxRegenKw: Double
    let fuelSource: String
    let fuelStartPct: Double?
    let fuelEndPct: Double?
    let socStart: Double?
    let socEnd: Double?
    let socMin: Double?
    let socMax: Double?
    let coolantMax: Double?
    let hvTempMax: Double?
    let ambient: Double?
    let points: [TripPoint]

    @MainActor init(_ trip: Trip) {
        self.init(stats: trip.stats, points: trip.points)
    }

    init(stats s: TripStats, points: [TripPoint]) {
        startedAt = s.start
        endedAt = s.end
        distanceKm = s.distanceKm
        movingSeconds = s.movingS
        evSeconds = s.evS
        evKm = s.evKm
        engineSeconds = s.engineS
        maxSpeed = s.maxSpeed
        fuelUsedLitres = s.fuelUsedL
        kwhOut = s.kwhOut
        kwhRegen = s.kwhRegen
        maxKw = s.maxKw
        maxRegenKw = s.maxRegenKw
        fuelSource = s.fuelSource.rawValue.uppercased()
        fuelStartPct = s.fuelStartPct
        fuelEndPct = s.fuelEndPct
        socStart = s.socStart
        socEnd = s.socEnd
        socMin = s.socMin
        socMax = s.socMax
        coolantMax = s.coolantMax
        hvTempMax = s.hvTempMax
        ambient = s.ambient
        self.points = points
    }
}
