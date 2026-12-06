//
//  CoverLetter.swift
//  Sforza
//

import Foundation
import SwiftData

/// A motivation letter of an application, in one language. The sender's details come from the CV linked to the
/// application.
@Model
final class CoverLetter {
    @Attribute(.unique) var id: UUID
    var langRaw: String
    /// "Application for the Working Student Data Engineering position"
    var subject: String
    /// Address block, one line per row.
    var recipient: String
    /// Salutation, paragraphs (blank line between them) and closing formula; the name is added below.
    var body: String
    /// Printed with the place.
    var date: Date
    /// Writing notes, never printed.
    var notes: String
    /// What is attached, comma- or line-separated.
    var enclosures: String
    /// nil = DIN 5008 for German letters, modern otherwise.
    var layoutRaw: String?

    /// The text as it was when the application was sent; unchanged by later edits.
    var sentSubject: String?
    var sentRecipient: String?
    var sentBody: String?
    var sentAt: Date?

    var application: JobApplication?
    var updatedAt: Date

    init(lang: Lang, subject: String = "", recipient: String = "", body: String? = nil) {
        id = UUID()
        langRaw = lang.rawValue
        self.subject = subject
        self.recipient = recipient
        self.body = body ?? lang.letterStarter
        date = .now
        notes = ""
        enclosures = ""
        updatedAt = .now
    }

    var lang: Lang { Lang(rawValue: langRaw) ?? .en }

    var layout: LetterLayout {
        get { layoutRaw.flatMap(LetterLayout.init(rawValue:)) ?? .defaultFor(lang) }
        set { layoutRaw = newValue.rawValue }
    }

    func markSent(at date: Date) {
        sentSubject = subject
        sentRecipient = recipient
        sentBody = body
        sentAt = date
    }

    var matchesSent: Bool {
        sentAt != nil && subject == sentSubject && recipient == sentRecipient && body == sentBody
    }

    /// Where the letter stands against what was sent.
    enum SentState {
        /// as it was sent
        case sent(Date)
        /// changed after sending
        case edited(Date)
        /// written after sending
        case added
    }

    var sentState: SentState? {
        guard let application, !application.baseStage.isUnsent else { return nil }
        guard let sentAt else { return .added }
        return matchesSent ? .sent(sentAt) : .edited(sentAt)
    }

    /// Brings the sent text back.
    func restoreSent() {
        guard let sentSubject, let sentRecipient, let sentBody else { return }
        subject = sentSubject
        recipient = sentRecipient
        body = sentBody
        updatedAt = .now
        application?.logLetterChange(lang, .restored)
    }

    var paragraphs: [String] {
        body.split(separator: /\n\s*\n/).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    }

    var enclosureLines: [String] {
        enclosures.split(whereSeparator: { $0 == "," || $0 == "\n" }).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    /// "Berlin, 12 October 2026" / "Berlin, le 12 octobre 2026" / "Berlin, 12. Oktober 2026"
    func dateLine(city: String) -> String {
        let formatted = date.formatted(.dateTime.day().month(.wide).year().locale(lang.locale))
        guard !city.isEmpty else { return formatted }
        return lang == .fr ? "\(city), le \(formatted)" : "\(city), \(formatted)"
    }
}
