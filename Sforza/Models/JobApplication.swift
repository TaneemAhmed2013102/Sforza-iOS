//
//  JobApplication.swift
//  Sforza
//

import Foundation
import SwiftData

/// A job application tracked on the board.
@Model
final class JobApplication {
    @Attribute(.unique) var id: UUID
    /// The id on the Sforza server for a card imported from an account; nil for a local one.
    var remoteID: String?
    /// The card as the server last had it (JSON), kept for fields the app doesn't edit.
    @Attribute(.externalStorage) var remoteJSON: Data?
    /// A fingerprint of what was last synced; a different one means the card changed here.
    var syncDigest: String?
    /// Kept in the app only, never sent to an account (the sample data).
    var localOnly: Bool = false
    /// The key of the board column the card is in ("saved", "applied", "col_draft_1a2b3c4d"…).
    var stage: String
    /// Position inside its column, ascending.
    var order: Double

    var title: String
    var company: String
    @Attribute(.externalStorage) var logo: Data?
    /// The posting.
    var url: String
    /// Direct application link, when it differs from the posting.
    var applyURL: String
    var location: String
    var salary: String
    var department: String
    /// "Working student · 20 h/week", "Full-time"…
    var employment: String
    /// "On-site", "Hybrid", "Remote"
    var workMode: String
    /// German the posting asks for: "C1", "fluent", "not required"…
    var german: String
    /// Where the job was found or the application was sent: "LinkedIn", "Indeed"…
    var source: String

    /// The CV sent, or to send, and its language version.
    var resume: ResumeDocument?
    var langRaw: String?

    var appliedOn: Date?
    var postedOn: Date?
    var deadline: Date?
    /// e.g. "Call with HR"
    var nextStep: String
    var nextDate: Date?

    /// Recruiter or hiring manager.
    var contact: String
    var contactEmail: String
    var notes: String
    var jobDescription: String

    /// How well the job fits the profile (0–100), the user's own estimate.
    var fitScore: Int?
    var fitSummary: String

    var formAnswers: [FormAnswer]
    var aiChecks: [AICheck]
    /// Stage changes, oldest first.
    var history: [StageEvent]
    /// Changes to the letters after the card was sent, oldest first.
    var letterLog: [LetterLogEntry]

    /// Motivation letters, one per language.
    @Relationship(deleteRule: .cascade, inverse: \CoverLetter.application)
    var letters: [CoverLetter] = []

    /// What the user changed of the letters' look; nil follows the linked CV.
    var letterAccentHex: String?
    var letterFontSize: Double?
    var letterShowLogo: Bool

    var createdAt: Date
    var updatedAt: Date

    init(title: String = "", company: String = "", stage: String = BuiltinStage.saved.rawValue, order: Double = 0) {
        id = UUID()
        self.stage = stage
        self.order = order
        self.title = title
        self.company = company
        url = ""
        applyURL = ""
        location = ""
        salary = ""
        department = ""
        employment = ""
        workMode = ""
        german = ""
        source = ""
        nextStep = ""
        contact = ""
        contactEmail = ""
        notes = ""
        jobDescription = ""
        fitSummary = ""
        formAnswers = []
        aiChecks = []
        history = [StageEvent(stage: stage, at: .now)]
        letterLog = []
        letterShowLogo = true
        createdAt = .now
        updatedAt = .now
    }

    var baseStage: BuiltinStage { BuiltinStage.base(ofKey: stage) }

    var lang: Lang? {
        get { langRaw.flatMap(Lang.init(rawValue:)) }
        set { langRaw = newValue?.rawValue }
    }

    func letter(for lang: Lang) -> CoverLetter? {
        letters.first { $0.lang == lang }
    }

    /// The letters in English, French, German order.
    var sortedLetters: [CoverLetter] {
        letters.sorted { (Lang.allCases.firstIndex(of: $0.lang) ?? 0) < (Lang.allCases.firstIndex(of: $1.lang) ?? 0) }
    }

    /// The latest detector result of each document and language.
    var latestAIChecks: [AICheck] {
        var latest: [String: AICheck] = [:]
        for check in aiChecks.sorted(by: { $0.at < $1.at }) {
            latest["\(check.doc)-\(check.lang.rawValue)"] = check
        }
        return latest.values.sorted { $0.at > $1.at }
    }

    // MARK: Moving between columns

    /// Moves the card to a column. The first time it reaches a sent stage it gets its applied date and its letters
    /// are kept as they were sent.
    func move(to key: String, order newOrder: Double) {
        order = newOrder
        guard key != stage else { return }
        let wasUnsent = baseStage.isUnsent
        stage = key
        history.append(StageEvent(stage: key, at: .now))
        let base = baseStage
        if base.isSent, appliedOn == nil {
            appliedOn = .now
        }
        if wasUnsent, !base.isUnsent {
            for letter in letters where letter.sentAt == nil {
                letter.markSent(at: appliedOn ?? .now)
            }
        }
        updatedAt = .now
    }

    /// Notes a change to a letter once the card has been sent.
    func logLetterChange(_ lang: Lang, _ what: LetterLogEntry.What) {
        guard !baseStage.isUnsent else { return }
        letterLog.append(LetterLogEntry(lang: lang, at: .now, what: what))
        if letterLog.count > 100 { letterLog.removeFirst(letterLog.count - 100) }
    }
}
