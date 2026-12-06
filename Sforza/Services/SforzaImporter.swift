//
//  SforzaImporter.swift
//  Sforza
//
//  Brings a Sforza account into the app: CVs, board, applications with their letters, knowledge base, job-search
//  profile, appearance and the MCP connector. Items already imported are updated in place (matched by their server
//  id); items made in the app are left alone.
//

import Foundation
import SwiftData

@MainActor
enum SforzaImporter {
    struct Summary {
        var resumes = 0
        var applications = 0
        var letters = 0
    }

    static func importAccount(api: SforzaAPI, context: ModelContext, appearance: AppearanceSettings) async throws -> Summary {
        var summary = Summary()
        let decoder = JSONDecoder()

        // 1. Read everything from the server first. Nothing here changes yet, so a failed import leaves the app as it was.
        let me: Remote.Me = try await api.get("api/auth/me")
        let metas: [Remote.ResumeMeta] = try await api.get("api/resumes")
        var resumes: [(Remote.Resume, Data)] = []
        for meta in metas {
            let raw = try await api.data("api/resumes/\(meta.id)")
            resumes.append((try decoder.decode(Remote.Resume.self, from: raw), raw))
        }
        let applicationsRaw = try await api.data("api/applications")
        let applications = try decoder.decode([Remote.Application].self, from: applicationsRaw)
        let applicationJSON = ((try? JSONSerialization.jsonObject(with: applicationsRaw)) as? [[String: Any]] ?? [])
            .reduce(into: [String: Data]()) { out, entry in
                if let id = entry["id"] as? String { out[id] = try? JSONSerialization.data(withJSONObject: entry) }
            }
        let boardRaw = try await api.data("api/board")
        let board = try decoder.decode(Remote.Board.self, from: boardRaw)
        let library: Remote.Library = try await api.get("api/library")
        let profileRaw = try? await api.data("api/search-profile")
        let profile = profileRaw.flatMap { try? decoder.decode(Remote.SearchProfile.self, from: $0) }
        let connector: Remote.Connector? = try? await api.get("api/connector")
        let stamps = try? await api.data("api/changes")

        // Pictures: the ones already here are reused (known by their link); only new ones are downloaded.
        Store.prepare(context)
        var pictures: [String: Data] = [:]
        let knownURLs = SyncState.assetURLs
        func reuse(_ data: Data?) {
            guard let data, let url = knownURLs[SyncState.digest(data)] else { return }
            pictures[url] = data
        }
        ((try? context.fetch(FetchDescriptor<ResumeDocument>())) ?? []).forEach { reuse($0.photo) }
        ((try? context.fetch(FetchDescriptor<JobApplication>())) ?? []).forEach { reuse($0.logo) }
        reuse((try? context.fetch(FetchDescriptor<SearchProfile>()))?.first?.signature)
        let wanted = Set(resumes.compactMap { $0.0.photo } + applications.compactMap(\.logo) + [profile?.signature].compactMap { $0 })
            .filter { !$0.isEmpty && pictures[$0] == nil }
        for path in wanted {
            if let data = await api.asset(path) {
                pictures[path] = data
                SyncState.remember(asset: data, at: path)
            }
        }
        func picture(_ path: String?) -> Data? {
            guard let path, !path.isEmpty else { return nil }
            return pictures[path]
        }

        // 2. Apply it all in one go, with no waiting in between, so an edit made meanwhile can't be overwritten.
        //    Items changed in the app and not yet sent are left as they are; the next sync sends them.
        let existingCVs = (try? context.fetch(FetchDescriptor<ResumeDocument>())) ?? []
        let existingApps = (try? context.fetch(FetchDescriptor<JobApplication>())) ?? []
        let oldRemoteIDs = Dictionary(uniqueKeysWithValues: existingCVs.compactMap { cv in cv.remoteID.map { (cv.id, $0) } })
        func unsent(_ cv: ResumeDocument) -> Bool {
            guard cv.remoteJSON != nil, let synced = cv.syncDigest,
                  let json = SforzaExport.resume(cv, remoteIDs: oldRemoteIDs, photoURL: SyncState.url(of: cv.photo) ?? "") else { return false }
            return SyncState.digest(json: json) != synced
        }
        func unsent(_ card: JobApplication) -> Bool {
            guard card.remoteJSON != nil, let synced = card.syncDigest else { return false }
            return SyncState.digest(json: SforzaExport.application(card, remoteIDs: oldRemoteIDs, logoURL: SyncState.url(of: card.logo) ?? "")) != synced
        }
        let keepCVs = Set(existingCVs.filter(unsent).map(\.id))
        let keepCards = Set(existingApps.filter(unsent).map(\.id))
        let base = try? context.fetch(FetchDescriptor<KnowledgeBase>()).first
        let localProfile = try? context.fetch(FetchDescriptor<SearchProfile>()).first
        let oldColumns = (try? context.fetch(FetchDescriptor<BoardColumn>())) ?? []
        let keepBoard = SyncState.boardDigest.map { $0 != SyncState.digest(json: SforzaExport.board(oldColumns)) } ?? false
        let keepLibrary = base.flatMap { base in SyncState.libraryDigest.map { $0 != SyncState.digest(json: SforzaExport.library(base)) } } ?? false
        let keepProfile = localProfile.flatMap { local in
            SyncState.profileDigest.map { $0 != SyncState.digest(json: SforzaExport.profile(local, signatureURL: SyncState.url(of: local.signature) ?? "")) }
        } ?? false
        let keepAppearance = SyncState.appearanceDigest.map { $0 != SyncState.digest(json: SforzaExport.appearance(appearance)) } ?? false

        // CVs
        var cvByRemote: [String: ResumeDocument] = [:]
        for (remote, raw) in resumes {
            if let cv = existingCVs.first(where: { $0.remoteID == remote.id }), keepCVs.contains(cv.id) {
                cvByRemote[remote.id] = cv
                summary.resumes += 1
                continue
            }
            let cv = existingCVs.first { $0.remoteID == remote.id } ?? {
                let new = ResumeDocument(name: remote.name ?? "CV")
                new.remoteID = remote.id
                context.insert(new)
                return new
            }()
            apply(remote, to: cv)
            cv.remoteJSON = raw
            cv.photo = picture(remote.photo)
            cvByRemote[remote.id] = cv
            summary.resumes += 1
        }
        for (remote, _) in resumes {
            guard let cv = cvByRemote[remote.id], !keepCVs.contains(cv.id) else { continue }
            cv.baseID = remote.baseId.flatMap { cvByRemote[$0]?.id }
        }
        if cvByRemote.values.contains(where: \.isMain) {
            for cv in existingCVs where cv.remoteID == nil && cv.isMain { cv.isMain = false }
        }
        removeUntouchedBlankCVs(context)

        // Board: the account's columns replace the ones here, unless the board was changed here and not yet sent.
        var columns = oldColumns
        if !keepBoard {
            oldColumns.forEach(context.delete)
            columns = []
            for (index, column) in Self.columns(of: board).enumerated() {
                let new = BoardColumn(key: column.key, label: column.label, position: index)
                context.insert(new)
                columns.append(new)
            }
        }

        // Applications and letters
        var cardByRemote: [String: JobApplication] = [:]
        for remote in applications {
            if let card = existingApps.first(where: { $0.remoteID == remote.id }), keepCards.contains(card.id) {
                cardByRemote[remote.id] = card
                summary.applications += 1
                continue
            }
            let application = existingApps.first { $0.remoteID == remote.id } ?? {
                let new = JobApplication()
                new.remoteID = remote.id
                context.insert(new)
                return new
            }()
            summary.letters += apply(remote, to: application, cvs: cvByRemote, context: context)
            application.logo = picture(remote.logo)
            application.remoteJSON = applicationJSON[remote.id]
            cardByRemote[remote.id] = application
            summary.applications += 1
        }

        // Deleted on the server (on the website, or by an agent): gone here too.
        for card in existingApps where card.remoteID.map({ cardByRemote[$0] == nil }) == true {
            context.delete(card)
        }
        for cv in existingCVs where cv.remoteID.map({ cvByRemote[$0] == nil }) == true {
            context.delete(cv)
        }

        // Knowledge base and job search
        if let base, !keepLibrary {
            base.library = Library(
                projects: (library.projects ?? []).map { item($0, .projects) },
                skills: (library.skills ?? []).map { item($0, .skills) },
                experience: (library.experience ?? []).map { item($0, .experience) },
                certifications: (library.certifications ?? []).map { item($0, .certifications) }
            )
            base.notes = library.notes ?? ""
        }
        if let profile, let localProfile, !keepProfile {
            apply(profile, to: localProfile)
            localProfile.signature = picture(profile.signature)
        }
        if let appearanceRemote = me.appearance, !keepAppearance {
            appearance.adopt(appearanceRemote)
        }
        Keychain.set(connector?.url, for: AccountKeys.connector)

        // What was just imported counts as synced; items kept with unsent changes keep their old fingerprint.
        let remoteIDs = Dictionary(uniqueKeysWithValues: cvByRemote.map { ($0.value.id, $0.key) })
        for cv in cvByRemote.values where !keepCVs.contains(cv.id) {
            if let json = SforzaExport.resume(cv, remoteIDs: remoteIDs, photoURL: SyncState.url(of: cv.photo) ?? "") {
                cv.syncDigest = SyncState.digest(json: json)
            }
        }
        for card in cardByRemote.values where !keepCards.contains(card.id) {
            card.syncDigest = SyncState.digest(json: SforzaExport.application(card, remoteIDs: remoteIDs, logoURL: SyncState.url(of: card.logo) ?? ""))
        }
        if !keepBoard {
            SyncState.rawBoard = boardRaw
            SyncState.boardDigest = SyncState.digest(json: SforzaExport.board(columns))
        }
        if let base, !keepLibrary { SyncState.libraryDigest = SyncState.digest(json: SforzaExport.library(base)) }
        if let localProfile, !keepProfile {
            SyncState.rawProfile = profileRaw
            SyncState.profileDigest = SyncState.digest(json: SforzaExport.profile(localProfile, signatureURL: SyncState.url(of: localProfile.signature) ?? ""))
        }
        if !keepAppearance { SyncState.appearanceDigest = SyncState.digest(json: SforzaExport.appearance(appearance)) }
        SyncState.knownResumes = Set(cvByRemote.keys)
        SyncState.knownApplications = Set(cardByRemote.keys)
        if let stamps { SyncState.changeStamps = stamps }

        try context.save()
        return summary
    }

    // MARK: CVs

    private static func apply(_ remote: Remote.Resume, to cv: ResumeDocument) {
        cv.name = remote.name ?? cv.name
        cv.isMaster = remote.kind != "tailored"
        cv.isMain = remote.isMain ?? false
        cv.template = remote.template.flatMap(TemplateID.init(rawValue:)) ?? .signature
        cv.accentHex = remote.style?.accent ?? cv.template.accentHex
        cv.fontSize = remote.style?.fontSize ?? cv.template.fontSize
        cv.showPhoto = remote.style?.showPhoto ?? true
        cv.showIcons = remote.style?.showIcons ?? true
        cv.centerHeader = remote.style?.headerAlign.map { $0 == "center" } ?? cv.template.centeredHeader
        let source = remote.sourceLang.flatMap(Lang.init(rawValue:)) ?? .en
        var contents: [Lang: ResumeContent] = [:]
        for (key, content) in remote.content ?? [:] {
            if let lang = Lang(rawValue: key) { contents[lang] = Self.content(content, lang: lang) }
        }
        if contents.isEmpty { contents[source] = .blank(source) }
        cv.contentData = (try? JSONEncoder().encode(contents)) ?? cv.contentData
        cv.sourceLang = contents[source] != nil ? source : (contents.keys.first ?? source)
        cv.jobTitle = remote.job?.title ?? ""
        cv.jobCompany = remote.job?.company ?? ""
        cv.jobURL = remote.job?.url ?? ""
        cv.createdAt = RemoteDate.parse(remote.createdAt) ?? cv.createdAt
        cv.updatedAt = RemoteDate.parse(remote.updatedAt) ?? .now
    }

    private static func content(_ remote: Remote.Content, lang: Lang) -> ResumeContent {
        let contacts = (remote.personal?.contacts ?? []).map { contact in
            var out = Contact(type: contact.type.flatMap(ContactType.init(rawValue:)) ?? .other, value: contact.value ?? "")
            if let id = contact.id { out.id = id }
            return out
        }
        let sections = (remote.sections ?? []).compactMap { remote -> CVSection? in
            guard let type = remote.type.flatMap(SectionType.init(rawValue:)) else { return nil }
            var section = CVSection(type: type, lang: lang)
            if let id = remote.id { section.id = id }
            section.title = remote.title ?? section.title
            section.visible = remote.visible ?? true
            section.text = remote.text ?? ""
            section.items = (remote.items ?? []).map { item($0, type) }
            return section
        }
        return ResumeContent(
            personal: Personal(name: remote.personal?.name ?? "", headline: remote.personal?.headline ?? "", contacts: contacts),
            sections: sections
        )
    }

    /// One entry, its fields moved to where `SectionType.fields` expects them.
    private static func item(_ remote: Remote.Item, _ type: SectionType) -> SectionItem {
        var item = SectionItem()
        if let id = remote.id { item.id = id }
        item.hidden = remote.hidden ?? false
        item.url = remote.url ?? ""
        item.location = remote.location ?? ""
        item.start = remote.start ?? ""
        item.end = remote.end ?? ""
        item.current = remote.current ?? false
        item.date = remote.date ?? ""
        item.details = remote.details ?? ""
        item.description = remote.description ?? ""
        switch type {
        case .experience:
            item.title = remote.position ?? ""
            item.subtitle = remote.company ?? ""
        case .education:
            item.title = remote.degree ?? ""
            item.subtitle = remote.school ?? ""
        case .projects:
            item.title = remote.name ?? ""
            item.subtitle = remote.subtitle ?? ""
        case .skills:
            item.title = remote.name ?? ""
            item.level = remote.level?.number ?? 0
        case .certifications:
            item.title = remote.name ?? ""
            item.subtitle = remote.issuer ?? ""
        case .languages:
            item.title = remote.name ?? ""
            item.subtitle = remote.level?.text ?? ""
            item.level = Int(remote.rating ?? 0)
        case .custom, .summary:
            item.title = remote.title ?? ""
            item.subtitle = remote.subtitle ?? ""
        }
        return item
    }

    /// The empty master CV a new install starts with makes way for the account's CVs.
    private static func removeUntouchedBlankCVs(_ context: ModelContext) {
        for cv in (try? context.fetch(FetchDescriptor<ResumeDocument>())) ?? [] where cv.remoteID == nil {
            let content = cv.bestContent(for: nil)
            let untouched = content.personal.name.isEmpty && content.sections.allSatisfy { $0.text.isEmpty && $0.items.isEmpty }
            if untouched, cv.applications.isEmpty { context.delete(cv) }
        }
    }

    // MARK: Board

    /// The built-in stages the account kept, under its names, with its own columns after the stage each follows.
    private static func columns(of board: Remote.Board) -> [(key: String, label: String)] {
        let hidden = Set(board.hidden ?? [])
        var out: [(key: String, label: String)] = []
        for stage in BuiltinStage.allCases {
            if !hidden.contains(stage.rawValue) {
                out.append((stage.rawValue, board.labels?[stage.rawValue] ?? stage.label))
            }
            for column in board.columns ?? [] where BuiltinStage.base(ofKey: column.id) == stage && column.id.hasPrefix("col_") {
                out.append((column.id, column.label ?? stage.label))
            }
        }
        return out.isEmpty ? BuiltinStage.allCases.map { ($0.rawValue, $0.label) } : out
    }

    // MARK: Applications

    /// Returns the number of letters.
    private static func apply(_ remote: Remote.Application, to application: JobApplication, cvs: [String: ResumeDocument], context: ModelContext) -> Int {
        application.stage = remote.stage ?? BuiltinStage.saved.rawValue
        application.order = remote.order ?? 0
        application.title = remote.title ?? ""
        application.company = remote.company ?? ""
        application.url = remote.url ?? ""
        application.applyURL = remote.applyUrl ?? ""
        application.location = remote.location ?? ""
        application.salary = remote.salary ?? ""
        application.department = remote.department ?? ""
        application.employment = remote.employment ?? ""
        application.workMode = remote.workMode ?? ""
        application.german = remote.german ?? ""
        application.source = remote.source ?? ""
        application.resume = remote.resumeId.flatMap { cvs[$0] }
        application.lang = remote.lang.flatMap(Lang.init(rawValue:))
        application.appliedOn = RemoteDate.parse(remote.appliedOn)
        application.postedOn = RemoteDate.parse(remote.postedOn)
        application.deadline = RemoteDate.parse(remote.deadline)
        application.nextStep = remote.nextStep ?? ""
        application.nextDate = RemoteDate.parse(remote.nextDate)
        application.contact = remote.contact ?? ""
        application.contactEmail = remote.contactEmail ?? ""
        application.notes = remote.notes ?? ""
        application.jobDescription = remote.description ?? ""
        application.fitScore = remote.fit?.score.map { Int($0) }
        application.fitSummary = remote.fit?.summary ?? ""
        application.formAnswers = (remote.formAnswers ?? []).map {
            FormAnswer(question: $0.question ?? "", answer: $0.answer ?? "", note: $0.note ?? "")
        }
        application.aiChecks = (remote.aiChecks ?? []).map {
            AICheck(doc: $0.doc ?? "cv", lang: $0.lang.flatMap(Lang.init(rawValue:)) ?? .en, tool: $0.tool ?? "",
                    aiPercent: Int($0.aiPercent ?? 0), at: RemoteDate.parse($0.at) ?? .now, note: $0.note ?? "")
        }
        application.history = (remote.history ?? []).compactMap { event in
            guard let stage = event.stage, let at = RemoteDate.parse(event.at) else { return nil }
            return StageEvent(stage: stage, at: at)
        }
        application.letterLog = (remote.letterLog ?? []).compactMap { entry in
            guard let lang = entry.lang.flatMap(Lang.init(rawValue:)), let what = entry.what.flatMap(LetterLogEntry.What.init(rawValue:)) else { return nil }
            return LetterLogEntry(lang: lang, at: RemoteDate.parse(entry.at) ?? .now, what: what)
        }
        application.letterAccentHex = remote.letterStyle?.accent
        application.letterFontSize = remote.letterStyle?.fontSize
        application.letterShowLogo = remote.letterStyle?.showLogo ?? true

        // The letters are replaced by the account's.
        for letter in application.letters { context.delete(letter) }
        application.letters = []
        for (key, remoteLetter) in remote.letters ?? [:] {
            guard let lang = Lang(rawValue: key) else { continue }
            let letter = CoverLetter(lang: lang, subject: remoteLetter.subject ?? "", recipient: remoteLetter.recipient ?? "", body: remoteLetter.body ?? "")
            letter.date = RemoteDate.parse(remoteLetter.date) ?? .now
            letter.notes = remoteLetter.notes ?? ""
            letter.enclosures = remoteLetter.enclosures ?? ""
            letter.layoutRaw = remoteLetter.layout.flatMap(LetterLayout.init(rawValue:))?.rawValue
            letter.updatedAt = RemoteDate.parse(remoteLetter.updatedAt) ?? .now
            if let sent = remote.sentLetters?[key] {
                letter.sentSubject = sent.subject ?? ""
                letter.sentRecipient = sent.recipient ?? ""
                letter.sentBody = sent.body ?? ""
                letter.sentAt = RemoteDate.parse(sent.at) ?? application.appliedOn ?? .now
            }
            application.letters.append(letter)
        }
        application.createdAt = RemoteDate.parse(remote.createdAt) ?? application.createdAt
        application.updatedAt = RemoteDate.parse(remote.updatedAt) ?? .now
        return application.letters.count
    }

    // MARK: Job search

    private static func apply(_ remote: Remote.SearchProfile, to profile: SearchProfile) {
        profile.roles = remote.roles ?? ""
        profile.country = remote.country ?? ""
        profile.locations = remote.locations ?? ""
        profile.radiusKm = Int(remote.radiusKm ?? 30)
        profile.jobTypesRaw = remote.jobTypes ?? []
        profile.workModes = remote.workModes ?? []
        profile.germanLevel = remote.germanLevel ?? ""
        profile.germanLimitRaw = remote.germanLimit ?? GermanLimit.b1.rawValue
        profile.availability = remote.availability ?? ""
        profile.start = remote.start ?? ""
        profile.salary = remote.salary ?? ""
        profile.workPermit = remote.workPermit ?? ""
        profile.targets = remote.targets ?? ""
        profile.sites = remote.sites ?? ""
        profile.avoid = remote.avoid ?? ""
        profile.docLangsRaw = remote.docLangs ?? DocLangs.postingAndEnglish.rawValue
        profile.maxAIPercent = Int(remote.maxAiPercent ?? 30)
        profile.perRun = Int(remote.perRun ?? 5)
        profile.minFit = Int(remote.minFit ?? 60)
        profile.notes = remote.notes ?? ""
        profile.cvRules = remote.cvRules ?? ""
        profile.letterHideContactsRaw = remote.letterHideContacts ?? []
        profile.updatedAt = .now
    }
}

/// Keychain and preference keys of the Sforza account.
enum AccountKeys {
    static let session = "sforza.session"
    static let connector = "sforza.connector"
    static let server = "sforza.server"
    static let username = "sforza.username"
    static let lastImport = "sforza.lastImport"
}
