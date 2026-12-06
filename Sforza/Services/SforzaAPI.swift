//
//  SforzaAPI.swift
//  Sforza
//
//  A small client for a Sforza server (the web app this app comes from): signing in and reading an account's data.
//  It only reads; nothing on the server is changed.
//

import Foundation

nonisolated struct SforzaAPI: Sendable {
    let base: URL
    /// The `rs_session` cookie of a signed-in account.
    var session: String?

    static let defaultServer = URL(string: "https://sforza.oussenn.com")!

    enum Failure: LocalizedError {
        case signedOut
        case server(String)
        case badResponse(Int)

        var errorDescription: String? {
            switch self {
            case .signedOut: "The session has ended. Sign in again."
            case .server(let message): message
            case .badResponse(let code): "The server answered with an error (\(code))."
            }
        }
    }

    private static let urlSession: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.timeoutIntervalForRequest = 30
        return URLSession(configuration: configuration)
    }()

    private func request(_ path: String, method: String = "GET", body: Data? = nil) -> URLRequest {
        var request = URLRequest(url: base.appending(path: path))
        request.httpMethod = method
        request.httpBody = body
        // The server refuses API calls without it (a guard against cross-site requests).
        request.setValue("fetch", forHTTPHeaderField: "X-Requested-With")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if body != nil { request.setValue("application/json", forHTTPHeaderField: "Content-Type") }
        if let session { request.setValue("rs_session=\(session)", forHTTPHeaderField: "Cookie") }
        return request
    }

    private struct ErrorBody: Decodable { let error: String? }

    private func check(_ data: Data, _ response: URLResponse) throws -> HTTPURLResponse {
        guard let http = response as? HTTPURLResponse else { throw Failure.badResponse(0) }
        if http.statusCode == 401 { throw Failure.signedOut }
        guard (200..<300).contains(http.statusCode) else {
            if let message = (try? JSONDecoder().decode(ErrorBody.self, from: data))?.error {
                throw Failure.server(message)
            }
            throw Failure.badResponse(http.statusCode)
        }
        return http
    }

    /// Signs in and returns the session cookie. The password is sent once and not kept.
    func login(username: String, password: String) async throws -> String {
        let body = try JSONEncoder().encode(["username": username, "password": password])
        let (data, response) = try await Self.urlSession.data(for: request("api/auth/login", method: "POST", body: body))
        let http = try check(data, response)
        let fields = http.allHeaderFields.reduce(into: [String: String]()) { out, pair in
            if let key = pair.key as? String, let value = pair.value as? String { out[key] = value }
        }
        let cookies = HTTPCookie.cookies(withResponseHeaderFields: fields, for: base)
        guard let session = cookies.first(where: { $0.name == "rs_session" })?.value else {
            throw Failure.server("The server did not start a session.")
        }
        return session
    }

    func get<T: Decodable>(_ path: String, as type: T.Type = T.self) async throws -> T {
        let (data, response) = try await Self.urlSession.data(for: request(path))
        _ = try check(data, response)
        return try JSONDecoder().decode(T.self, from: data)
    }

    /// The raw JSON of a GET.
    func data(_ path: String) async throws -> Data {
        let (data, response) = try await Self.urlSession.data(for: request(path))
        _ = try check(data, response)
        return data
    }

    /// Writes JSON with PUT, POST or DELETE and returns the server's answer.
    @discardableResult
    func send(_ path: String, method: String, json: Any? = nil) async throws -> Data {
        let body = try json.map { try JSONSerialization.data(withJSONObject: $0) } ?? (method == "DELETE" ? nil : Data("{}".utf8))
        let (data, response) = try await Self.urlSession.data(for: request(path, method: method, body: body))
        _ = try check(data, response)
        return data
    }

    /// Uploads a picture and returns its link on the server ("/api/assets/img_…").
    func upload(image data: Data) async throws -> String {
        var upload = self.request("api/assets", method: "POST", body: data)
        let png = data.starts(with: [0x89, 0x50, 0x4E, 0x47])
        upload.setValue(png ? "image/png" : "image/jpeg", forHTTPHeaderField: "Content-Type")
        let (answer, response) = try await Self.urlSession.data(for: upload)
        _ = try check(answer, response)
        struct Uploaded: Decodable { let url: String }
        return try JSONDecoder().decode(Uploaded.self, from: answer).url
    }

    /// An uploaded picture (logo, photo): "/api/assets/…" on the server, or a full link.
    func asset(_ path: String) async -> Data? {
        guard !path.isEmpty else { return nil }
        let url = path.hasPrefix("http") ? URL(string: path) : URL(string: path, relativeTo: base)
        guard let url else { return nil }
        guard let (data, response) = try? await Self.urlSession.data(from: url),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return data
    }

    /// Reads a job posting from its link on the server (the web app's "Read" button). Nothing is saved there.
    func readLink(_ url: String) async throws -> Remote.ScrapedJob {
        let body = try JSONEncoder().encode(["url": url])
        let (data, response) = try await Self.urlSession.data(for: request("api/applications/read-link", method: "POST", body: body))
        _ = try check(data, response)
        return try JSONDecoder().decode(Remote.ScrapedJob.self, from: data)
    }

    func logout() async {
        _ = try? await Self.urlSession.data(for: request("api/auth/logout", method: "POST", body: Data("{}".utf8)))
    }
}

// MARK: - What the server sends

/// The server's JSON, with every field optional so an older or newer server still imports.
nonisolated enum Remote {
    struct Me: Decodable {
        let user: String?
        let appearance: Appearance?
    }

    struct Appearance: Decodable {
        let theme: String?
        let look: String?
        let palette: Palette?
        let effects: Bool?
        let sounds: Bool?
    }

    struct Palette: Decodable {
        let base: String?
        let primary: String?
        let accent: String?
    }

    struct ResumeMeta: Decodable {
        let id: String
    }

    struct Resume: Decodable {
        let id: String
        let name: String?
        let kind: String?
        let baseId: String?
        let isMain: Bool?
        let template: String?
        let style: Style?
        let photo: String?
        let sourceLang: String?
        let content: [String: Content]?
        let job: Job?
        let createdAt: String?
        let updatedAt: String?
    }

    struct Style: Decodable {
        let accent: String?
        let fontSize: Double?
        let showPhoto: Bool?
        let showIcons: Bool?
        let headerAlign: String?
    }

    struct Job: Decodable {
        let title: String?
        let company: String?
        let url: String?
    }

    struct Content: Decodable {
        let personal: Personal?
        let sections: [Section]?
    }

    struct Personal: Decodable {
        let name: String?
        let headline: String?
        let contacts: [Contact]?
    }

    struct Contact: Decodable {
        let id: String?
        let type: String?
        let value: String?
    }

    struct Section: Decodable {
        let id: String?
        let type: String?
        let title: String?
        let visible: Bool?
        let text: String?
        let items: [Item]?
    }

    /// An entry of any section type; which fields are set depends on the type.
    struct Item: Decodable {
        let id: String?
        let hidden: Bool?
        let position, company, name, degree, school, issuer, title, subtitle: String?
        let url, location, start, end, date, details, description: String?
        let current: Bool?
        /// A number (skills) or a text such as "C1" (languages).
        let level: Flexible?
        let rating: Double?
    }

    enum Flexible: Decodable {
        case number(Double)
        case text(String)

        init(from decoder: Decoder) throws {
            let container = try decoder.singleValueContainer()
            if let number = try? container.decode(Double.self) {
                self = .number(number)
            } else {
                self = .text((try? container.decode(String.self)) ?? "")
            }
        }

        var number: Int { if case .number(let n) = self { Int(n) } else { 0 } }
        var text: String { if case .text(let t) = self { t } else { "" } }
    }

    struct Application: Decodable {
        let id: String
        let stage: String?
        let order: Double?
        let title, company, logo, url, applyUrl, location, salary: String?
        let resumeId: String?
        let lang: String?
        let appliedOn, nextStep, nextDate, contact, contactEmail, notes, description: String?
        let source, german, department, employment, workMode, deadline, postedOn: String?
        let fit: Fit?
        let aiChecks: [Check]?
        let letters: [String: Letter]?
        let letterStyle: LetterStyle?
        let formAnswers: [Answer]?
        let history: [Event]?
        let sentLetters: [String: SentLetter]?
        let letterLog: [LogEntry]?
        let createdAt, updatedAt: String?
    }

    struct Fit: Decodable {
        let score: Double?
        let summary: String?
    }

    struct Check: Decodable {
        let doc, lang, tool, at, note: String?
        let aiPercent: Double?
    }

    struct Letter: Decodable {
        let subject, recipient, body, date, notes, layout, enclosures, updatedAt: String?
    }

    struct LetterStyle: Decodable {
        let accent: String?
        let fontSize: Double?
        let showLogo: Bool?
    }

    struct Answer: Decodable {
        let question, answer, note: String?
    }

    struct Event: Decodable {
        let stage, at: String?
    }

    struct SentLetter: Decodable {
        let subject, recipient, body, at: String?
    }

    struct LogEntry: Decodable {
        let lang, at, what: String?
    }

    struct Board: Decodable {
        let columns: [Column]?
        let hidden: [String]?
        let labels: [String: String]?
    }

    struct Column: Decodable {
        let id: String
        let label: String?
    }

    struct Library: Decodable {
        let projects, skills, experience, certifications: [Item]?
        let notes: String?
    }

    struct SearchProfile: Decodable {
        let roles, country, locations, germanLevel, germanLimit, availability, start, salary: String?
        let workPermit, targets, sites, avoid, docLangs, notes, cvRules, signature: String?
        let radiusKm, maxAiPercent, perRun, minFit: Double?
        let jobTypes, workModes, letterHideContacts: [String]?
    }

    struct Connector: Decodable {
        let url: String?
    }

    struct ScrapedJob: Decodable {
        let url, title, company, location, description, logo, source: String?
    }
}

nonisolated enum RemoteDate {
    /// "2026-12-01T22:18:34.767Z", "2026-12-01T22:18:34Z" or "2026-12-01".
    static func parse(_ value: String?) -> Date? {
        guard let value, !value.isEmpty else { return nil }
        if let date = try? Date(value, strategy: .iso8601.year().month().day().time(includingFractionalSeconds: true)) { return date }
        if let date = try? Date(value, strategy: .iso8601) { return date }
        if value.count == 10, let date = try? Date("\(value)T12:00:00Z", strategy: .iso8601) { return date }
        return nil
    }
}
