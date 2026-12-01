import CoreLocation
import Foundation
import Observation
import SwiftUI
import UIKit

struct RunPlan: Codable, Identifiable, Hashable {
    let id: String
    let number: Int
    let title: String
    let blurb: String
    let loopKm: Double
    let stops: [Stop]
    let extras: [Stop]
}

struct Stop: Codable, Identifiable, Hashable {
    let id: String
    let n: Int?
    let name: String
    let kind: String
    let systems: [String]
    let address: String
    let routeAddress: String
    let phone: String
    let person: String
    let hook: String
    let pastNote: String
    let bookingLink: String
    let isNew: Bool
    let lat: Double
    let lon: Double

    var coordinate: CLLocationCoordinate2D { .init(latitude: lat, longitude: lon) }
    var location: CLLocation { .init(latitude: lat, longitude: lon) }
}

enum Outcome: String, Codable, CaseIterable, Identifiable {
    case metOwner, leftCard, comeBack, notInterested, closed
    var id: String { rawValue }
    var label: String {
        switch self {
        case .metOwner: "Met the owner"
        case .leftCard: "Left a card"
        case .comeBack: "Come back"
        case .notInterested: "Not interested"
        case .closed: "Closed"
        }
    }
    var symbol: String {
        switch self {
        case .metOwner: "person.fill.checkmark"
        case .leftCard: "rectangle.portrait.on.rectangle.portrait"
        case .comeBack: "arrow.uturn.backward"
        case .notInterested: "hand.raised"
        case .closed: "lock"
        }
    }
}

struct Visit: Codable, Hashable {
    var stopID: String
    var outcome: Outcome
    var note: String
    var at: Date
}

struct TrackPoint: Codable, Hashable {
    let lat: Double
    let lon: Double
    let alt: Double
    let t: Date
}

struct RunSession: Codable, Identifiable, Hashable {
    var id = UUID()
    var planID: String
    var planTitle: String
    var startedAt = Date()
    var endedAt: Date?
    var points: [TrackPoint] = []
    var metres: Double = 0
    var stravaActivityID: Int?
    /// Optional so runs saved before pausing existed still load.
    var pausedAt: Date?
    var pausedSeconds: TimeInterval?

    var paused: Bool { pausedAt != nil && endedAt == nil }
    /// Moving time: the clock stops while the run is paused.
    var seconds: TimeInterval {
        (endedAt ?? pausedAt ?? Date()).timeIntervalSince(startedAt) - (pausedSeconds ?? 0)
    }
}

/// Everything the app remembers, kept as two small files on the phone.
@Observable
final class AppStore {
    let plans: [RunPlan]
    var visits: [String: Visit] = [:] { didSet { save(visits, "visits.json") } }
    var sessions: [RunSession] = [] { didSet { save(sessions, "sessions.json") } }
    var active: RunSession?

    init() {
        // Your own runs live in runs.local.json, which is not in the public repo. Without it the app shows samples.
        let url = Bundle.main.url(forResource: "runs.local", withExtension: "json")
            ?? Bundle.main.url(forResource: "runs.sample", withExtension: "json")
        plans = url.flatMap { try? Data(contentsOf: $0) }
            .flatMap { try? JSONDecoder().decode([RunPlan].self, from: $0) } ?? []
        visits = load("visits.json") ?? [:]
        sessions = load("sessions.json") ?? []
    }

    func done(in plan: RunPlan) -> Int { plan.stops.filter { visits[$0.id] != nil }.count }

    func nextStop(in plan: RunPlan) -> Stop? { plan.stops.first { visits[$0.id] == nil } }

    func visits(during session: RunSession, plan: RunPlan) -> [Visit] {
        let end = session.endedAt ?? Date()
        return plan.stops.compactMap { visits[$0.id] }.filter { $0.at >= session.startedAt && $0.at <= end }
    }

    private func file(_ name: String) -> URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent(name)
    }

    private func save<T: Encodable>(_ value: T, _ name: String) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        try? encoder.encode(value).write(to: file(name), options: .atomic)
    }

    private func load<T: Decodable>(_ name: String) -> T? {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? Data(contentsOf: file(name))).flatMap { try? decoder.decode(T.self, from: $0) }
    }
}

/// Daniel Welsh Design look: warm paper, dark ink, one deep red, Scanline for headlines and numbers.
enum Brand {
    static let paper = Color(red: 0xF3 / 255, green: 0xF0 / 255, blue: 0xE9 / 255)
    static let paperDeep = Color(red: 0xEA / 255, green: 0xE6 / 255, blue: 0xDD / 255)
    static let ink = Color(red: 0x1F / 255, green: 0x21 / 255, blue: 0x1E / 255)
    static let muted = Color(red: 0x5E / 255, green: 0x60 / 255, blue: 0x59 / 255)
    static let accent = Color(red: 0xA4 / 255, green: 0x3E / 255, blue: 0x35 / 255)
    static let rule = Color(red: 0x1F / 255, green: 0x21 / 255, blue: 0x1E / 255).opacity(0.18)
    static let strava = Color(red: 0xFC / 255, green: 0x4C / 255, blue: 0x02 / 255)

    /// Headlines and numbers. Falls back to the system font if the Scanline files are not in the build.
    static func black(_ size: CGFloat) -> Font { .custom("Scanline-Black", size: size) }
    /// Small spaced labels.
    static func label(_ size: CGFloat = 13) -> Font { .custom("Scanline-Medium", size: size) }
}

/// Walking directions through these doors, in order, from where you are now.
/// Google Maps when it is installed, otherwise Apple Maps to the first door.
func directionsURL(to stops: [Stop]) -> URL? {
    guard let first = stops.first, let last = stops.last else { return nil }
    let hasGoogle = URL(string: "comgooglemaps://").map { UIApplication.shared.canOpenURL($0) } ?? false
    guard hasGoogle else { return URL(string: "http://maps.apple.com/?daddr=\(first.lat),\(first.lon)&dirflg=w") }
    var parts = URLComponents(string: "https://www.google.com/maps/dir/")!
    parts.queryItems = [
        .init(name: "api", value: "1"),
        .init(name: "travelmode", value: "walking"),
        .init(name: "destination", value: "\(last.lat),\(last.lon)"),
    ]
    let between = stops.dropLast().map { "\($0.lat),\($0.lon)" }
    if !between.isEmpty { parts.queryItems?.append(.init(name: "waypoints", value: between.joined(separator: "|"))) }
    return parts.url
}

func formatKm(_ metres: Double) -> String { String(format: "%.2f km", metres / 1000) }

func formatClock(_ seconds: TimeInterval) -> String {
    let s = Int(max(0, seconds))
    return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60)
        : String(format: "%d:%02d", s / 60, s % 60)
}
