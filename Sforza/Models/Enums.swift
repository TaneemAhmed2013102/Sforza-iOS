//
//  Enums.swift
//  Sforza
//
//  Fixed vocabularies shared by the data model: languages, board stages, contact types,
//  CV section types, CV templates and letter layouts.
//

import SwiftUI

// MARK: - Languages

/// The languages a CV or letter can be written in.
nonisolated enum Lang: String, Codable, CaseIterable, Identifiable, Sendable {
    case en, fr, de

    var id: String { rawValue }
    var short: String { rawValue.uppercased() }

    var name: String {
        switch self {
        case .en: "English"
        case .fr: "Français"
        case .de: "Deutsch"
        }
    }

    /// The language's name in English, for prompts.
    var englishName: String {
        switch self {
        case .en: "English"
        case .fr: "French"
        case .de: "German"
        }
    }

    var flag: String {
        switch self {
        case .en: "🇬🇧"
        case .fr: "🇫🇷"
        case .de: "🇩🇪"
        }
    }

    var locale: Locale {
        switch self {
        case .en: Locale(identifier: "en_GB")
        case .fr: Locale(identifier: "fr_FR")
        case .de: Locale(identifier: "de_DE")
        }
    }

    /// "Present" in a date range of a current role.
    var present: String {
        switch self {
        case .en: "Present"
        case .fr: "Aujourd’hui"
        case .de: "heute"
        }
    }

    var enclosuresLabel: String {
        switch self {
        case .en: "Enclosures"
        case .fr: "Pièces jointes"
        case .de: "Anlagen"
        }
    }

    /// Salutation and closing used when a letter is started by hand.
    var letterStarter: String {
        switch self {
        case .en: "Dear Sir or Madam,\n\n\n\nKind regards,"
        case .fr: "Madame, Monsieur,\n\n\n\nJe vous prie d’agréer, Madame, Monsieur, l’expression de mes salutations distinguées."
        case .de: "Sehr geehrte Damen und Herren,\n\n\n\nMit freundlichen Grüßen"
        }
    }
}

// MARK: - Board stages

/// The six built-in stages of the board. Columns the user adds follow one of them and share its meaning.
nonisolated enum BuiltinStage: String, Codable, CaseIterable, Identifiable, Sendable {
    case saved, draft, applied, interview, offer, rejected

    var id: String { rawValue }

    var label: String {
        switch self {
        case .saved: "Saved"
        case .draft: "Draft"
        case .applied: "Applied"
        case .interview: "Interview"
        case .offer: "Offer"
        case .rejected: "Rejected"
        }
    }

    var color: Color {
        switch self {
        case .saved: .gray
        case .draft: .purple
        case .applied: .blue
        case .interview: .orange
        case .offer: .green
        case .rejected: .red
        }
    }

    /// Before the application is sent.
    var isUnsent: Bool { self == .saved || self == .draft }

    /// The application counts as sent and gets an "applied on" date.
    var isSent: Bool { self == .applied || self == .interview || self == .offer }

    /// The built-in stage a column key stands for: "applied", or "col_applied_<random>" for a column added after it.
    static func base(ofKey key: String) -> BuiltinStage {
        if let stage = BuiltinStage(rawValue: key) { return stage }
        let parts = key.split(separator: "_")
        if parts.count >= 2, parts[0] == "col", let stage = BuiltinStage(rawValue: String(parts[1])) {
            return stage
        }
        return .saved
    }

    /// A key for a new column that follows this stage.
    func newColumnKey() -> String {
        "col_\(rawValue)_\(UUID().uuidString.prefix(8).lowercased())"
    }
}

// MARK: - Contacts

nonisolated enum ContactType: String, Codable, CaseIterable, Identifiable, Sendable {
    case email, phone, location, website, linkedin, github, other

    var id: String { rawValue }

    var label: String {
        switch self {
        case .email: "E-mail"
        case .phone: "Phone"
        case .location: "Location"
        case .website: "Website"
        case .linkedin: "LinkedIn"
        case .github: "GitHub"
        case .other: "Other"
        }
    }

    var symbol: String {
        switch self {
        case .email: "envelope.fill"
        case .phone: "phone.fill"
        case .location: "mappin.and.ellipse"
        case .website: "globe"
        case .linkedin: "person.crop.square.fill"
        case .github: "chevron.left.forwardslash.chevron.right"
        case .other: "link"
        }
    }
}

// MARK: - CV sections

nonisolated enum SectionType: String, Codable, CaseIterable, Identifiable, Sendable {
    case summary, experience, projects, education, skills, certifications, languages, custom

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .summary: "text.alignleft"
        case .experience: "briefcase"
        case .projects: "hammer"
        case .education: "graduationcap"
        case .skills: "wrench.and.screwdriver"
        case .certifications: "rosette"
        case .languages: "character.bubble"
        case .custom: "star"
        }
    }

    /// The heading a new section gets in each language.
    func defaultTitle(_ lang: Lang) -> String {
        switch (lang, self) {
        case (.en, .summary): "Profile"
        case (.en, .experience): "Professional Experience"
        case (.en, .projects): "Projects"
        case (.en, .education): "Education"
        case (.en, .skills): "Technical Skills"
        case (.en, .certifications): "Certifications"
        case (.en, .languages): "Languages"
        case (.en, .custom): "Awards"
        case (.fr, .summary): "Profil"
        case (.fr, .experience): "Expérience professionnelle"
        case (.fr, .projects): "Projets"
        case (.fr, .education): "Formation"
        case (.fr, .skills): "Compétences techniques"
        case (.fr, .certifications): "Certifications"
        case (.fr, .languages): "Langues"
        case (.fr, .custom): "Distinctions"
        case (.de, .summary): "Profil"
        case (.de, .experience): "Berufserfahrung"
        case (.de, .projects): "Projekte"
        case (.de, .education): "Ausbildung"
        case (.de, .skills): "Technische Kenntnisse"
        case (.de, .certifications): "Zertifikate"
        case (.de, .languages): "Sprachen"
        case (.de, .custom): "Auszeichnungen"
        }
    }
}

/// Where a section sits on the page: main column, side column or full width.
nonisolated enum Placement: Sendable {
    case main, side, full
}

// MARK: - CV templates

nonisolated enum TemplateLayout: Sendable {
    /// Full-width header and summary, then two columns.
    case mixed
    /// A tinted side column with the contacts beside the main column.
    case sidebar
    /// One column.
    case single
}

nonisolated enum HeadingStyle: Sendable {
    case ruled, banded, accent, smallCaps
}

nonisolated enum TemplateID: String, Codable, CaseIterable, Identifiable, Sendable {
    case signature, atlantic, mercury, steady, serif, leaves, executive, latex, scholar, classic

    var id: String { rawValue }

    var name: String {
        switch self {
        case .signature: "Signature"
        case .atlantic: "Atlantic Blue"
        case .mercury: "Mercury Flow"
        case .steady: "Steady Form"
        case .serif: "Classic Serif"
        case .leaves: "Leaves"
        case .executive: "Executive"
        case .latex: "LaTeX Classic"
        case .scholar: "Scholar"
        case .classic: "Classic"
        }
    }

    var summary: String {
        switch self {
        case .signature: "Teal two-column layout: the original master CV design."
        case .atlantic: "Dark navy sidebar with photo, contact and profile."
        case .mercury: "Soft grey header, centred headings, dates in a side rail."
        case .steady: "Clean sans-serif with banded headings and dates on the right."
        case .serif: "Centred serif header with ruled uppercase headings."
        case .leaves: "Botanical side strip with a friendly modern sans."
        case .executive: "Traditional serif with a date rail and rated skills."
        case .latex: "The classic LaTeX résumé: small-caps ruled headings, two-row entries."
        case .scholar: "Navy serif with a round photo, a centred header and a ruled side column."
        case .classic: "Times-style serif: stacked contacts, round photo, bold ruled headings."
        }
    }

    var layout: TemplateLayout {
        switch self {
        case .signature: .mixed
        case .atlantic, .scholar: .sidebar
        default: .single
        }
    }

    var accentHex: String {
        switch self {
        case .signature: "#348aa7"
        case .atlantic: "#1e3a52"
        case .mercury: "#3f4a5a"
        case .steady: "#2f7d4f"
        case .serif: "#1b1b1b"
        case .leaves: "#23422f"
        case .executive: "#1f1f1f"
        case .latex, .classic: "#000000"
        case .scholar: "#1f4e79"
        }
    }

    var fontSize: Double {
        switch self {
        case .atlantic, .scholar: 9
        case .mercury, .leaves: 8.5
        case .executive, .classic: 10
        case .latex: 11
        default: 9.5
        }
    }

    var isSerif: Bool {
        switch self {
        case .mercury, .serif, .executive, .latex, .scholar, .classic: true
        default: false
        }
    }

    var centeredHeader: Bool {
        switch self {
        case .mercury, .serif, .latex, .scholar: true
        default: false
        }
    }

    var headingStyle: HeadingStyle {
        switch self {
        case .steady, .mercury: .banded
        case .latex: .smallCaps
        case .serif, .classic, .executive, .scholar: .ruled
        default: .accent
        }
    }

    var pageColor: Color {
        self == .signature ? Color(hex: "#fffcf9") : .white
    }

    /// Where each section type goes in this template's layout.
    func placement(of type: SectionType) -> Placement {
        switch layout {
        case .single:
            return .full
        case .mixed:
            switch type {
            case .summary, .skills, .certifications: return .full
            case .experience: return .main
            case .projects, .education, .languages, .custom: return .side
            }
        case .sidebar:
            switch type {
            case .summary, .languages, .certifications, .custom: return .side
            case .experience, .projects, .education, .skills: return .main
            }
        }
    }
}

/// Accent colours offered next to the colour picker.
let accentPresets = ["#000000", "#348aa7", "#1e3a52", "#2f7d4f", "#7c3aed", "#b45309", "#be123c", "#0f766e", "#374151", "#1b1b1b"]

// MARK: - Letter layouts

nonisolated enum LetterLayout: String, Codable, CaseIterable, Identifiable, Sendable {
    case din5008, modern, classic, banner, sidebar, signed

    var id: String { rawValue }

    var label: String {
        switch self {
        case .din5008: "DIN 5008"
        case .modern: "Modern"
        case .classic: "Classic"
        case .banner: "Banner"
        case .sidebar: "Sidebar"
        case .signed: "Logo & signature"
        }
    }

    var summary: String {
        switch self {
        case .din5008: "The German business-letter standard, with the address where a window envelope shows it."
        case .modern: "Name and contacts as a header over a coloured rule, like the CV."
        case .classic: "Centred name and contacts between thin rules, quiet and formal."
        case .banner: "Name and role on a full-width band in the accent colour."
        case .sidebar: "Name, contacts and date in a tinted column beside the letter."
        case .signed: "The company's logo beside the date, justified text and your contacts along the foot."
        }
    }

    /// German letters follow DIN 5008 unless chosen otherwise; English and French ones use the modern layout.
    static func defaultFor(_ lang: Lang) -> LetterLayout {
        lang == .de ? .din5008 : .modern
    }
}
