//
//  Profile.swift
//  Sforza
//
//  The board's columns, the knowledge base and the job-search profile.
//

import Foundation
import SwiftData

/// A column of the board: one of the six built-in stages, or one the user added after a stage.
@Model
final class BoardColumn {
    /// The stage key cards point to: "saved", "applied", "col_draft_1a2b3c4d"…
    @Attribute(.unique) var key: String
    var label: String
    var position: Int

    init(key: String, label: String, position: Int) {
        self.key = key
        self.label = label
        self.position = position
    }

    var base: BuiltinStage { BuiltinStage.base(ofKey: key) }
    var isBuiltin: Bool { BuiltinStage(rawValue: key) != nil }
}

/// Extra material tailored CVs and letters pick from, on top of the master CV. There is one per store.
@Model
final class KnowledgeBase {
    /// JSON-encoded `Library`; read and write through `library`.
    var libraryData: Data
    /// Free-form facts: extra achievements, metrics, tools, context.
    var notes: String
    var updatedAt: Date

    init() {
        libraryData = (try? JSONEncoder().encode(Library())) ?? Data()
        notes = ""
        updatedAt = .now
    }

    var library: Library {
        get { (try? JSONDecoder().decode(Library.self, from: libraryData)) ?? Library() }
        set {
            guard newValue != library else { return }
            libraryData = (try? JSONEncoder().encode(newValue)) ?? libraryData
            updatedAt = .now
        }
    }
}

nonisolated enum JobType: String, Codable, CaseIterable, Identifiable, Sendable {
    case workingStudent = "working_student", minijob, studentAssistant = "student_assistant", internship, thesis
    case partTime = "part_time", fullTime = "full_time", trainee

    var id: String { rawValue }

    var label: String {
        switch self {
        case .workingStudent: "Working student (Werkstudent)"
        case .minijob: "Minijob (geringfügige Beschäftigung)"
        case .studentAssistant: "Student assistant (HiWi)"
        case .internship: "Internship (Praktikum)"
        case .thesis: "Thesis (Abschlussarbeit)"
        case .partTime: "Part-time"
        case .fullTime: "Full-time"
        case .trainee: "Trainee / graduate programme"
        }
    }
}

nonisolated enum GermanLimit: String, Codable, CaseIterable, Identifiable, Sendable {
    case none, basic, b1 = "B1", b2 = "B2", c1 = "C1", any

    var id: String { rawValue }

    var label: String {
        switch self {
        case .none: "No German required (English is the working language)"
        case .basic: "German nice to have, or basic (A1–A2)"
        case .b1: "Up to B1"
        case .b2: "Up to B2"
        case .c1: "Up to C1 (fluent)"
        case .any: "Any level"
        }
    }
}

nonisolated enum DocLangs: String, Codable, CaseIterable, Identifiable, Sendable {
    case posting, postingAndEnglish = "posting+en", en, all

    var id: String { rawValue }

    var label: String {
        switch self {
        case .posting: "The posting's language"
        case .postingAndEnglish: "The posting's language, plus English"
        case .en: "Always English"
        case .all: "English, German and French"
        }
    }
}

/// What the user is looking for. There is one per store.
@Model
final class SearchProfile {
    /// Target roles, fields and keywords.
    var roles: String
    /// Empty = Germany.
    var country: String
    /// Cities and regions, remote preferences.
    var locations: String
    var radiusKm: Int
    var jobTypesRaw: [String]
    /// "onsite", "hybrid", "remote"
    var workModes: [String]
    /// The user's own German level.
    var germanLevel: String
    var germanLimitRaw: String
    /// Hours per week, semester / holiday availability.
    var availability: String
    /// Earliest start.
    var start: String
    var salary: String
    /// Residence / work permit facts that limit the search.
    var workPermit: String
    /// Preferred industries and companies.
    var targets: String
    /// Job sites to search first, one per line.
    var sites: String
    /// Deal-breakers: industries, companies, tasks to skip.
    var avoid: String
    var docLangsRaw: String
    /// Highest AI-detector score accepted for a document, in %.
    var maxAIPercent: Int
    /// Drafts to prepare per search run.
    var perRun: Int
    /// Lowest fit (0–100) worth a draft.
    var minFit: Int
    var notes: String
    /// The user's own rules for their CVs and letters.
    var cvRules: String
    /// Contact lines the letters leave out (the CVs keep them).
    var letterHideContactsRaw: [String]
    /// The user's handwritten signature for letters (a transparent PNG), nil when none.
    @Attribute(.externalStorage) var signature: Data?
    var updatedAt: Date

    init() {
        roles = ""
        country = ""
        locations = ""
        radiusKm = 30
        jobTypesRaw = [JobType.workingStudent.rawValue]
        workModes = ["onsite", "hybrid", "remote"]
        germanLevel = ""
        germanLimitRaw = GermanLimit.b1.rawValue
        availability = ""
        start = ""
        salary = ""
        workPermit = ""
        targets = ""
        sites = ""
        avoid = ""
        docLangsRaw = DocLangs.postingAndEnglish.rawValue
        maxAIPercent = 30
        perRun = 5
        minFit = 60
        notes = ""
        cvRules = ""
        letterHideContactsRaw = []
        updatedAt = .now
    }

    var germanLimit: GermanLimit {
        get { GermanLimit(rawValue: germanLimitRaw) ?? .b1 }
        set { germanLimitRaw = newValue.rawValue }
    }

    var docLangs: DocLangs {
        get { DocLangs(rawValue: docLangsRaw) ?? .postingAndEnglish }
        set { docLangsRaw = newValue.rawValue }
    }

    var letterHideContacts: Set<ContactType> {
        Set(letterHideContactsRaw.compactMap(ContactType.init(rawValue:)))
    }
}
