//
//  ResumeContent.swift
//  Sforza
//
//  The content of one language version of a CV: the personal header and its sections.
//  These are plain Codable values; a `ResumeDocument` stores them per language.
//

import Foundation

nonisolated struct Contact: Codable, Hashable, Identifiable, Sendable {
    var id = UUID().uuidString
    var type: ContactType
    var value: String = ""

    /// The link a contact opens, worked out from its value.
    var url: URL? {
        let v = value.trimmingCharacters(in: .whitespaces)
        guard !v.isEmpty else { return nil }
        switch type {
        case .email: return URL(string: "mailto:\(v)")
        case .phone: return URL(string: "tel:\(v.filter { $0.isNumber || $0 == "+" })")
        case .location: return nil
        default: return URL(string: v.hasPrefix("http") ? v : "https://\(v)")
        }
    }
}

nonisolated struct Personal: Codable, Hashable, Sendable {
    var name: String = ""
    var headline: String = ""
    var contacts: [Contact] = []

    /// The city of the location contact ("Essen, Germany" → "Essen"), printed with a letter's date.
    var city: String {
        guard let location = contacts.first(where: { $0.type == .location })?.value else { return "" }
        let parts = location.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
        let places = parts.map { $0.replacing(/^\d{4,6}\s+|\s+\d{4,6}$/, with: "") }.filter { !$0.isEmpty }
        return places.first(where: { !$0.contains(where: \.isNumber) }) ?? places.first ?? ""
    }
}

/// One entry of a section. The same shape serves every section type; `SectionType.fields` says which fields a type uses:
/// experience (position, company), projects (name, subtitle), education (degree, school), skills (group, details, level),
/// certifications (name, issuer, date), languages (name, level, rating) and custom entries.
nonisolated struct SectionItem: Codable, Hashable, Identifiable, Sendable {
    var id = UUID().uuidString
    var hidden = false
    var title: String = ""
    var subtitle: String = ""
    var url: String = ""
    var location: String = ""
    var start: String = ""
    var end: String = ""
    var current = false
    var date: String = ""
    var details: String = ""
    var description: String = ""
    /// 0 = no rating, 1…5
    var level: Int = 0

    /// "2024/07 – 2024/12", "2025/04 – Present"
    func dateRange(_ lang: Lang) -> String {
        let to = current ? lang.present : end
        switch (start.isEmpty, to.isEmpty) {
        case (false, false): return "\(start) – \(to)"
        case (false, true): return start
        case (true, false): return to
        case (true, true): return date
        }
    }
}

nonisolated struct CVSection: Codable, Hashable, Identifiable, Sendable {
    var id = UUID().uuidString
    var type: SectionType
    var title: String
    var visible = true
    /// The text of a summary section.
    var text: String = ""
    var items: [SectionItem] = []

    init(type: SectionType, lang: Lang) {
        self.type = type
        self.title = type.defaultTitle(lang)
    }

    var shownItems: [SectionItem] { items.filter { !$0.hidden } }
}

nonisolated struct ResumeContent: Codable, Hashable, Sendable {
    var personal = Personal()
    var sections: [CVSection] = []

    /// The usual sections, nothing filled in.
    static func blank(_ lang: Lang) -> ResumeContent {
        let types: [SectionType] = [.summary, .experience, .education, .projects, .skills, .languages, .certifications]
        return ResumeContent(
            personal: Personal(contacts: [Contact(type: .email), Contact(type: .phone), Contact(type: .location)]),
            sections: types.map { CVSection(type: $0, lang: lang) }
        )
    }

    /// A copy for another language: the same entries, with the section headings that were left at their default
    /// translated. The text itself stays for the user to translate.
    func copied(from source: Lang, to target: Lang) -> ResumeContent {
        var copy = self
        for index in copy.sections.indices where copy.sections[index].title == copy.sections[index].type.defaultTitle(source) {
            copy.sections[index].title = copy.sections[index].type.defaultTitle(target)
        }
        return copy
    }

    func items(of type: SectionType) -> [SectionItem] {
        sections.filter { $0.type == type }.flatMap(\.items)
    }
}

/// Extra material tailoring can pick from: the knowledge base.
nonisolated struct Library: Codable, Hashable, Sendable {
    var projects: [SectionItem] = []
    var skills: [SectionItem] = []
    var experience: [SectionItem] = []
    var certifications: [SectionItem] = []
}

// MARK: - Small value types of an application

nonisolated struct StageEvent: Codable, Hashable, Sendable {
    var stage: String
    var at: Date
}

/// One question of an application form and the answer to paste.
nonisolated struct FormAnswer: Codable, Hashable, Identifiable, Sendable {
    var id = UUID()
    var question: String = ""
    var answer: String = ""
    var note: String = ""
}

/// One run of an AI-text detector on a document of an application.
nonisolated struct AICheck: Codable, Hashable, Identifiable, Sendable {
    var id = UUID()
    /// "cv" or "letter"
    var doc: String = "cv"
    var lang: Lang = .en
    var tool: String = ""
    /// share of the text rated as AI-written, 0–100
    var aiPercent: Int = 0
    var at = Date.now
    var note: String = ""
}

/// One change to a letter of a sent card.
nonisolated struct LetterLogEntry: Codable, Hashable, Sendable {
    nonisolated enum What: String, Codable, Sendable {
        case edited, added, removed, restored
    }

    var lang: Lang
    var at: Date
    var what: What
}

// MARK: - Lenient decoding

// Missing fields take their defaults, so an AI answer or older saved data that leaves one out still loads.
// (Declared in extensions to keep the memberwise initialisers.)

extension Contact {
    nonisolated init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        type = (try? c.decodeIfPresent(ContactType.self, forKey: .type)) ?? .other
        value = try c.decodeIfPresent(String.self, forKey: .value) ?? ""
    }
}

extension Personal {
    nonisolated init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        headline = try c.decodeIfPresent(String.self, forKey: .headline) ?? ""
        contacts = try c.decodeIfPresent([Contact].self, forKey: .contacts) ?? []
    }
}

extension SectionItem {
    nonisolated init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        hidden = try c.decodeIfPresent(Bool.self, forKey: .hidden) ?? false
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        subtitle = try c.decodeIfPresent(String.self, forKey: .subtitle) ?? ""
        url = try c.decodeIfPresent(String.self, forKey: .url) ?? ""
        location = try c.decodeIfPresent(String.self, forKey: .location) ?? ""
        start = try c.decodeIfPresent(String.self, forKey: .start) ?? ""
        end = try c.decodeIfPresent(String.self, forKey: .end) ?? ""
        current = try c.decodeIfPresent(Bool.self, forKey: .current) ?? false
        date = try c.decodeIfPresent(String.self, forKey: .date) ?? ""
        details = try c.decodeIfPresent(String.self, forKey: .details) ?? ""
        description = try c.decodeIfPresent(String.self, forKey: .description) ?? ""
        level = try c.decodeIfPresent(Int.self, forKey: .level) ?? 0
    }
}

extension CVSection {
    nonisolated init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        type = (try? c.decodeIfPresent(SectionType.self, forKey: .type)) ?? .custom
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? type.defaultTitle(.en)
        visible = try c.decodeIfPresent(Bool.self, forKey: .visible) ?? true
        text = try c.decodeIfPresent(String.self, forKey: .text) ?? ""
        items = try c.decodeIfPresent([SectionItem].self, forKey: .items) ?? []
    }
}

extension ResumeContent {
    nonisolated init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        personal = try c.decodeIfPresent(Personal.self, forKey: .personal) ?? Personal()
        sections = try c.decodeIfPresent([CVSection].self, forKey: .sections) ?? []
    }
}
