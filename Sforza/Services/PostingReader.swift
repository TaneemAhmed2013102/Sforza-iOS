//
//  PostingReader.swift
//  Sforza
//
//  Reads a job posting from its link: through the Sforza account when signed in, else from the page itself (the
//  JobPosting data most job sites embed for search engines, then the page's title and summary).
//

import Foundation

nonisolated struct Posting: Sendable {
    var title = ""
    var company = ""
    var location = ""
    var description = ""
    var workMode = ""
    var employment = ""
    var salary = ""
    var postedOn: Date?
    var deadline: Date?
    var logo: Data?
    var source = ""
    var applyURL = ""

    var isUseful: Bool { !title.isEmpty && !company.isEmpty }
}

@MainActor
enum PostingReader {
    enum Failure: LocalizedError {
        case badLink
        case unreadable

        var errorDescription: String? {
            switch self {
            case .badLink: "That doesn't look like a link."
            case .unreadable: "The page could not be read. Paste the job ad into the description instead."
            }
        }
    }

    static func read(_ link: String, onProgress: (String) -> Void) async throws -> Posting {
        let trimmed = link.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed.hasPrefix("http") ? trimmed : "https://\(trimmed)"), url.host() != nil else {
            throw Failure.badLink
        }
        var posting = Posting()
        posting.source = AddApplicationView.source(of: url.absoluteString)

        // 1. The Sforza server reads postings the way the web app does.
        if let session = Keychain.string(AccountKeys.session) {
            onProgress("Reading with your Sforza account…")
            let server = URL(string: UserDefaults.standard.string(forKey: AccountKeys.server) ?? "") ?? SforzaAPI.defaultServer
            let api = SforzaAPI(base: server, session: session)
            if let job = try? await api.readLink(url.absoluteString) {
                posting.title = job.title ?? ""
                posting.company = job.company ?? ""
                posting.location = job.location ?? ""
                posting.description = job.description ?? ""
                if !(job.source ?? "").isEmpty, posting.source.isEmpty { posting.source = job.source ?? "" }
                if let logo = job.logo, !logo.isEmpty { posting.logo = await api.asset(logo) }
                if posting.isUseful { return posting }
            }
        }

        // 2. The page itself.
        onProgress("Opening the posting…")
        let html = try await fetch(url)
        if let found = jobPosting(in: html) {
            merge(found, into: &posting)
            if posting.logo == nil, let logo = found.logoURL { posting.logo = await image(logo, base: url) }
        }
        if posting.title.isEmpty { posting.title = meta("og:title", in: html) ?? title(in: html) ?? "" }
        if posting.description.isEmpty { posting.description = meta("og:description", in: html) ?? "" }
        if posting.isUseful && posting.description.count > 200 { return posting }

        guard !posting.title.isEmpty || !posting.company.isEmpty || !posting.description.isEmpty else { throw Failure.unreadable }
        return posting
    }

    // MARK: Page

    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 25
        configuration.httpAdditionalHeaders = [
            // Job boards serve their full page, with its structured data, to a regular browser.
            "User-Agent": "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1",
            "Accept-Language": "en-GB,en;q=0.9,de;q=0.8",
        ]
        return URLSession(configuration: configuration)
    }()

    private static func fetch(_ url: URL) async throws -> String {
        let (data, response) = try await session.data(from: url)
        guard let code = (response as? HTTPURLResponse)?.statusCode, (200..<400).contains(code) else { throw Failure.unreadable }
        return String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) ?? ""
    }

    private static func image(_ link: String, base: URL) async -> Data? {
        guard let url = URL(string: link, relativeTo: base),
              let (data, _) = try? await session.data(from: url) else { return nil }
        return fitImage(data, maxSide: 256)
    }

    // MARK: Structured data

    struct Found {
        var title = "", company = "", location = "", description = "", workMode = "", employment = "", salary = ""
        var postedOn: Date?, deadline: Date?, logoURL: String?, applyURL = ""
    }

    /// The schema.org JobPosting in the page's JSON-LD blocks.
    static func jobPosting(in html: String) -> Found? {
        let blocks = html.matches(of: /<script[^>]*type=["']application\/ld\+json["'][^>]*>([\s\S]*?)<\/script>/.ignoresCase())
        for block in blocks {
            let json = String(block.1).replacing("<!--", with: "").replacing("-->", with: "")
            guard let object = try? JSONSerialization.jsonObject(with: Data(json.utf8)),
                  let posting = findPosting(object) else { continue }
            return found(from: posting)
        }
        return nil
    }

    private static func findPosting(_ object: Any) -> [String: Any]? {
        if let dictionary = object as? [String: Any] {
            let type = dictionary["@type"]
            if (type as? String) == "JobPosting" || (type as? [String])?.contains("JobPosting") == true { return dictionary }
            if let graph = dictionary["@graph"] { return findPosting(graph) }
        }
        if let array = object as? [Any] {
            for item in array { if let posting = findPosting(item) { return posting } }
        }
        return nil
    }

    private static func found(from p: [String: Any]) -> Found {
        var out = Found()
        out.title = decode(p["title"] as? String ?? "")
        let organisation = (p["hiringOrganization"] as? [String: Any]) ?? ((p["hiringOrganization"] as? [[String: Any]])?.first)
        out.company = decode(organisation?["name"] as? String ?? "")
        out.logoURL = (organisation?["logo"] as? String) ?? ((organisation?["logo"] as? [String: Any])?["url"] as? String)
        let locations = (p["jobLocation"] as? [[String: Any]]) ?? ((p["jobLocation"] as? [String: Any]).map { [$0] } ?? [])
        out.location = locations.compactMap { location -> String? in
            let address = location["address"] as? [String: Any]
            let parts = [address?["addressLocality"] as? String, address?["addressRegion"] as? String].compactMap { $0 }.filter { !$0.isEmpty }
            return parts.isEmpty ? nil : parts.joined(separator: ", ")
        }.joined(separator: " · ")
        if (p["jobLocationType"] as? String)?.uppercased() == "TELECOMMUTE" { out.workMode = "Remote" }
        out.description = plainText(p["description"] as? String ?? "")
        let types = (p["employmentType"] as? [String]) ?? ((p["employmentType"] as? String).map { [$0] } ?? [])
        out.employment = types.map { $0.replacing("_", with: "-").capitalized }.joined(separator: " · ")
        out.postedOn = RemoteDate.parse(String((p["datePosted"] as? String ?? "").prefix(10)))
        out.deadline = RemoteDate.parse(String((p["validThrough"] as? String ?? "").prefix(10)))
        if let salary = p["baseSalary"] as? [String: Any], let value = salary["value"] as? [String: Any] {
            let currency = salary["currency"] as? String ?? ""
            let amount = [value["minValue"], value["maxValue"], value["value"]].compactMap { $0 }.map { "\($0)" }.joined(separator: "–")
            let unit = (value["unitText"] as? String).map { "/\($0.lowercased())" } ?? ""
            if !amount.isEmpty { out.salary = "\(amount) \(currency)\(unit)".trimmingCharacters(in: .whitespaces) }
        }
        out.applyURL = (p["directApply"] as? Bool) == true ? "" : (p["url"] as? String ?? "")
        return out
    }

    private static func merge(_ found: Found, into posting: inout Posting) {
        if posting.title.isEmpty { posting.title = found.title }
        if posting.company.isEmpty { posting.company = found.company }
        if posting.location.isEmpty { posting.location = found.location }
        if posting.description.count < found.description.count { posting.description = found.description }
        posting.workMode = posting.workMode.isEmpty ? found.workMode : posting.workMode
        posting.employment = posting.employment.isEmpty ? found.employment : posting.employment
        posting.salary = posting.salary.isEmpty ? found.salary : posting.salary
        posting.postedOn = posting.postedOn ?? found.postedOn
        posting.deadline = posting.deadline ?? found.deadline
    }

    private static func meta(_ property: String, in html: String) -> String? {
        let pattern = try? Regex("<meta[^>]+(?:property|name)=[\"']\(property)[\"'][^>]+content=[\"']([^\"']*)[\"']").ignoresCase()
        guard let pattern, let match = html.firstMatch(of: pattern), let value = match.output[1].substring else { return nil }
        let text = decode(String(value))
        return text.isEmpty ? nil : text
    }

    private static func title(in html: String) -> String? {
        html.firstMatch(of: /<title[^>]*>([\s\S]*?)<\/title>/.ignoresCase()).map { decode(String($0.1)).trimmingCharacters(in: .whitespacesAndNewlines) }
    }

    // MARK: Text

    /// HTML as plain text, keeping paragraphs and list points.
    static func plainText(_ html: String) -> String {
        var text = html
            .replacing(/<(script|style|noscript)[\s\S]*?<\/\1>/.ignoresCase(), with: " ")
            .replacing(/<br\s*\/?>/.ignoresCase(), with: "\n")
            .replacing(/<li[^>]*>/.ignoresCase(), with: "\n- ")
            .replacing(/<\/(p|div|h[1-6]|ul|ol|section|tr)>/.ignoresCase(), with: "\n")
            .replacing(/<[^>]+>/, with: " ")
        text = decode(text)
        return text
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map { $0.replacing(/[ \t\u{00A0}]+/, with: " ").trimmingCharacters(in: .whitespaces) }
            .joined(separator: "\n")
            .replacing(/\n{3,}/, with: "\n\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// HTML character references.
    static func decode(_ text: String) -> String {
        var out = text
        for (entity, value) in ["&amp;": "&", "&lt;": "<", "&gt;": ">", "&quot;": "\"", "&#39;": "'", "&apos;": "'", "&nbsp;": " ",
                                "&ndash;": "–", "&mdash;": "—", "&bull;": "•", "&euro;": "€", "&auml;": "ä", "&ouml;": "ö",
                                "&uuml;": "ü", "&Auml;": "Ä", "&Ouml;": "Ö", "&Uuml;": "Ü", "&szlig;": "ß"] {
            out = out.replacing(entity, with: value)
        }
        out = out.replacing(/&#(x?)([0-9a-fA-F]+);/) { match in
            let radix = match.1.isEmpty ? 10 : 16
            guard let code = UInt32(match.2, radix: radix), let scalar = Unicode.Scalar(code) else { return "" }
            return String(Character(scalar))
        }
        return out
    }
}
