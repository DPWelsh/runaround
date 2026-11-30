import AuthenticationServices
import Foundation
import Observation
import Security
import UIKit

enum StravaError: LocalizedError {
    case notSetUp, cancelled, refused(String), noWatchRun
    var errorDescription: String? {
        switch self {
        case .notSetUp: "Add your Strava keys in Settings first."
        case .cancelled: "Strava sign-in was cancelled."
        case .refused(let why): "Strava said no: \(why)"
        case .noWatchRun: "Your watch run is not on Strava yet. Sync the watch, wait a minute, then try again."
        }
    }
}

/// Signs in to Strava and posts a finished run as an activity.
@Observable
final class Strava: NSObject, ASWebAuthenticationPresentationContextProviding {
    var connected = Keychain.get("strava.refresh") != nil
    var athlete = UserDefaults.standard.string(forKey: "strava.athlete") ?? ""

    var clientID: String {
        get { Keychain.get("strava.clientID") ?? "" }
        set { Keychain.set(newValue.trimmingCharacters(in: .whitespaces), "strava.clientID") }
    }
    var clientSecret: String {
        get { Keychain.get("strava.clientSecret") ?? "" }
        set { Keychain.set(newValue.trimmingCharacters(in: .whitespaces), "strava.clientSecret") }
    }

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first ?? ASPresentationAnchor()
    }

    @MainActor
    func connect() async throws {
        guard !clientID.isEmpty, !clientSecret.isEmpty else { throw StravaError.notSetUp }
        var parts = URLComponents(string: "https://www.strava.com/oauth/mobile/authorize")!
        parts.queryItems = [
            .init(name: "client_id", value: clientID),
            .init(name: "redirect_uri", value: "clinicruns://localhost"),
            .init(name: "response_type", value: "code"),
            .init(name: "approval_prompt", value: "auto"),
            .init(name: "scope", value: "activity:write,activity:read_all"),
        ]
        let callback: URL = try await withCheckedThrowingContinuation { done in
            let session = ASWebAuthenticationSession(url: parts.url!, callbackURLScheme: "clinicruns") { url, _ in
                if let url { done.resume(returning: url) } else { done.resume(throwing: StravaError.cancelled) }
            }
            session.presentationContextProvider = self
            session.start()
        }
        let items = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems ?? []
        guard let code = items.first(where: { $0.name == "code" })?.value else {
            throw StravaError.refused(items.first(where: { $0.name == "error" })?.value ?? "no code")
        }
        try await exchange(["code": code, "grant_type": "authorization_code"])
    }

    func disconnect() {
        ["strava.refresh", "strava.access"].forEach(Keychain.remove)
        UserDefaults.standard.removeObject(forKey: "strava.expires")
        connected = false
        athlete = ""
    }

    /// Finds the run your watch recorded for this session and writes the clinic summary onto it.
    /// Returns that run's Strava activity number.
    func addToWatchRun(_ session: RunSession, name: String, description: String) async throws -> Int {
        let token = try await accessToken()
        let end = session.endedAt ?? Date()
        var parts = URLComponents(string: "https://www.strava.com/api/v3/athlete/activities")!
        parts.queryItems = [
            .init(name: "after", value: String(Int(session.startedAt.timeIntervalSince1970) - 1800)),
            .init(name: "before", value: String(Int(end.timeIntervalSince1970) + 1800)),
            .init(name: "per_page", value: "30"),
        ]
        var list = URLRequest(url: parts.url!)
        list.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let (data, response) = try await URLSession.shared.data(for: list)
        if let http = response as? HTTPURLResponse, http.statusCode >= 400 { throw StravaError.refused("error \(http.statusCode)") }
        let runs = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]] ?? []
        let stamp = ISO8601DateFormatter()
        // The watch run is the one whose time overlaps this session the most.
        var best: (id: Int, overlap: TimeInterval)?
        for run in runs {
            guard let id = run["id"] as? Int, let text = run["start_date"] as? String, let began = stamp.date(from: text) else { continue }
            let finished = began.addingTimeInterval(run["elapsed_time"] as? TimeInterval ?? 0)
            let overlap = min(finished, end).timeIntervalSince(max(began, session.startedAt))
            if overlap > 0, overlap > (best?.overlap ?? 0) { best = (id, overlap) }
        }
        guard let best else { throw StravaError.noWatchRun }
        var update = URLRequest(url: URL(string: "https://www.strava.com/api/v3/activities/\(best.id)")!)
        update.httpMethod = "PUT"
        update.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        update.setValue("application/json", forHTTPHeaderField: "Content-Type")
        _ = try await send(update, body: try JSONSerialization.data(withJSONObject: ["name": name, "description": description]))
        return best.id
    }

    /// Posts the phone's own recording as a new run. Use only when no watch recorded it. Returns the Strava activity number once Strava has processed it.
    func post(_ session: RunSession, name: String, description: String) async throws -> Int? {
        let token = try await accessToken()
        let boundary = "clinicruns-\(UUID().uuidString)"
        var body = Data()
        func field(_ key: String, _ value: String) {
            body.append("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(key)\"\r\n\r\n\(value)\r\n".data(using: .utf8)!)
        }
        field("data_type", "gpx")
        field("sport_type", "Run")
        field("name", name)
        field("description", description)
        field("external_id", session.id.uuidString)
        body.append("--\(boundary)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"run.gpx\"\r\nContent-Type: application/gpx+xml\r\n\r\n".data(using: .utf8)!)
        body.append(gpx(session, name: name).data(using: .utf8)!)
        body.append("\r\n--\(boundary)--\r\n".data(using: .utf8)!)

        var request = URLRequest(url: URL(string: "https://www.strava.com/api/v3/uploads")!)
        request.httpMethod = "POST"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        var reply = try await send(request, body: body)
        guard let uploadID = reply["id"] as? Int else { throw StravaError.refused("no upload number") }

        for _ in 0..<8 {
            if let problem = reply["error"] as? String, !problem.isEmpty { throw StravaError.refused(problem) }
            if let activity = reply["activity_id"] as? Int { return activity }
            try await Task.sleep(for: .seconds(2))
            var check = URLRequest(url: URL(string: "https://www.strava.com/api/v3/uploads/\(uploadID)")!)
            check.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            reply = try await send(check, body: nil)
        }
        return nil
    }

    private func accessToken() async throws -> String {
        let expires = UserDefaults.standard.double(forKey: "strava.expires")
        if let token = Keychain.get("strava.access"), expires > Date().timeIntervalSince1970 + 120 { return token }
        guard let refresh = Keychain.get("strava.refresh") else { throw StravaError.notSetUp }
        try await exchange(["refresh_token": refresh, "grant_type": "refresh_token"])
        guard let token = Keychain.get("strava.access") else { throw StravaError.notSetUp }
        return token
    }

    private func exchange(_ extra: [String: String]) async throws {
        var request = URLRequest(url: URL(string: "https://www.strava.com/oauth/token")!)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let fields = ["client_id": clientID, "client_secret": clientSecret].merging(extra) { $1 }
        let reply = try await send(request, body: try JSONSerialization.data(withJSONObject: fields))
        guard let access = reply["access_token"] as? String, let refresh = reply["refresh_token"] as? String else {
            throw StravaError.refused(reply["message"] as? String ?? "sign-in failed")
        }
        Keychain.set(access, "strava.access")
        Keychain.set(refresh, "strava.refresh")
        UserDefaults.standard.set(reply["expires_at"] as? Double ?? 0, forKey: "strava.expires")
        if let person = reply["athlete"] as? [String: Any], let first = person["firstname"] as? String {
            UserDefaults.standard.set(first, forKey: "strava.athlete")
            await MainActor.run { athlete = first }
        }
        await MainActor.run { connected = true }
    }

    private func send(_ request: URLRequest, body: Data?) async throws -> [String: Any] {
        let data: Data
        let response: URLResponse
        if let body {
            (data, response) = try await URLSession.shared.upload(for: request, from: body)
        } else {
            (data, response) = try await URLSession.shared.data(for: request)
        }
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        if let http = response as? HTTPURLResponse, http.statusCode >= 400 {
            throw StravaError.refused(json["message"] as? String ?? json["error"] as? String ?? "error \(http.statusCode)")
        }
        return json
    }
}

func gpx(_ session: RunSession, name: String) -> String {
    let stamp = ISO8601DateFormatter()
    let safe = name.replacingOccurrences(of: "&", with: "and").replacingOccurrences(of: "<", with: "")
    let points = session.points.map {
        "<trkpt lat=\"\($0.lat)\" lon=\"\($0.lon)\"><ele>\(String(format: "%.1f", $0.alt))</ele><time>\(stamp.string(from: $0.t))</time></trkpt>"
    }.joined(separator: "\n")
    return """
    <?xml version="1.0" encoding="UTF-8"?>
    <gpx version="1.1" creator="Runaround" xmlns="http://www.topografix.com/GPX/1/1">
    <metadata><time>\(stamp.string(from: session.startedAt))</time></metadata>
    <trk><name>\(safe)</name><type>running</type><trkseg>
    \(points)
    </trkseg></trk>
    </gpx>
    """
}

enum Keychain {
    private static func query(_ key: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "ai.routiq.clinicruns", kSecAttrAccount as String: key]
    }
    static func get(_ key: String) -> String? {
        var q = query(key)
        q[kSecReturnData as String] = true
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }
    static func set(_ value: String, _ key: String) {
        SecItemDelete(query(key) as CFDictionary)
        guard !value.isEmpty else { return }
        var q = query(key)
        q[kSecValueData as String] = Data(value.utf8)
        SecItemAdd(q as CFDictionary, nil)
    }
    static func remove(_ key: String) { SecItemDelete(query(key) as CFDictionary) }
}
