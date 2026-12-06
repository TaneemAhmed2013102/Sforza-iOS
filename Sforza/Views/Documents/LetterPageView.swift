//
//  LetterPageView.swift
//  Sforza
//
//  A cover letter drawn on an A4 page, in one of the six letter designs. The sender's name and contacts come from
//  the CV linked to the application; colour and size follow that CV unless the card sets its own.
//

import SwiftData
import SwiftUI

struct LetterPageView: View {
    let letter: CoverLetter
    let personal: Personal
    let accent: Color
    let fontSize: Double
    let serif: Bool
    let logo: Data?
    let showLogo: Bool
    /// The user's handwritten signature, printed by the Logo & signature design.
    let signature: Data?

    init(letter: CoverLetter, fallbackCV: ResumeDocument? = nil, hiddenContacts: Set<ContactType> = [], signature: Data? = nil) {
        self.signature = signature
        self.letter = letter
        let application = letter.application
        let cv = application?.resume ?? fallbackCV
        var personal = cv?.bestContent(for: letter.lang).personal ?? Personal()
        personal.contacts.removeAll { hiddenContacts.contains($0.type) || $0.value.trimmingCharacters(in: .whitespaces).isEmpty }
        self.personal = personal
        accent = Color(hex: application?.letterAccentHex ?? cv?.accentHex ?? "#348aa7")
        // Letters print a little larger than CVs.
        fontSize = application?.letterFontSize ?? max(10.5, (cv?.fontSize ?? 9.5) + 1.5)
        serif = cv?.template.isSerif ?? false
        logo = application?.logo
        showLogo = application?.letterShowLogo ?? true
    }

    private let ink = Color(hex: "#1f1f1f")

    var body: some View {
        Group {
            switch letter.layout {
            case .din5008: din5008
            case .modern: modern
            case .classic: classic
            case .banner: banner
            case .sidebar: sidebar
            case .signed: signed
            }
        }
        .font(font(1))
        .foregroundStyle(ink)
        .lineSpacing(fontSize * 0.3)
        .frame(width: 595, alignment: .top)
        .frame(minHeight: 842, alignment: .top)
        .background(.white)
        .environment(\.colorScheme, .light)
    }

    // MARK: Designs

    private var modern: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Text(personal.name).font(font(2, weight: .bold)).foregroundStyle(accent)
                if !personal.headline.isEmpty { Text(personal.headline).foregroundStyle(.secondary) }
                contactsFlow(alignment: .leading)
            }
            .padding(.bottom, 10)
            Rectangle().fill(accent).frame(height: 1.5)
            recipientBlock.padding(.top, 28)
            Text(letter.dateLine(city: personal.city))
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.top, 18)
            letterBody.padding(.top, 22)
        }
        .padding(.horizontal, 56)
        .padding(.vertical, 44)
    }

    private var classic: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(spacing: 6) {
                Rectangle().fill(ink).frame(height: 0.6)
                Text(personal.name.uppercased()).font(font(1.8, weight: .semibold)).kerning(2)
                contactsFlow(alignment: .center)
                Rectangle().fill(ink).frame(height: 0.6)
            }
            .frame(maxWidth: .infinity)
            recipientBlock.padding(.top, 30)
            Text(letter.dateLine(city: personal.city))
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.top, 18)
            letterBody.padding(.top, 22)
        }
        .padding(.horizontal, 60)
        .padding(.vertical, 46)
    }

    private var banner: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                Text(personal.name).font(font(2.2, weight: .bold))
                if !personal.headline.isEmpty { Text(personal.headline).font(font(1.1)) }
                contactsFlow(alignment: .leading, onTint: true)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 56)
            .padding(.vertical, 26)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(accent)
            VStack(alignment: .leading, spacing: 0) {
                recipientBlock
                Text(letter.dateLine(city: personal.city))
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.top, 18)
                letterBody.padding(.top, 22)
            }
            .padding(.horizontal, 56)
            .padding(.vertical, 30)
        }
    }

    private var sidebar: some View {
        HStack(alignment: .top, spacing: 0) {
            VStack(alignment: .leading, spacing: 10) {
                Text(personal.name).font(font(1.6, weight: .bold)).foregroundStyle(accent)
                if !personal.headline.isEmpty { Text(personal.headline).font(font(0.9)).foregroundStyle(.secondary) }
                VStack(alignment: .leading, spacing: 5) {
                    ForEach(personal.contacts) { contact in
                        Label {
                            Text(contact.value).font(font(0.85))
                        } icon: {
                            Image(systemName: contact.type.symbol).font(.system(size: fontSize * 0.75)).foregroundStyle(accent)
                        }
                    }
                }
                .padding(.top, 6)
                Text(letter.dateLine(city: personal.city)).font(font(0.85)).padding(.top, 10)
            }
            .padding(22)
            .frame(width: 170, alignment: .leading)
            .frame(maxHeight: .infinity, alignment: .top)
            .background(accent.opacity(0.08))
            VStack(alignment: .leading, spacing: 0) {
                recipientBlock
                letterBody.padding(.top, 26)
            }
            .padding(.horizontal, 32)
            .padding(.vertical, 44)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(minHeight: 842, alignment: .top)
    }

    /// DIN 5008 form B: the return address line and the address in the window-envelope field, date on the right,
    /// fold marks on the left edge.
    private var din5008: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .trailing, spacing: 2) {
                Text(personal.name).font(font(1.3, weight: .semibold))
                ForEach(personal.contacts) { Text($0.value).font(font(0.9)) }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
            .frame(height: 100, alignment: .top)

            VStack(alignment: .leading, spacing: 6) {
                Text(([personal.name] + personal.contacts.filter { $0.type == .location }.map(\.value)).joined(separator: " · "))
                    .font(font(0.7))
                    .underline()
                Text(letter.recipient).fixedSize(horizontal: false, vertical: true)
            }
            .frame(width: 241, height: 128, alignment: .topLeading)

            Text(letter.dateLine(city: personal.city))
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.top, 12)
            letterBody.padding(.top, 24)
        }
        .padding(.leading, 71)
        .padding(.trailing, 57)
        .padding(.top, 45)
        .padding(.bottom, 40)
        .overlay(alignment: .topLeading) {
            // Fold marks at 105 mm and 210 mm, and the punch mark in the middle.
            ZStack(alignment: .topLeading) {
                Rectangle().frame(width: 14, height: 0.5).offset(y: 298)
                Rectangle().frame(width: 20, height: 0.5).offset(y: 421)
                Rectangle().frame(width: 14, height: 0.5).offset(y: 595)
            }
            .foregroundStyle(.gray)
            .padding(.leading, 12)
        }
    }

    private var signed: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(personal.name).font(font(1.8, weight: .bold))
                    if !personal.headline.isEmpty { Text(personal.headline).foregroundStyle(.secondary) }
                }
                Spacer()
                if showLogo, logo != nil, let company = letter.application?.company {
                    LogoView(data: logo, name: company, size: 52)
                }
            }
            recipientBlock.padding(.top, 30)
            Text(letter.dateLine(city: personal.city))
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.top, 18)
            letterBody.padding(.top, 22).multilineTextAlignment(.leading)
            Spacer(minLength: 30)
            Rectangle().fill(accent).frame(height: 1)
            contactsFlow(alignment: .center).padding(.top, 8)
        }
        .padding(.horizontal, 56)
        .padding(.vertical, 44)
        .frame(minHeight: 842, alignment: .top)
    }

    // MARK: Parts

    private var recipientBlock: some View {
        Text(letter.recipient).fixedSize(horizontal: false, vertical: true)
    }

    private var letterBody: some View {
        VStack(alignment: .leading, spacing: fontSize * 0.9) {
            if !letter.subject.isEmpty {
                Text(letter.subject).font(font(1.05, weight: .bold))
                    .padding(.bottom, fontSize * 0.4)
            }
            ForEach(Array(letter.paragraphs.enumerated()), id: \.offset) { _, paragraph in
                Text(inlineMarkdown(paragraph)).fixedSize(horizontal: false, vertical: true)
            }
            if letter.layout == .signed, let signature, let image = UIImage(data: signature) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: 170, maxHeight: 54, alignment: .leading)
                    .padding(.top, fontSize * 0.6)
                Text(personal.name)
            } else {
                Text(personal.name).padding(.top, fontSize * 1.2)
            }
            if !letter.enclosureLines.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    Text(letter.lang.enclosuresLabel).font(font(1, weight: .semibold))
                    ForEach(letter.enclosureLines, id: \.self) { Text($0) }
                }
                .padding(.top, fontSize * 1.4)
            }
        }
    }

    private func contactsFlow(alignment: HorizontalAlignment, onTint: Bool = false) -> some View {
        FlowLayout(spacing: 12, lineSpacing: 3, alignment: alignment) {
            ForEach(personal.contacts) { contact in
                HStack(spacing: 4) {
                    Image(systemName: contact.type.symbol)
                        .font(.system(size: fontSize * 0.75))
                        .foregroundStyle(onTint ? .white : accent)
                    Text(contact.value).font(font(0.88))
                }
            }
        }
    }

    private func font(_ scale: Double, weight: Font.Weight = .regular) -> Font {
        .system(size: fontSize * scale, weight: weight, design: serif ? .serif : .default)
    }
}

#Preview {
    let container = Store.preview()
    let letter = (try? container.mainContext.fetch(FetchDescriptor<CoverLetter>()))?.first { $0.lang == .en }
    return Group {
        if let letter {
            PagePreview { LetterPageView(letter: letter) }
        }
    }
    .previewEnvironment()
        .modelContainer(container)
}
