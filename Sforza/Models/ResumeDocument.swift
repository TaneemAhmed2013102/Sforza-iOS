//
//  ResumeDocument.swift
//  Sforza
//

import Foundation
import SwiftData

/// A CV: the master CV the user keeps up to date, or a copy tailored for one job. It holds a version of its
/// content per language, the template it prints with and that template's style.
@Model
final class ResumeDocument {
    @Attribute(.unique) var id: UUID
    /// The id on the Sforza server ("cv_30126v4c081x") for a CV imported from an account; nil for a local one.
    var remoteID: String?
    /// The CV as the server last had it (JSON). Changes are written over it, so fields the app doesn't edit survive.
    @Attribute(.externalStorage) var remoteJSON: Data?
    /// A fingerprint of what was last synced; a different one means the CV changed here and goes to the server.
    var syncDigest: String?
    /// Kept in the app only, never sent to an account (the sample data).
    var localOnly: Bool = false
    var name: String
    /// "master" or "tailored"
    var kindRaw: String
    /// The CV new applications and letters use by default.
    var isMain: Bool
    /// The master CV a tailored CV was copied from.
    var baseID: UUID?

    var templateRaw: String
    var accentHex: String
    /// base font size in pt
    var fontSize: Double
    var showPhoto: Bool
    var showIcons: Bool
    var centerHeader: Bool
    @Attribute(.externalStorage) var photo: Data?

    var sourceLangRaw: String
    /// The content of every language version, JSON-encoded `[Lang: ResumeContent]`. Kept as one blob because the
    /// sections nest several levels deep; read and write it through `content(for:)` and `setContent(_:for:)`.
    var contentData: Data

    /// The job a tailored CV was made for.
    var jobTitle: String
    var jobCompany: String
    var jobURL: String

    @Relationship(deleteRule: .nullify, inverse: \JobApplication.resume)
    var applications: [JobApplication] = []

    var createdAt: Date
    var updatedAt: Date

    init(
        name: String,
        isMaster: Bool = true,
        isMain: Bool = false,
        template: TemplateID = .signature,
        sourceLang: Lang = .en,
        content: ResumeContent = .blank(.en)
    ) {
        id = UUID()
        self.name = name
        kindRaw = isMaster ? "master" : "tailored"
        self.isMain = isMain
        templateRaw = template.rawValue
        accentHex = template.accentHex
        fontSize = template.fontSize
        showPhoto = true
        showIcons = true
        centerHeader = template.centeredHeader
        sourceLangRaw = sourceLang.rawValue
        contentData = Self.encode([sourceLang: content])
        jobTitle = ""
        jobCompany = ""
        jobURL = ""
        createdAt = .now
        updatedAt = .now
    }

    // MARK: Typed access

    var isMaster: Bool {
        get { kindRaw == "master" }
        set { kindRaw = newValue ? "master" : "tailored" }
    }

    var template: TemplateID {
        get { TemplateID(rawValue: templateRaw) ?? .signature }
        set { templateRaw = newValue.rawValue }
    }

    var sourceLang: Lang {
        get { Lang(rawValue: sourceLangRaw) ?? .en }
        set { sourceLangRaw = newValue.rawValue }
    }

    var contents: [Lang: ResumeContent] {
        (try? JSONDecoder().decode([Lang: ResumeContent].self, from: contentData)) ?? [:]
    }

    /// The languages this CV has, the source language first.
    var langs: [Lang] {
        let have = contents.keys
        let others = Lang.allCases.filter { $0 != sourceLang && have.contains($0) }
        return have.contains(sourceLang) ? [sourceLang] + others : others
    }

    func content(for lang: Lang) -> ResumeContent? {
        contents[lang]
    }

    /// The content of a language, or the source language when it has no version in it.
    func bestContent(for lang: Lang?) -> ResumeContent {
        let all = contents
        if let lang, let content = all[lang] { return content }
        return all[sourceLang] ?? all.values.first ?? .blank(sourceLang)
    }

    func setContent(_ content: ResumeContent, for lang: Lang) {
        var all = contents
        guard all[lang] != content else { return }
        all[lang] = content
        contentData = Self.encode(all)
        updatedAt = .now
    }

    func removeContent(for lang: Lang) {
        var all = contents
        guard all.count > 1 else { return }
        all[lang] = nil
        contentData = Self.encode(all)
        if lang == sourceLang, let next = langs.first(where: { $0 != lang }) {
            sourceLang = next
        }
        updatedAt = .now
    }

    /// Switches template and takes on its colour, size and header alignment.
    func apply(_ template: TemplateID) {
        self.template = template
        accentHex = template.accentHex
        fontSize = template.fontSize
        centerHeader = template.centeredHeader
        updatedAt = .now
    }

    /// A copy of this CV, with everything but its applications.
    func duplicate(name: String, tailored: Bool) -> ResumeDocument {
        let copy = ResumeDocument(name: name, isMaster: !tailored, template: template, sourceLang: sourceLang)
        copy.contentData = contentData
        copy.accentHex = accentHex
        copy.fontSize = fontSize
        copy.showPhoto = showPhoto
        copy.showIcons = showIcons
        copy.centerHeader = centerHeader
        copy.photo = photo
        copy.baseID = tailored ? (isMaster ? id : baseID) : nil
        return copy
    }

    private static func encode(_ value: [Lang: ResumeContent]) -> Data {
        (try? JSONEncoder().encode(value)) ?? Data()
    }
}
