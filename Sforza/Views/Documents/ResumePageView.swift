//
//  ResumePageView.swift
//  Sforza
//
//  A CV drawn on an A4 page (595 × 842 pt), in the look of its template.
//

import SwiftData
import SwiftUI

struct ResumePageView: View {
    let content: ResumeContent
    let lang: Lang
    let template: TemplateID
    let accent: Color
    let fontSize: Double
    let showPhoto: Bool
    let showIcons: Bool
    let centerHeader: Bool
    let photo: Data?

    init(resume: ResumeDocument, lang: Lang, content: ResumeContent? = nil) {
        self.content = content ?? resume.bestContent(for: lang)
        self.lang = lang
        template = resume.template
        accent = Color(hex: resume.accentHex)
        fontSize = resume.fontSize
        showPhoto = resume.showPhoto
        showIcons = resume.showIcons
        centerHeader = resume.centerHeader
        photo = resume.photo
    }

    private let ink = Color(hex: "#1f1f1f")
    private let margin: CGFloat = 36
    private var sections: [CVSection] { content.sections.filter { $0.visible && !isEmpty($0) } }

    var body: some View {
        if template == .scholar {
            ScholarPage(content: content, lang: lang, accent: accent, fontSize: fontSize, showPhoto: showPhoto,
                        showIcons: showIcons, photo: photo)
                .environment(\.colorScheme, .light)
        } else {
            standardPage
        }
    }

    /// Every other template.
    private var standardPage: some View {
        Group {
            switch template.layout {
            case .mixed: mixedLayout
            case .sidebar: sidebarLayout
            case .single: singleLayout
            }
        }
        .font(font(1))
        .foregroundStyle(ink)
        .lineSpacing(fontSize * 0.18)
        .frame(width: 595, alignment: .top)
        .frame(minHeight: 842, alignment: .top)
        .background(template.pageColor)
        .environment(\.colorScheme, .light)
    }

    // MARK: Layouts

    private var singleLayout: some View {
        VStack(alignment: .leading, spacing: fontSize * 1.5) {
            header
            ForEach(sections) { sectionView($0) }
        }
        .padding(.horizontal, margin)
        .padding(.vertical, margin * 0.8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .leading) {
            if template == .leaves {
                Rectangle().fill(accent.opacity(0.85)).frame(width: 10)
            }
        }
    }

    private var mixedLayout: some View {
        VStack(alignment: .leading, spacing: fontSize * 1.5) {
            header
            ForEach(sections.filter { $0.type == .summary }) { sectionView($0) }
            HStack(alignment: .top, spacing: 20) {
                VStack(alignment: .leading, spacing: fontSize * 1.5) {
                    ForEach(sections.filter { template.placement(of: $0.type) == .main }) { sectionView($0) }
                }
                .frame(width: (595 - margin * 2 - 20) * 0.55, alignment: .leading)
                VStack(alignment: .leading, spacing: fontSize * 1.5) {
                    ForEach(sections.filter { template.placement(of: $0.type) == .side }) { sectionView($0) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            ForEach(sections.filter { template.placement(of: $0.type) == .full && $0.type != .summary }) { sectionView($0) }
        }
        .padding(.horizontal, margin)
        .padding(.vertical, margin * 0.8)
    }

    private var sidebarLayout: some View {
        let tinted = template == .atlantic
        return HStack(alignment: .top, spacing: 0) {
            VStack(alignment: .leading, spacing: fontSize * 1.5) {
                if showPhoto, photo != nil {
                    photoView(size: 96).frame(maxWidth: .infinity)
                }
                if tinted {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(content.personal.name).font(font(2.1, weight: .bold))
                        if !content.personal.headline.isEmpty {
                            Text(content.personal.headline).font(font(1.05))
                        }
                    }
                }
                VStack(alignment: .leading, spacing: 5) {
                    ForEach(shownContacts) { contactLabel($0, onTint: tinted) }
                }
                ForEach(sections.filter { template.placement(of: $0.type) == .side }) { sectionView($0, onTint: tinted) }
            }
            .padding(20)
            .frame(width: 190, alignment: .leading)
            .frame(maxHeight: .infinity, alignment: .top)
            .foregroundStyle(tinted ? .white : ink)
            .background(tinted ? accent : accent.opacity(0.06))
            .overlay(alignment: .trailing) {
                if !tinted { Rectangle().fill(accent.opacity(0.4)).frame(width: 0.8) }
            }

            VStack(alignment: .leading, spacing: fontSize * 1.5) {
                if !tinted {
                    VStack(spacing: 4) {
                        Text(content.personal.name).font(font(2.2, weight: .bold)).foregroundStyle(accent)
                        if !content.personal.headline.isEmpty {
                            Text(content.personal.headline).font(font(1.1)).foregroundStyle(.secondary)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .multilineTextAlignment(.center)
                }
                ForEach(sections.filter { template.placement(of: $0.type) != .side }) { sectionView($0) }
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(minHeight: 842, alignment: .top)
    }

    // MARK: Header

    private var header: some View {
        let banded = template == .mercury
        let ruled = template == .signature || template == .steady
        return HStack(alignment: .center, spacing: 16) {
            if showPhoto, !centerHeader, photo != nil, template != .classic {
                photoView(size: 78)
            }
            VStack(alignment: centerHeader ? .center : .leading, spacing: 4) {
                if showPhoto, centerHeader, photo != nil {
                    photoView(size: 70)
                }
                Text(content.personal.name)
                    .font(font(template == .latex ? 2.6 : 2.4, weight: .bold))
                    .foregroundStyle(template == .signature ? accent : ink)
                if !content.personal.headline.isEmpty {
                    Text(content.personal.headline)
                        .font(font(1.15))
                        .foregroundStyle(template == .signature ? ink : .secondary)
                }
                if template == .classic {
                    VStack(alignment: .leading, spacing: 2) {
                        ForEach(shownContacts) { contactLabel($0, onTint: false) }
                    }
                    .padding(.top, 2)
                } else {
                    FlowLayout(spacing: 12, lineSpacing: 3, alignment: centerHeader ? .center : .leading) {
                        ForEach(shownContacts) { contactLabel($0, onTint: false) }
                    }
                    .padding(.top, 2)
                }
            }
            .frame(maxWidth: .infinity, alignment: centerHeader ? .center : .leading)
            .multilineTextAlignment(centerHeader ? .center : .leading)
            if showPhoto, photo != nil, template == .classic {
                photoView(size: 84)
            }
        }
        .padding(banded ? 14 : 0)
        .background(banded ? Color(hex: "#eef0f3") : .clear)
        .padding(.bottom, ruled ? 8 : 0)
        .overlay(alignment: .bottom) {
            if ruled { Rectangle().fill(accent).frame(height: 1.5) }
        }
    }

    private var shownContacts: [Contact] {
        content.personal.contacts.filter { !$0.value.trimmingCharacters(in: .whitespaces).isEmpty }
    }

    private func contactLabel(_ contact: Contact, onTint: Bool) -> some View {
        HStack(spacing: 4) {
            if showIcons {
                Image(systemName: contact.type.symbol)
                    .font(.system(size: fontSize * 0.85))
                    .foregroundStyle(onTint ? .white : accent)
            }
            Text(contact.value).font(font(0.95))
        }
    }

    @ViewBuilder
    private func photoView(size: CGFloat) -> some View {
        if let photo, let image = UIImage(data: photo) {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .frame(width: size, height: size)
                .clipShape(template == .signature || template == .steady ? AnyShape(.rect(cornerRadius: 8)) : AnyShape(.circle))
        }
    }

    // MARK: Sections

    private func isEmpty(_ section: CVSection) -> Bool {
        section.type == .summary ? section.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty : section.shownItems.isEmpty
    }

    private func sectionView(_ section: CVSection, onTint: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: fontSize * 0.8) {
            // Signature prints its profile without a heading.
            if section.type != .summary || template != .signature {
                heading(section.title, onTint: onTint)
            }
            switch section.type {
            case .summary:
                Text(inlineMarkdown(section.text)).fixedSize(horizontal: false, vertical: true)
            case .skills:
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(section.shownItems) { skillRow($0, onTint: onTint) }
                }
            case .languages:
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(section.shownItems) { languageRow($0, onTint: onTint) }
                }
            case .certifications:
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(section.shownItems) { item in
                        HStack(alignment: .firstTextBaseline) {
                            Text(inlineMarkdown("**\(item.title)**\(item.subtitle.isEmpty ? "" : " · \(item.subtitle)")"))
                            Spacer(minLength: 4)
                            if !item.date.isEmpty {
                                Text(item.date).foregroundStyle(onTint ? .white.opacity(0.8) : .secondary)
                            }
                        }
                    }
                }
            default:
                VStack(alignment: .leading, spacing: fontSize * 0.9) {
                    ForEach(section.shownItems) { entry($0, onTint: onTint) }
                }
            }
        }
    }

    @ViewBuilder
    private func heading(_ title: String, onTint: Bool) -> some View {
        let color: Color = onTint ? .white : accent
        switch template.headingStyle {
        case .ruled:
            VStack(alignment: .leading, spacing: 3) {
                Text(title.uppercased()).font(font(1.15, weight: .bold)).kerning(0.8).foregroundStyle(onTint ? .white : ink)
                Rectangle().fill(onTint ? .white : ink).frame(height: 0.7)
            }
        case .smallCaps:
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(font(1.3).smallCaps())
                Rectangle().fill(ink).frame(height: 0.6)
            }
        case .banded:
            Text(title.uppercased())
                .font(font(1.05, weight: .semibold))
                .kerning(1)
                .foregroundStyle(color)
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .frame(maxWidth: .infinity, alignment: template == .mercury ? .center : .leading)
                .background(color.opacity(0.1))
        case .accent:
            VStack(alignment: .leading, spacing: 3) {
                Text(title.uppercased()).font(font(1.2, weight: .bold)).kerning(0.6).foregroundStyle(color)
                Rectangle().fill(color.opacity(0.5)).frame(height: 0.8)
            }
        }
    }

    private func entry(_ item: SectionItem, onTint: Bool) -> some View {
        let dates = item.dateRange(lang)
        let sub = [item.subtitle, item.location].filter { !$0.isEmpty }.joined(separator: " · ")
        let accentSub = template == .signature || template == .atlantic || template == .steady
        return VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline) {
                Text(item.title).font(font(1.08, weight: .bold))
                Spacer(minLength: 6)
                if !dates.isEmpty {
                    Text(dates).font(font(0.92)).foregroundStyle(onTint ? .white.opacity(0.8) : .secondary)
                }
            }
            if !sub.isEmpty {
                Text(sub)
                    .font(font(1, weight: .semibold))
                    .italic(template.isSerif)
                    .foregroundStyle(onTint ? .white : (accentSub ? accent : ink))
            }
            if !item.description.isEmpty {
                description(item.description, onTint: onTint)
            }
        }
    }

    /// Markdown lines; "- " lines are bullets.
    private func description(_ text: String, onTint: Bool) -> some View {
        VStack(alignment: .leading, spacing: 1.5) {
            ForEach(Array(text.split(separator: "\n").enumerated()), id: \.offset) { _, rawLine in
                let line = String(rawLine)
                if let bullet = line.firstMatch(of: /^\s*[-*•]\s+(.*)$/) {
                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        Text("•").foregroundStyle(onTint ? .white : accent)
                        Text(inlineMarkdown(String(bullet.1))).fixedSize(horizontal: false, vertical: true)
                    }
                } else {
                    Text(inlineMarkdown(line)).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func skillRow(_ item: SectionItem, onTint: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(inlineMarkdown(item.details.isEmpty ? item.title : "**\(item.title):** \(item.details)"))
                .fixedSize(horizontal: false, vertical: true)
            if item.level > 0 {
                Spacer(minLength: 4)
                dots(item.level, onTint: onTint)
            }
        }
    }

    private func languageRow(_ item: SectionItem, onTint: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(inlineMarkdown("**\(item.title)**\(item.subtitle.isEmpty ? "" : ": \(item.subtitle)")"))
            if item.level > 0 {
                Spacer(minLength: 4)
                dots(item.level, onTint: onTint)
            }
        }
    }

    private func dots(_ level: Int, onTint: Bool) -> some View {
        HStack(spacing: 2.5) {
            ForEach(1...5, id: \.self) { index in
                Circle()
                    .fill(index <= level ? (onTint ? .white : accent) : (onTint ? .white.opacity(0.3) : accent.opacity(0.2)))
                    .frame(width: fontSize * 0.6, height: fontSize * 0.6)
            }
        }
    }

    private func font(_ scale: Double, weight: Font.Weight = .regular) -> Font {
        .system(size: fontSize * scale, weight: weight, design: template.isSerif ? .serif : .default)
    }
}

/// A page scaled down to fit the width it is given, with a paper shadow.
struct PagePreview<Page: View>: View {
    @ViewBuilder var page: Page
    @State private var pageHeight: CGFloat = 842

    var body: some View {
        GeometryReader { proxy in
            let scale = min(1, (proxy.size.width - 24) / 595)
            ScrollView {
                page
                    .fixedSize(horizontal: false, vertical: true)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { pageHeight = $0 }
                    .compositingGroup()
                    .shadow(color: .black.opacity(0.15), radius: 8, y: 2)
                    .scaleEffect(scale, anchor: .top)
                    // The scaled page keeps its full size for layout; give it the size it is drawn at.
                    .frame(width: 595 * scale, height: pageHeight * scale, alignment: .top)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
            }
            .background { ThemeBackdrop() }
        }
    }
}

#Preview {
    let container = Store.preview()
    let cv = ResumeDocument(name: "Preview", content: Sample.master)
    container.mainContext.insert(cv)
    return PagePreview { ResumePageView(resume: cv, lang: .en) }
        .previewEnvironment()
        .modelContainer(container)
}
