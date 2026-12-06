//
//  ScholarPage.swift
//  Sforza
//
//  The Scholar CV: a round photo in a navy ring beside a centred header (name in navy capitals, italic headline,
//  centred contact rows), then a narrow column on the left (education, skills, languages, honours) and a wide one on
//  the right (profile, experience, projects), split by a navy rule. Navy ruled capital headings, Times-style serif,
//  italic subtitles.
//

import SwiftUI

struct ScholarPage: View {
    let content: ResumeContent
    let lang: Lang
    let accent: Color
    let fontSize: Double
    let showPhoto: Bool
    let showIcons: Bool
    let photo: Data?

    private let ink = Color(hex: "#111111")
    private let marginX: CGFloat = 40
    private let gutter: CGFloat = 14

    private var sections: [CVSection] {
        content.sections.filter { section in
            section.visible && (section.type == .summary
                ? !section.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                : !section.shownItems.isEmpty)
        }
    }

    /// The left column: what the reader scans; the right: what they read.
    private func isSide(_ type: SectionType) -> Bool {
        switch type {
        case .education, .skills, .languages, .certifications, .custom: true
        case .summary, .experience, .projects: false
        }
    }

    var body: some View {
        let width = 595 - marginX * 2
        let sideWidth = (width - gutter * 2 - 1) * 0.36
        VStack(alignment: .leading, spacing: 14) {
            header
            HStack(alignment: .top, spacing: gutter) {
                VStack(alignment: .leading, spacing: fontSize * 1.1) {
                    ForEach(sections.filter { isSide($0.type) }) { sideSection($0) }
                }
                .frame(width: sideWidth, alignment: .leading)
                Rectangle()
                    .fill(accent)
                    .frame(width: 1)
                VStack(alignment: .leading, spacing: fontSize * 1.1) {
                    ForEach(sections.filter { !isSide($0.type) }) { mainSection($0) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, marginX)
        .padding(.top, 28)
        .padding(.bottom, 32)
        .font(serif(1))
        .foregroundStyle(ink)
        .lineSpacing(0)
        .frame(width: 595, alignment: .topLeading)
        .frame(minHeight: 842, alignment: .top)
        .background(.white)
    }

    // MARK: Header

    private var header: some View {
        HStack(alignment: .center, spacing: 14) {
            if showPhoto, let photo, let image = UIImage(data: photo) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 84, height: 84)
                    .clipShape(.circle)
                    .padding(2.5)
                    .overlay(Circle().stroke(accent, lineWidth: 1.6))
            }
            VStack(spacing: 3) {
                Text(content.personal.name.uppercased())
                    .font(serif(2.45, weight: .bold))
                    .foregroundStyle(accent)
                    .kerning(0.4)
                if !content.personal.headline.isEmpty {
                    Text(content.personal.headline)
                        .font(serif(1.18, weight: .bold).italic())
                        .foregroundStyle(accent)
                }
                FlowLayout(spacing: 12, lineSpacing: 2, alignment: .center) {
                    ForEach(content.personal.contacts.filter { !$0.value.trimmingCharacters(in: .whitespaces).isEmpty }) { contact in
                        HStack(spacing: 4) {
                            if showIcons {
                                Image(systemName: icon(contact.type))
                                    .font(.system(size: fontSize * 0.95))
                                    .foregroundStyle(accent)
                            }
                            Text(contact.value).font(serif(1.05))
                        }
                    }
                }
                .padding(.top, 2)
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
        }
    }

    private func icon(_ type: ContactType) -> String {
        switch type {
        case .location: "mappin"
        case .phone: "phone.fill"
        case .email: "envelope.fill"
        case .linkedin: "person.crop.square.fill"
        case .github: "chevron.left.forwardslash.chevron.right"
        case .website: "globe"
        case .other: "link"
        }
    }

    // MARK: Headings

    private func heading(_ title: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title.uppercased())
                .font(serif(1.32, weight: .bold))
                .kerning(0.9)
                .foregroundStyle(accent)
            Rectangle().fill(accent).frame(height: 1)
        }
        .padding(.bottom, 2)
    }

    // MARK: Left column

    private func sideSection(_ section: CVSection) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            heading(section.title)
            switch section.type {
            case .education:
                ForEach(section.shownItems) { item in
                    VStack(alignment: .leading, spacing: 0) {
                        Text(item.title).font(serif(1.05, weight: .bold))
                        let place = [item.subtitle, item.location].filter { !$0.isEmpty }.joined(separator: " · ")
                        if !place.isEmpty { Text(place).italic() }
                        let dates = item.dateRange(lang)
                        if !dates.isEmpty { Text(dates) }
                        if !item.description.isEmpty { lines(item.description, bullets: false) }
                    }
                    .padding(.bottom, 3)
                }
            case .skills:
                ForEach(section.shownItems) { item in
                    Group {
                        if item.details.isEmpty {
                            Text(item.title).font(serif(1, weight: .bold)).foregroundStyle(accent)
                        } else {
                            Text("\(Text("\(item.title):").font(serif(1, weight: .bold)).foregroundStyle(accent)) \(Text(inlineMarkdown(item.details)))")
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
            case .languages:
                ForEach(section.shownItems) { item in
                    HStack(alignment: .firstTextBaseline) {
                        Text(item.title).font(serif(1, weight: .bold))
                        Spacer(minLength: 4)
                        Text(item.subtitle).italic()
                    }
                }
            default:
                // Honours, awards and certificates as points: "Title (date): what it was for".
                ForEach(section.shownItems) { item in
                    bullet {
                        Text(honour(item)).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    private func honour(_ item: SectionItem) -> AttributedString {
        let when = [item.subtitle.isEmpty || item.subtitle == item.title ? "" : item.subtitle, item.date.isEmpty ? item.dateRange(lang) : item.date]
            .filter { !$0.isEmpty }
            .joined(separator: ", ")
        var head = AttributedString(when.isEmpty ? item.title : "\(item.title) (\(when))")
        head.font = serif(1, weight: .bold)
        let text = item.description
            .split(separator: "\n")
            .map { $0.replacing(/^\s*[-*•]\s*/, with: "") }
            .joined(separator: " ")
        guard !text.isEmpty else { return head }
        return head + AttributedString(": ") + inlineMarkdown(text)
    }

    // MARK: Right column

    private func mainSection(_ section: CVSection) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            heading(section.title)
            if section.type == .summary {
                Text(inlineMarkdown(section.text)).fixedSize(horizontal: false, vertical: true)
            } else {
                ForEach(section.shownItems) { item in
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            Text(item.title).font(serif(1.05, weight: .bold))
                            if !item.url.isEmpty {
                                Image(systemName: "link")
                                    .font(.system(size: fontSize * 0.7, weight: .semibold))
                            }
                            Spacer(minLength: 6)
                            Text(item.dateRange(lang))
                        }
                        let sub = [item.subtitle, item.location].filter { !$0.isEmpty }.joined(separator: " · ")
                        if !sub.isEmpty { Text(sub).italic() }
                        if !item.description.isEmpty { lines(item.description, bullets: true) }
                    }
                    .padding(.bottom, 3)
                }
            }
        }
    }

    // MARK: Text

    /// Description lines; "- " lines become points with a hanging indent.
    private func lines(_ text: String, bullets: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0.5) {
            ForEach(Array(text.split(separator: "\n").enumerated()), id: \.offset) { _, raw in
                let line = String(raw)
                if let point = line.firstMatch(of: /^\s*[-*•]\s+(.*)$/) {
                    bullet { Text(inlineMarkdown(String(point.1))).fixedSize(horizontal: false, vertical: true) }
                } else {
                    Text(inlineMarkdown(line)).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func bullet<Body: View>(@ViewBuilder _ body: () -> Body) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Text("•").font(serif(0.9))
            body()
        }
        .padding(.leading, 4)
    }

    /// Times-style serif, sized from the CV's base size.
    private func serif(_ scale: Double, weight: Font.Weight = .regular) -> Font {
        .custom("Times New Roman", size: fontSize * scale).weight(weight)
    }
}

#Preview {
    ScrollView {
        ScholarPage(content: Sample.master, lang: .en, accent: Color(hex: TemplateID.scholar.accentHex), fontSize: 9,
                    showPhoto: true, showIcons: true, photo: nil)
    }
}
