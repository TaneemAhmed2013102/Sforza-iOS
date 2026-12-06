//
//  AIBridge.swift
//  Sforza
//
//  The link between the user's own AI (Claude, ChatGPT or Gemini, signed in on their websites inside the app) and
//  the app. Requests from the app go into the chat with the data they need and a short "save protocol"; when the
//  user asks the AI to save something to the app, it answers with a JSON block marked "sforza", which the AI page
//  picks up and saves here: job postings to the Saved column, CVs to My CVs, letters to their application.
//

import Foundation
import SwiftData
import SwiftUI

@MainActor
enum AIBridge {
    // MARK: The save protocol

    /// How the AI hands results back. Written as prose, not JSON, so the prompt itself is never mistaken for a block.
    static let protocolText = """
    Saving to my Sforza app: whenever I ask you to save something to the app (or to Sforza), answer with exactly one \
    code block holding a JSON object whose first key is "sforza" with the value 1, plus "type" and the fields below. \
    The app reads that block from this chat and saves it.
    • Job postings: type "jobs" and "jobs", a list of objects with title, company, location, url (the posting's own \
    link), source, workMode (On-site, Hybrid or Remote), employment, salary, postedOn and deadline (YYYY-MM-DD or \
    empty), description (the tasks and requirements, 120–250 words), fitScore (0–100) and fitSummary (why it fits and \
    the gaps). Only real postings you found, with their real links.
    • A CV: type "cv" with name, lang (en, de or fr), cvId when you were given one, job (title, company, url) when it \
    is for a job, and content: {personal: {name, headline, contacts: [{type, value}]}, sections: [{id, type, title, \
    visible, text, items: [{id, title, subtitle, location, start, end, current, date, details, description, level, \
    url}]}]}. Section types: summary (text holds the paragraph), experience (title = position, subtitle = company), \
    education (title = degree, subtitle = school), projects (title = name), skills (title = group, details = the \
    skills), certifications (title = name, subtitle = issuer), languages (title = language, subtitle = level such as \
    C1, level = rating 0–5), custom. A description holds one point per line starting with "- "; **bold** marks keywords.
    • A cover letter: type "letter" with company, title (the job), lang, subject, recipient (the address block, one \
    line per row) and body (salutation, paragraphs with a blank line between them, closing; no name at the end).
    • A fit estimate: type "fit" with company, title, score (0–100) and summary.
    Use only facts from my CV, my knowledge base and the posting; never invent employers, dates, degrees or numbers.
    """

    // MARK: Requests

    /// My profile for the chat: what I look for, my master CV and my knowledge base, with the save protocol.
    static func profilePrompt(in context: ModelContext) -> String {
        """
        I'm using you with my job-search app Sforza. Here is what you need to know about me.

        \(wishes(in: context))

        My master CV (JSON):
        \(encode(master(in: context)?.bestContent(for: nil)))

        My knowledge base (extra projects, skills, experience and notes):
        \(knowledge(in: context))

        \(protocolText)

        Reply "Ready" and wait for my request.
        """
    }

    static func findJobsPrompt(in context: ModelContext) -> String {
        let board = ((try? context.fetch(FetchDescriptor<JobApplication>())) ?? [])
            .map { "- \($0.company): \($0.title)" }
            .joined(separator: "\n")
        let perRun = profile(in: context)?.perRun ?? 5
        return """
        Use web search (turn it on if it is off) to find up to \(perRun) job postings that are open now (published in \
        about the last 30 days) and fit my job-search details, my master CV and my knowledge base below. Prefer the \
        sites I list, open each posting to check it is still open, and skip jobs already on my board. List them for me \
        with a line on why each fits, then save them to the app.

        \(wishes(in: context))

        My master CV (JSON):
        \(encode(master(in: context)?.bestContent(for: nil)))

        My knowledge base:
        \(knowledge(in: context))

        Already on my board:
        \(board.isEmpty ? "(nothing yet)" : board)

        \(protocolText)
        """
    }

    static func tailorPrompt(for application: JobApplication) -> String {
        guard let context = application.modelContext else { return "" }
        let cv = master(in: context)
        let lang = application.lang ?? cv?.sourceLang ?? .en
        return """
        Tailor my CV for this job, in \(lang.englishName). Reorder, select and rephrase so the posting's requirements are \
        visibly met, with the posting's own words where they are true, and keep it to one page. Then save it to the app \
        as a CV with lang "\(lang.rawValue)" and job title "\(application.title)", company "\(application.company)", url \
        "\(application.url)".

        \(job(application))

        My master CV (JSON):
        \(encode(cv?.bestContent(for: lang)))

        My knowledge base:
        \(knowledge(in: context))
        \(rules(in: context))

        \(protocolText)
        """
    }

    static func letterPrompt(for application: JobApplication, lang: Lang) -> String {
        guard let context = application.modelContext else { return "" }
        let cv = application.resume ?? master(in: context)
        return """
        Write my motivation letter for this job in \(lang.englishName), then save it to the app as a letter (lang "\(lang.rawValue)", \
        company "\(application.company)", title "\(application.title)"). Plain, specific and warm, about 250–350 words in \
        3–4 paragraphs, no clichés.

        \(job(application))
        Contact: \(application.contact)

        My CV (JSON):
        \(encode(cv?.bestContent(for: lang)))

        Notes about me:
        \(knowledge(in: context))
        \(rules(in: context))

        \(protocolText)
        """
    }

    static func fitPrompt(for application: JobApplication) -> String {
        guard let context = application.modelContext else { return "" }
        let cv = application.resume ?? master(in: context)
        return """
        How well do I fit this job? Score 0–100 as a careful recruiter would: the share of must-have requirements my CV \
        proves, lower when a hard requirement (language level, degree, permit, location) is missing. Explain in two or \
        three sentences, then save it to the app as a fit (company "\(application.company)", title "\(application.title)").

        \(job(application))

        My CV (JSON):
        \(encode(cv?.bestContent(for: application.lang)))

        \(wishes(in: context))

        \(protocolText)
        """
    }

    static func translatePrompt(for resume: ResumeDocument, content: ResumeContent, from source: Lang, to target: Lang) -> String {
        """
        Translate my CV from \(source.englishName) into \(target.englishName) the way a native recruiter would write it: headings, \
        headline, descriptions and levels; keep names of companies, schools, products and tools, ids, dates, links and \
        the structure. Then save it to the app as a CV with cvId "\(resume.id.uuidString)" and lang "\(target.rawValue)".

        My CV (JSON):
        \(encode(content))

        \(protocolText)
        """
    }

    // MARK: Context

    private static func master(in context: ModelContext) -> ResumeDocument? {
        let all = (try? context.fetch(FetchDescriptor<ResumeDocument>())) ?? []
        return all.first { $0.isMaster && $0.isMain } ?? all.first(where: \.isMaster) ?? all.first
    }

    private static func profile(in context: ModelContext) -> SearchProfile? {
        try? context.fetch(FetchDescriptor<SearchProfile>()).first
    }

    private static func wishes(in context: ModelContext) -> String {
        guard let profile = profile(in: context) else { return "" }
        var text = MCPPrompts.wishes(profile)
        if !profile.sites.isEmpty { text += "\nJob sites to search first:\n\(profile.sites)" }
        text += "\nLowest fit worth saving: \(profile.minFit)."
        return text
    }

    private static func knowledge(in context: ModelContext) -> String {
        guard let base = try? context.fetch(FetchDescriptor<KnowledgeBase>()).first else { return "(empty)" }
        return "\(encode(base.library))\nNotes: \(base.notes)"
    }

    private static func rules(in context: ModelContext) -> String {
        guard let rules = profile(in: context)?.cvRules, !rules.isEmpty else { return "" }
        return "\nMy own rules for CVs and letters:\n\(rules)"
    }

    private static func job(_ application: JobApplication) -> String {
        """
        The job: \(application.title) at \(application.company)\(application.location.isEmpty ? "" : ", \(application.location)")
        \(application.url.isEmpty ? "" : "Link: \(application.url)")
        Posting:
        \(application.jobDescription.isEmpty
            ? (application.url.isEmpty ? "(not saved: ask me to paste the posting before you start)" : "(not saved: open the link, or ask me to paste it)")
            : application.jobDescription)
        """
    }

    /// Compact JSON for the chat: empty fields, defaults and the app's internal ids left out, so a CV fits easily
    /// into a message. Missing fields come back as their defaults when the AI's answer is read.
    static func encode<T: Encodable>(_ value: T?) -> String {
        guard let value, let data = try? JSONEncoder().encode(value),
              let object = try? JSONSerialization.jsonObject(with: data),
              let compact = try? JSONSerialization.data(withJSONObject: prune(object) ?? [:], options: [.sortedKeys, .withoutEscapingSlashes])
        else { return "{}" }
        return String(data: compact, encoding: .utf8) ?? "{}"
    }

    private static func prune(_ value: Any) -> Any? {
        switch value {
        case let dictionary as [String: Any]:
            var out: [String: Any] = [:]
            for (key, item) in dictionary where key != "id" {
                // A hidden section must stay hidden; "visible" defaults to true when left out.
                if key == "visible", let shown = item as? Bool {
                    if !shown { out[key] = false }
                    continue
                }
                if let kept = prune(item) { out[key] = kept }
            }
            return out.isEmpty ? nil : out
        case let array as [Any]:
            let kept = array.compactMap(prune)
            return kept.isEmpty ? nil : kept
        case let text as String:
            return text.isEmpty ? nil : text
        case let number as NSNumber:
            // false and 0 are the defaults ("hidden": false, "level": 0).
            return number == 0 ? nil : number
        default:
            return value
        }
    }

    // MARK: Saving

    /// A block the AI wrote: saved once, even when the chat is shown again.
    static func save(_ json: String, in context: ModelContext) -> String? {
        let digest = stableDigest(json)
        var done = UserDefaults.standard.stringArray(forKey: "ai.savedBlocks") ?? []
        guard !done.contains(digest) else { return nil }
        guard let object = (try? JSONSerialization.jsonObject(with: Data(json.utf8))) as? [String: Any],
              object["sforza"] != nil else { return nil }
        let message: String?
        switch (object["type"] as? String ?? "").lowercased() {
        case "jobs", "job": message = saveJobs(object, in: context)
        case "cv", "resume": message = saveCV(object, in: context)
        case "letter", "coverletter", "cover_letter": message = saveLetter(object, in: context)
        case "fit": message = saveFit(object, in: context)
        default: message = nil
        }
        if message != nil {
            done.append(digest)
            UserDefaults.standard.set(Array(done.suffix(500)), forKey: "ai.savedBlocks")
            try? context.save()
        }
        return message
    }

    /// The same text gives the same digest on every launch (unlike `hashValue`).
    private static func stableDigest(_ text: String) -> String {
        var hash: UInt64 = 1469598103934665603
        for byte in text.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 1099511628211
        }
        return String(hash, radix: 36)
    }

    private static func string(_ object: [String: Any], _ key: String) -> String {
        if let text = object[key] as? String { return text.trimmingCharacters(in: .whitespacesAndNewlines) }
        if let number = object[key] as? NSNumber { return number.stringValue }
        return ""
    }

    private static func savedColumn(in context: ModelContext) -> String {
        let columns = (try? context.fetch(FetchDescriptor<BoardColumn>(sortBy: [SortDescriptor(\.position)]))) ?? []
        return columns.first { $0.base == .saved }?.key ?? columns.first?.key ?? BuiltinStage.saved.rawValue
    }

    private static func application(company: String, title: String, in context: ModelContext) -> JobApplication? {
        let all = (try? context.fetch(FetchDescriptor<JobApplication>())) ?? []
        let company = company.lowercased()
        let title = title.lowercased()
        let sameCompany = all.filter { !company.isEmpty && ($0.company.lowercased().contains(company) || company.contains($0.company.lowercased())) && !$0.company.isEmpty }
        return sameCompany.first { $0.title.lowercased() == title }
            ?? sameCompany.first { !title.isEmpty && ($0.title.lowercased().contains(title) || title.contains($0.title.lowercased())) }
            ?? (sameCompany.count == 1 ? sameCompany.first : nil)
    }

    private static func newCard(company: String, title: String, in context: ModelContext) -> JobApplication {
        let key = savedColumn(in: context)
        let all = (try? context.fetch(FetchDescriptor<JobApplication>())) ?? []
        let card = JobApplication(title: title, company: company, stage: key, order: BoardActions.topOrder(in: key, among: all))
        let main = master(in: context)
        card.resume = main
        card.lang = main?.sourceLang
        context.insert(card)
        return card
    }

    private static func saveJobs(_ object: [String: Any], in context: ModelContext) -> String? {
        let jobs = (object["jobs"] as? [[String: Any]]) ?? (object["job"] as? [String: Any]).map { [$0] } ?? []
        guard !jobs.isEmpty else { return nil }
        let key = savedColumn(in: context)
        var existing = (try? context.fetch(FetchDescriptor<JobApplication>())) ?? []
        var order = BoardActions.topOrder(in: key, among: existing)
        let main = master(in: context)
        var saved = 0
        for job in jobs {
            let title = string(job, "title"), company = string(job, "company"), url = string(job, "url")
            guard !(title.isEmpty && company.isEmpty) else { continue }
            let duplicate = existing.contains { card in
                (!url.isEmpty && !card.url.isEmpty && linkKey(card.url) == linkKey(url))
                    || (card.company.lowercased() == company.lowercased() && card.title.lowercased() == title.lowercased())
            }
            if duplicate { continue }
            let card = JobApplication(title: title, company: company, stage: key, order: order)
            order -= 1
            card.url = url
            card.location = string(job, "location")
            card.source = string(job, "source").isEmpty ? AddApplicationView.source(of: url) : string(job, "source")
            card.workMode = string(job, "workMode")
            card.employment = string(job, "employment")
            card.salary = string(job, "salary")
            card.german = string(job, "german")
            card.postedOn = RemoteDate.parse(string(job, "postedOn"))
            card.deadline = RemoteDate.parse(string(job, "deadline"))
            card.jobDescription = string(job, "description")
            card.fitScore = (job["fitScore"] as? NSNumber).map { max(0, min(100, $0.intValue)) }
            card.fitSummary = string(job, "fitSummary")
            card.resume = main
            card.lang = main?.sourceLang
            context.insert(card)
            existing.append(card)
            saved += 1
        }
        let column = (try? context.fetch(FetchDescriptor<BoardColumn>()))?.first { $0.key == key }?.label ?? "Saved"
        return saved == 0 ? "Those jobs are already on your board." : "Saved \(saved) job\(saved == 1 ? "" : "s") to \(column)."
    }

    private static func saveCV(_ object: [String: Any], in context: ModelContext) -> String? {
        guard let raw = object["content"], let data = try? JSONSerialization.data(withJSONObject: raw),
              var content = try? JSONDecoder().decode(ResumeContent.self, from: data), !content.sections.isEmpty else { return nil }
        let lang = Lang(rawValue: string(object, "lang").lowercased()) ?? .en
        let all = (try? context.fetch(FetchDescriptor<ResumeDocument>())) ?? []
        // A translation or rewrite of a CV that is already here.
        if let id = UUID(uuidString: string(object, "cvId")), let cv = all.first(where: { $0.id == id }) {
            if content.personal.contacts.isEmpty { content.personal.contacts = cv.bestContent(for: nil).personal.contacts }
            cv.setContent(content, for: lang)
            return "Saved the \(lang.name) version of “\(cv.name)” to My CVs."
        }
        let base = master(in: context)
        if content.personal.name.isEmpty, let personal = base?.bestContent(for: lang).personal { content.personal = personal }
        let job = object["job"] as? [String: Any] ?? [:]
        let jobTitle = string(job, "title"), jobCompany = string(job, "company")
        let name = string(object, "name").isEmpty ? [jobCompany, jobTitle].filter { !$0.isEmpty }.joined(separator: " – ") : string(object, "name")
        let cv = base?.duplicate(name: name.isEmpty ? "CV from AI" : name, tailored: true) ?? ResumeDocument(name: name.isEmpty ? "CV from AI" : name, isMaster: false)
        cv.isMaster = false
        cv.sourceLang = lang
        cv.contentData = (try? JSONEncoder().encode([lang: content])) ?? cv.contentData
        cv.jobTitle = jobTitle
        cv.jobCompany = jobCompany
        cv.jobURL = string(job, "url")
        context.insert(cv)
        if !jobCompany.isEmpty, let card = application(company: jobCompany, title: jobTitle, in: context) {
            card.resume = cv
            card.lang = lang
            return "Saved “\(cv.name)” to My CVs and linked it to \(card.company)."
        }
        return "Saved “\(cv.name)” to My CVs."
    }

    private static func saveLetter(_ object: [String: Any], in context: ModelContext) -> String? {
        let body = string(object, "body")
        guard !body.isEmpty else { return nil }
        let company = string(object, "company"), title = string(object, "title")
        let lang = Lang(rawValue: string(object, "lang").lowercased()) ?? .en
        let card = application(company: company, title: title, in: context)
            ?? newCard(company: company.isEmpty ? "Unknown company" : company, title: title, in: context)
        let letter: CoverLetter
        if let existing = card.letter(for: lang) {
            letter = existing
            card.logLetterChange(lang, .edited)
        } else {
            letter = CoverLetter(lang: lang)
            card.letters.append(letter)
            card.logLetterChange(lang, .added)
        }
        letter.subject = string(object, "subject")
        letter.recipient = string(object, "recipient")
        letter.body = body
        letter.updatedAt = .now
        return "Saved the \(lang.name) letter to \(card.company)\(card.title.isEmpty ? "" : " – \(card.title)")."
    }

    private static func saveFit(_ object: [String: Any], in context: ModelContext) -> String? {
        guard let score = object["score"] as? NSNumber,
              let card = application(company: string(object, "company"), title: string(object, "title"), in: context) else { return nil }
        card.fitScore = max(0, min(100, score.intValue))
        card.fitSummary = string(object, "summary")
        return "Saved a fit of \(card.fitScore ?? 0) to \(card.company)."
    }

    /// A link without tracking parameters, to spot the same posting twice.
    static func linkKey(_ url: String) -> String {
        guard var parts = URLComponents(string: url.trimmingCharacters(in: .whitespaces)) else { return url.lowercased() }
        parts.queryItems = parts.queryItems?.filter { !$0.name.lowercased().hasPrefix("utm_") && $0.name != "refId" && $0.name != "trackingId" }
        if parts.queryItems?.isEmpty == true { parts.queryItems = nil }
        parts.fragment = nil
        var out = (parts.host ?? "").lowercased().replacing("www.", with: "") + parts.path + (parts.query.map { "?\($0)" } ?? "")
        while out.hasSuffix("/") { out.removeLast() }
        return out
    }
}

/// A request for the user's AI, opened on the AI page and typed into its chat.
struct AIRequest: Identifiable, Equatable {
    let id = UUID()
    let text: String
}

extension EnvironmentValues {
    /// Opens the AI page and puts a prepared request into the chat.
    @Entry var askAI: (String) -> Void = { _ in }
}
