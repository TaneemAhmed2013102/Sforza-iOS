//
//  SforzaExport.swift
//  Sforza
//
//  Sends what changed in the app back to the Sforza server. Every item is written over the JSON the server last
//  sent, so the fields the app doesn't edit (template spacing, match analyses, sent letters…) stay as they are.
//  A fingerprint of each item tells what changed since the last sync; nothing else is sent.
//

import Foundation
import OSLog
import SwiftData

/// What the last sync left behind: fingerprints, the server's own JSON for the board and profile, uploaded pictures.
@MainActor
enum SyncState {
    private static let defaults = UserDefaults.standard

    static var libraryDigest: String? {
        get { defaults.string(forKey: "sync.library") }
        set { defaults.set(newValue, forKey: "sync.library") }
    }
    static var profileDigest: String? {
        get { defaults.string(forKey: "sync.profile") }
        set { defaults.set(newValue, forKey: "sync.profile") }
    }
    static var boardDigest: String? {
        get { defaults.string(forKey: "sync.board") }
        set { defaults.set(newValue, forKey: "sync.board") }
    }
    static var appearanceDigest: String? {
        get { defaults.string(forKey: "sync.appearance") }
        set { defaults.set(newValue, forKey: "sync.appearance") }
    }
    static var rawBoard: Data? {
        get { defaults.data(forKey: "sync.rawBoard") }
        set { defaults.set(newValue, forKey: "sync.rawBoard") }
    }
    static var rawProfile: Data? {
        get { defaults.data(forKey: "sync.rawProfile") }
        set { defaults.set(newValue, forKey: "sync.rawProfile") }
    }
    /// Server ids seen at the last sync; one missing here was deleted in the app.
    static var knownResumes: Set<String> {
        get { Set(defaults.stringArray(forKey: "sync.knownResumes") ?? []) }
        set { defaults.set(Array(newValue), forKey: "sync.knownResumes") }
    }
    static var knownApplications: Set<String> {
        get { Set(defaults.stringArray(forKey: "sync.knownApplications") ?? []) }
        set { defaults.set(Array(newValue), forKey: "sync.knownApplications") }
    }
    /// The server link of each picture, by a fingerprint of its bytes.
    static var assetURLs: [String: String] {
        get { defaults.dictionary(forKey: "sync.assets") as? [String: String] ?? [:] }
        set { defaults.set(newValue, forKey: "sync.assets") }
    }

    static func remember(asset data: Data, at url: String) {
        var urls = assetURLs
        urls[digest(data)] = url
        assetURLs = urls
    }

    static func url(of data: Data?) -> String? {
        guard let data else { return "" }
        return assetURLs[digest(data)]
    }

    /// The server's "what changed" stamps at the last import; different ones mean the account changed elsewhere.
    static var changeStamps: Data? {
        get { defaults.data(forKey: "sync.changes") }
        set { defaults.set(newValue, forKey: "sync.changes") }
    }

    /// When syncing started. Items made in the app before then (sample data, say) stay in the app only.
    static var since: Date? {
        get { (defaults.object(forKey: "sync.since") as? Double).map(Date.init(timeIntervalSince1970:)) }
        set { defaults.set(newValue?.timeIntervalSince1970, forKey: "sync.since") }
    }

    static func reset() {
        for key in ["sync.library", "sync.profile", "sync.board", "sync.appearance", "sync.rawBoard", "sync.rawProfile",
                    "sync.knownResumes", "sync.knownApplications", "sync.assets", "sync.since", "sync.changes"] {
            defaults.removeObject(forKey: key)
        }
    }

    /// A fingerprint that is the same on every launch.
    static func digest(_ data: Data) -> String {
        var hash: UInt64 = 1469598103934665603
        for byte in data {
            hash ^= UInt64(byte)
            hash = hash &* 1099511628211
        }
        return String(hash, radix: 36) + "-" + String(data.count, radix: 36)
    }

    static func digest(json: Any) -> String {
        digest((try? JSONSerialization.data(withJSONObject: json, options: [.sortedKeys])) ?? Data())
    }
}

@MainActor
enum SforzaExport {
    // MARK: Dates

    private static func day(_ date: Date?) -> String {
        guard let date else { return "" }
        return date.formatted(.iso8601.year().month().day())
    }

    private static let stampFormatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    /// "2026-11-11T19:17:47.021Z", like the server writes; rounded to the millisecond it came with.
    private static func stamp(_ date: Date) -> String {
        stampFormatter.string(from: Date(timeIntervalSince1970: (date.timeIntervalSince1970 * 1000).rounded() / 1000 + 0.0000001))
    }

    static func object(_ data: Data?) -> [String: Any] {
        guard let data, let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return [:] }
        return object
    }

    // MARK: Entries

    /// An entry under the server's field names for its section type, over what the server had.
    static func item(_ item: SectionItem, _ type: SectionType, over raw: [String: Any] = [:]) -> [String: Any] {
        var out = raw
        out["id"] = item.id
        if item.hidden { out["hidden"] = true } else if raw["hidden"] != nil { out["hidden"] = false }
        switch type {
        case .experience:
            out["position"] = item.title; out["company"] = item.subtitle
            out["url"] = item.url; out["location"] = item.location
            out["start"] = item.start; out["end"] = item.end; out["current"] = item.current; out["description"] = item.description
        case .education:
            out["degree"] = item.title; out["school"] = item.subtitle
            out["url"] = item.url; out["location"] = item.location
            out["start"] = item.start; out["end"] = item.end; out["current"] = item.current; out["description"] = item.description
        case .projects:
            out["name"] = item.title; out["subtitle"] = item.subtitle; out["url"] = item.url
            out["start"] = item.start; out["end"] = item.end; out["description"] = item.description
        case .skills:
            out["name"] = item.title; out["details"] = item.details; out["level"] = item.level
        case .certifications:
            out["name"] = item.title; out["issuer"] = item.subtitle; out["date"] = item.date; out["url"] = item.url
        case .languages:
            out["name"] = item.title; out["level"] = item.subtitle; out["rating"] = item.level
        case .custom, .summary:
            out["title"] = item.title; out["subtitle"] = item.subtitle; out["location"] = item.location
            out["start"] = item.start; out["end"] = item.end; out["url"] = item.url; out["description"] = item.description
        }
        return out
    }

    private static func contactURL(_ contact: Contact) -> String {
        let value = contact.value.trimmingCharacters(in: .whitespaces)
        guard !value.isEmpty else { return "" }
        switch contact.type {
        case .email: return "mailto:\(value)"
        case .phone: return "tel:\(value.filter { $0.isNumber || $0 == "+" })"
        case .location: return ""
        default: return value.hasPrefix("http") ? value : "https://\(value)"
        }
    }

    // MARK: CVs

    /// The CV in the server's shape, written over the server's last copy; nil when there is none to write over.
    static func resume(_ cv: ResumeDocument, remoteIDs: [UUID: String], photoURL: String?) -> [String: Any]? {
        guard cv.remoteJSON != nil else { return nil }
        var out = object(cv.remoteJSON)
        out["name"] = cv.name
        out["template"] = cv.template.rawValue
        out["sourceLang"] = cv.sourceLang.rawValue
        if let photoURL { out["photo"] = photoURL }

        var style = out["style"] as? [String: Any] ?? [:]
        style["accent"] = cv.accentHex
        style["fontSize"] = cv.fontSize
        style["showPhoto"] = cv.showPhoto
        style["showIcons"] = cv.showIcons
        // Left out unless set, so the template keeps deciding.
        if style["headerAlign"] != nil || cv.centerHeader != cv.template.centeredHeader {
            style["headerAlign"] = cv.centerHeader ? "center" : "left"
        }
        out["style"] = style

        let rawContents = out["content"] as? [String: Any] ?? [:]
        var contents: [String: Any] = [:]
        for (lang, content) in cv.contents {
            contents[lang.rawValue] = Self.content(content, over: rawContents[lang.rawValue] as? [String: Any] ?? [:], template: cv.template)
        }
        out["content"] = contents

        if !(cv.jobTitle + cv.jobCompany + cv.jobURL).isEmpty || out["job"] is [String: Any] {
            var job = out["job"] as? [String: Any] ?? ["description": "", "notes": "", "matchScore": NSNull()]
            job["title"] = cv.jobTitle
            job["company"] = cv.jobCompany
            job["url"] = cv.jobURL
            out["job"] = job
        }
        if let base = cv.baseID, let remote = remoteIDs[base] { out["baseId"] = remote }
        return out
    }

    private static func content(_ content: ResumeContent, over raw: [String: Any], template: TemplateID) -> [String: Any] {
        var out = raw
        var personal = raw["personal"] as? [String: Any] ?? [:]
        let rawContacts = (personal["contacts"] as? [[String: Any]]) ?? []
        personal["name"] = content.personal.name
        personal["headline"] = content.personal.headline
        personal["contacts"] = content.personal.contacts.map { contact -> [String: Any] in
            var entry = rawContacts.first { $0["id"] as? String == contact.id } ?? [:]
            let sameValue = entry["value"] as? String == contact.value && entry["type"] as? String == contact.type.rawValue
            entry["id"] = contact.id
            entry["type"] = contact.type.rawValue
            entry["value"] = contact.value
            if !sameValue || entry["url"] == nil { entry["url"] = contactURL(contact) }
            return entry
        }
        out["personal"] = personal

        let rawSections = (raw["sections"] as? [[String: Any]]) ?? []
        out["sections"] = content.sections.map { section -> [String: Any] in
            var entry = rawSections.first { $0["id"] as? String == section.id } ?? [
                "placement": {
                    switch template.placement(of: section.type) {
                    case .main: "main"
                    case .side: "side"
                    case .full: "full"
                    }
                }(),
            ]
            entry["id"] = section.id
            entry["type"] = section.type.rawValue
            entry["title"] = section.title
            entry["visible"] = section.visible
            if section.type == .summary {
                entry["text"] = section.text
            } else {
                let rawItems = (entry["items"] as? [[String: Any]]) ?? []
                entry["items"] = section.items.map { item in
                    Self.item(item, section.type, over: rawItems.first { $0["id"] as? String == item.id } ?? [:])
                }
            }
            return entry
        }
        return out
    }

    // MARK: Cards

    /// The card's fields in the server's shape. The server keeps everything not sent (and owns the sent letters).
    static func application(_ card: JobApplication, remoteIDs: [UUID: String], logoURL: String?) -> [String: Any] {
        let raw = object(card.remoteJSON)
        var out: [String: Any] = [
            "stage": card.stage,
            "order": card.order,
            "title": card.title,
            "company": card.company,
            "url": card.url,
            "applyUrl": card.applyURL,
            "location": card.location,
            "salary": card.salary,
            "department": card.department,
            "employment": card.employment,
            "workMode": card.workMode,
            "german": card.german,
            "source": card.source,
            "appliedOn": day(card.appliedOn),
            "postedOn": day(card.postedOn),
            "deadline": day(card.deadline),
            "nextStep": card.nextStep,
            "nextDate": day(card.nextDate),
            "contact": card.contact,
            "contactEmail": card.contactEmail,
            "notes": card.notes,
            "description": card.jobDescription,
            "resumeId": card.resume.flatMap { remoteIDs[$0.id] } ?? NSNull(),
            "lang": card.lang?.rawValue ?? NSNull(),
        ]
        if let logoURL { out["logo"] = logoURL }
        out["fit"] = card.fitScore == nil && card.fitSummary.isEmpty
            ? NSNull()
            : ["score": card.fitScore.map { $0 as Any } ?? NSNull(), "summary": card.fitSummary] as [String: Any]
        out["aiChecks"] = card.aiChecks.map { check -> [String: Any] in
            var entry: [String: Any] = ["doc": check.doc, "lang": check.lang.rawValue, "tool": check.tool,
                                        "aiPercent": check.aiPercent, "at": stamp(check.at)]
            if !check.note.isEmpty { entry["note"] = check.note }
            return entry
        }
        out["formAnswers"] = card.formAnswers.map { answer -> [String: Any] in
            var entry: [String: Any] = ["question": answer.question, "answer": answer.answer]
            if !answer.note.isEmpty { entry["note"] = answer.note }
            return entry
        }
        out["history"] = card.history.map { ["stage": $0.stage, "at": stamp($0.at)] }
        var letters: [String: Any] = [:]
        let rawLetters = raw["letters"] as? [String: Any] ?? [:]
        for letter in card.letters {
            var entry = rawLetters[letter.lang.rawValue] as? [String: Any] ?? [:]
            let hadEnclosures = entry["enclosures"] != nil
            entry.merge([
                "subject": letter.subject, "recipient": letter.recipient, "body": letter.body,
                "date": day(letter.date), "notes": letter.notes, "enclosures": letter.enclosures,
                "updatedAt": stamp(letter.updatedAt),
            ]) { _, new in new }
            if !hadEnclosures, letter.enclosures.isEmpty { entry["enclosures"] = nil }
            if let layout = letter.layoutRaw { entry["layout"] = layout }
            letters[letter.lang.rawValue] = entry
        }
        out["letters"] = letters
        var style = raw["letterStyle"] as? [String: Any] ?? [:]
        if let accent = card.letterAccentHex { style["accent"] = accent } else { style["accent"] = nil }
        if let size = card.letterFontSize { style["fontSize"] = size } else { style["fontSize"] = nil }
        // Showing the logo is the default; written only when it was there or is now off.
        if style["showLogo"] != nil || !card.letterShowLogo { style["showLogo"] = card.letterShowLogo }
        out["letterStyle"] = style
        // A card that points at a CV the server no longer has keeps its link as it was.
        if card.resume == nil, let kept = raw["resumeId"] as? String, !Set(remoteIDs.values).contains(kept) {
            out["resumeId"] = kept
        }
        // Fields the server never had stay away while they are empty, so nothing changes that wasn't edited.
        for (key, value) in out where raw[key] == nil && isEmpty(value) {
            out[key] = nil
        }
        return out
    }

    private static func isEmpty(_ value: Any) -> Bool {
        switch value {
        case let text as String: text.isEmpty
        case let list as [Any]: list.isEmpty
        case let object as [String: Any]: object.isEmpty
        case is NSNull: true
        default: false
        }
    }

    // MARK: Board, knowledge base, job search, appearance

    static func board(_ columns: [BoardColumn]) -> [String: Any] {
        var out = object(SyncState.rawBoard)
        let sorted = columns.sorted { $0.position < $1.position }
        out["columns"] = sorted.filter { !$0.isBuiltin }.map { ["id": $0.key, "label": $0.label] }
        out["hidden"] = BuiltinStage.allCases.filter { stage in !columns.contains { $0.key == stage.rawValue } }.map(\.rawValue)
        var labels: [String: Any] = [:]
        for column in sorted where column.isBuiltin && column.label != column.base.label {
            labels[column.key] = column.label
        }
        if labels.isEmpty { out["labels"] = nil } else { out["labels"] = labels }
        return out
    }

    static func library(_ base: KnowledgeBase) -> [String: Any] {
        let library = base.library
        return [
            "projects": library.projects.map { item($0, .projects) },
            "skills": library.skills.map { item($0, .skills) },
            "experience": library.experience.map { item($0, .experience) },
            "certifications": library.certifications.map { item($0, .certifications) },
            "notes": base.notes,
        ]
    }

    static func profile(_ profile: SearchProfile, signatureURL: String?) -> [String: Any] {
        var out = object(SyncState.rawProfile)
        out["updatedAt"] = nil
        let fields: [String: Any] = [
            "roles": profile.roles, "country": profile.country, "locations": profile.locations, "radiusKm": profile.radiusKm,
            "jobTypes": profile.jobTypesRaw, "workModes": profile.workModes, "germanLevel": profile.germanLevel,
            "germanLimit": profile.germanLimitRaw, "availability": profile.availability, "start": profile.start,
            "salary": profile.salary, "workPermit": profile.workPermit, "targets": profile.targets, "sites": profile.sites,
            "avoid": profile.avoid, "docLangs": profile.docLangsRaw, "maxAiPercent": profile.maxAIPercent,
            "perRun": profile.perRun, "minFit": profile.minFit, "notes": profile.notes, "cvRules": profile.cvRules,
            "letterHideContacts": profile.letterHideContactsRaw,
        ]
        out.merge(fields) { _, new in new }
        if let signatureURL { out["signature"] = signatureURL }
        return out
    }

    static func appearance(_ settings: AppearanceSettings) -> [String: Any] {
        [
            "theme": settings.mode.rawValue,
            "look": settings.look.rawValue,
            "palette": ["base": settings.custom.base, "primary": settings.custom.primary, "accent": settings.custom.accent],
            "effects": settings.effects,
            "sounds": settings.sounds,
        ]
    }

    // MARK: Sending

    /// Whether anything here differs from what was last synced (no network; just fingerprints).
    static func hasChanges(context: ModelContext) -> Bool {
        let resumes = (try? context.fetch(FetchDescriptor<ResumeDocument>())) ?? []
        let cards = (try? context.fetch(FetchDescriptor<JobApplication>())) ?? []
        if cards.contains(where: { $0.remoteID == nil && !isSample($0) }) { return true }
        if resumes.contains(where: { $0.remoteID == nil && !isSample($0) }) { return true }
        // Deleted here since the last sync.
        if !SyncState.knownApplications.isSubset(of: Set(cards.compactMap(\.remoteID))) { return true }
        if !SyncState.knownResumes.isSubset(of: Set(resumes.compactMap(\.remoteID))) { return true }
        let remoteIDs = Dictionary(uniqueKeysWithValues: resumes.compactMap { cv in cv.remoteID.map { (cv.id, $0) } })
        for card in cards where card.remoteJSON != nil {
            let json = application(card, remoteIDs: remoteIDs, logoURL: SyncState.url(of: card.logo) ?? "")
            if SyncState.digest(json: json) != card.syncDigest { return true }
        }
        for cv in resumes where cv.remoteJSON != nil {
            if let json = resume(cv, remoteIDs: remoteIDs, photoURL: SyncState.url(of: cv.photo) ?? ""),
               SyncState.digest(json: json) != cv.syncDigest { return true }
        }
        let columns = (try? context.fetch(FetchDescriptor<BoardColumn>())) ?? []
        if let known = SyncState.boardDigest, known != SyncState.digest(json: board(columns)) { return true }
        if let base = try? context.fetch(FetchDescriptor<KnowledgeBase>()).first,
           let known = SyncState.libraryDigest, known != SyncState.digest(json: library(base)) { return true }
        if let local = try? context.fetch(FetchDescriptor<SearchProfile>()).first, let known = SyncState.profileDigest,
           known != SyncState.digest(json: profile(local, signatureURL: SyncState.url(of: local.signature) ?? "")) { return true }
        return false
    }

    /// The fictional applicant of the sample data (marked, or from before the mark existed).
    private static let sampleCompanies: Set<String> = ["Northwind Traders", "Contoso Logistics", "Fabrikam", "Tailspin Toys"]

    static func isSample(_ card: JobApplication) -> Bool {
        card.localOnly || (sampleCompanies.contains(card.company) && card.notes.isEmpty && card.url.isEmpty)
    }

    static func isSample(_ cv: ResumeDocument) -> Bool {
        cv.localOnly || cv.bestContent(for: nil).personal.name == "Alex Morgan"
    }

    struct Report {
        var sent: [String] = []
        var problems: [String] = []
    }

    /// The picture's link on the server, uploading it the first time.
    private static func upload(_ data: Data?, api: SforzaAPI) async throws -> String {
        guard let data else { return "" }
        if let known = SyncState.url(of: data) { return known }
        // The server takes PNG, JPEG or WebP up to 1.5 MB.
        let image = data.count > 1_400_000 ? (fitImage(data, maxSide: 1200, jpeg: true) ?? data) : data
        let url = try await api.upload(image: image)
        SyncState.remember(asset: data, at: url)
        return url
    }

    /// Sends every change made in the app since the last sync. Items imported before syncing existed are skipped
    /// until the next import gives the app the server's copy to write over.
    static func push(api: SforzaAPI, context: ModelContext, appearance: AppearanceSettings) async throws -> Report {
        var report = Report()
        let resumes = (try? context.fetch(FetchDescriptor<ResumeDocument>())) ?? []
        let cards = (try? context.fetch(FetchDescriptor<JobApplication>())) ?? []

        // CVs: masters first, so the copies made from them can point at them.
        var remoteIDs = Dictionary(uniqueKeysWithValues: resumes.compactMap { cv in cv.remoteID.map { (cv.id, $0) } })
        for cv in resumes.sorted(by: { $0.isMaster && !$1.isMaster }) {
            // The sample data stays in the app.
            if cv.remoteID == nil, isSample(cv) { continue }
            do {
                if cv.remoteID == nil {
                    var body: [String: Any] = ["name": cv.name]
                    if let base = cv.baseID, let remote = remoteIDs[base] { body["duplicateOf"] = remote }
                    let created = try await api.send("api/resumes", method: "POST", json: body)
                    guard let id = object(created)["id"] as? String else { continue }
                    cv.remoteID = id
                    cv.remoteJSON = created
                    remoteIDs[cv.id] = id
                }
                guard let id = cv.remoteID else { continue }
                let photo = cv.photo == nil ? "" : try await upload(cv.photo, api: api)
                guard let json = resume(cv, remoteIDs: remoteIDs, photoURL: photo) else { continue }
                let digest = SyncState.digest(json: json)
                if digest != cv.syncDigest {
                    try await api.send("api/resumes/\(id)", method: "PUT", json: json)
                    cv.remoteJSON = try? JSONSerialization.data(withJSONObject: json)
                    cv.syncDigest = digest
                    report.sent.append("CV “\(cv.name)”")
                }
                if cv.isMain, object(cv.remoteJSON)["isMain"] as? Bool != true {
                    try await api.send("api/resumes/\(id)/main", method: "POST")
                    var raw = object(cv.remoteJSON)
                    raw["isMain"] = true
                    cv.remoteJSON = try? JSONSerialization.data(withJSONObject: raw)
                }
            } catch SforzaAPI.Failure.signedOut {
                throw SforzaAPI.Failure.signedOut
            } catch {
                report.problems.append("CV “\(cv.name)”: \(error.localizedDescription)")
            }
        }

        // Cards
        syncLog.info("push: \(cards.count) cards, \(cards.filter { $0.remoteJSON == nil }.count) without server copy")
        for card in cards {
            if card.remoteID == nil, isSample(card) { continue }
            do {
                let logo = card.logo == nil ? "" : try await upload(card.logo, api: api)
                let json = application(card, remoteIDs: remoteIDs, logoURL: logo)
                let digest = SyncState.digest(json: json)
                if let id = card.remoteID {
                    guard card.remoteJSON != nil, digest != card.syncDigest else { continue }
                    try await api.send("api/applications/\(id)", method: "PUT", json: json)
                    card.syncDigest = digest
                } else {
                    let created = try await api.send("api/applications", method: "POST", json: json)
                    guard let id = object(created)["id"] as? String else { continue }
                    card.remoteID = id
                    card.remoteJSON = created
                    // Fingerprinted against the server's new copy, the way the next import will see it.
                    card.syncDigest = SyncState.digest(json: application(card, remoteIDs: remoteIDs, logoURL: logo))
                }
                report.sent.append("card “\(card.company)”")
            } catch SforzaAPI.Failure.signedOut {
                throw SforzaAPI.Failure.signedOut
            } catch {
                report.problems.append("Card “\(card.company)”: \(error.localizedDescription)")
            }
        }

        // Deleted in the app since the last sync: cards first (the server may remove their unused CV with them).
        let localCards = Set(cards.compactMap(\.remoteID))
        var knownCards = SyncState.knownApplications
        for id in knownCards.subtracting(localCards) {
            if (try? await api.send("api/applications/\(id)", method: "DELETE")) != nil { report.sent.append("a deleted card") }
            knownCards.remove(id)
        }
        SyncState.knownApplications = knownCards.union(localCards)
        let localCVs = Set(resumes.compactMap(\.remoteID))
        var knownCVs = SyncState.knownResumes
        for id in knownCVs.subtracting(localCVs) {
            // The server keeps master and main CVs; that is fine.
            if (try? await api.send("api/resumes/\(id)", method: "DELETE")) != nil { report.sent.append("a deleted CV") }
            knownCVs.remove(id)
        }
        SyncState.knownResumes = knownCVs.union(localCVs)

        // Board, knowledge base, job search and appearance: only once an import has left a fingerprint to compare.
        let columns = (try? context.fetch(FetchDescriptor<BoardColumn>())) ?? []
        let boardJSON = board(columns)
        if let known = SyncState.boardDigest, known != SyncState.digest(json: boardJSON) {
            try await api.send("api/board", method: "PUT", json: boardJSON)
            SyncState.boardDigest = SyncState.digest(json: boardJSON)
            report.sent.append("board")
        }
        if let base = try? context.fetch(FetchDescriptor<KnowledgeBase>()).first {
            let json = library(base)
            if let known = SyncState.libraryDigest, known != SyncState.digest(json: json) {
                try await api.send("api/library", method: "PUT", json: json)
                SyncState.libraryDigest = SyncState.digest(json: json)
                report.sent.append("knowledge base")
            }
        }
        if let local = try? context.fetch(FetchDescriptor<SearchProfile>()).first {
            let signature = local.signature == nil ? "" : try await upload(local.signature, api: api)
            let json = profile(local, signatureURL: signature)
            if let known = SyncState.profileDigest, known != SyncState.digest(json: json) {
                try await api.send("api/search-profile", method: "PUT", json: json)
                SyncState.profileDigest = SyncState.digest(json: json)
                report.sent.append("job search")
            }
        }
        let look = Self.appearance(appearance)
        if let known = SyncState.appearanceDigest, known != SyncState.digest(json: look) {
            try await api.send("api/appearance", method: "PUT", json: look)
            SyncState.appearanceDigest = SyncState.digest(json: look)
            report.sent.append("appearance")
        }
        try? context.save()
        return report
    }
}
