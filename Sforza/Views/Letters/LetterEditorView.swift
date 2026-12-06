//
//  LetterEditorView.swift
//  Sforza
//

import PhotosUI
import SwiftData
import SwiftUI

/// Writes one cover letter: its text, its design and, once the card is sent, the sent version.
struct LetterEditorView: View {
    @Bindable var letter: CoverLetter

    @Environment(\.modelContext) private var context
    @Query private var profiles: [SearchProfile]
    @Query(filter: #Predicate<ResumeDocument> { $0.isMain }) private var mainCVs: [ResumeDocument]

    @State private var mode = Mode.write
    /// The text when the editor opened, to log a change once on leaving.
    @State private var openedWith: [String]?
    @State private var confirmingRestore = false
    @State private var drawer = DrawerDetent.collapsed
    @State private var pdf: URL?

    enum Mode: String, CaseIterable, Identifiable {
        case write = "Write"
        case design = "Design"
        var id: String { rawValue }
    }

    var body: some View {
        Group {
            switch mode {
            case .write: writeForm
            case .design: designForm
            }
        }
        .previewDrawer(detent: $drawer, title: "Live preview · \(letter.lang.short)", pdf: pdf) { page }
        .task(id: [letter.updatedAt.hashValue, letter.layoutRaw.hashValue, letter.application?.letterAccentHex.hashValue ?? 0,
                   letter.application?.letterFontSize.hashValue ?? 0]) {
            // The PDF follows the page, a moment after typing stops.
            try? await Task.sleep(for: .milliseconds(900))
            guard !Task.isCancelled else { return }
            let name = page.personal.name.isEmpty ? "Cover letter" : "\(page.personal.name) – Cover letter"
            pdf = renderPDF(page, fileName: "\(name) (\(letter.lang.short))")
        }
        .navigationTitle("\(letter.lang.flag) Cover letter")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .top) {
            Picker("Mode", selection: $mode) {
                ForEach(Mode.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal)
            .padding(.vertical, 6)
            // The list scrolls under the switch; a bar keeps it readable.
            .background(.bar)
        }
        .onAppear {
            if openedWith == nil { openedWith = text }
        }
        .onDisappear(perform: logChange)
        .onChange(of: text) { letter.updatedAt = .now }
    }

    private var text: [String] { [letter.subject, letter.recipient, letter.body] }

    private var page: LetterPageView {
        LetterPageView(letter: letter, fallbackCV: mainCVs.first, hiddenContacts: profiles.first?.letterHideContacts ?? [],
                       signature: profiles.first?.signature)
    }

    /// One log entry per editing session of a sent card's letter.
    private func logChange() {
        guard let openedWith, openedWith != text else { return }
        letter.application?.logLetterChange(letter.lang, letter.matchesSent ? .restored : .edited)
        self.openedWith = text
    }

    private var writeForm: some View {
        ThemedForm {
            if let state = letter.sentState {
                Section {
                    SentStateLabel(letter: letter)
                    if case .edited = state {
                        Button("Restore sent version", systemImage: "arrow.uturn.backward") { confirmingRestore = true }
                    }
                }
            }
            Section("Subject") {
                TextField("Application for the … position", text: $letter.subject, axis: .vertical)
            }
            Section {
                TextField("Company\nTeam or contact\nStreet\nPostcode City", text: $letter.recipient, axis: .vertical)
                    .lineLimit(3...8)
                DatePicker("Date", selection: $letter.date, displayedComponents: .date)
            } header: {
                Text("Recipient")
            } footer: {
                Text("One line per row of the address block.")
            }
            Section {
                TextEditor(text: $letter.body)
                    .frame(minHeight: 320)
            } header: {
                Text("Letter")
            } footer: {
                Text("Salutation, paragraphs with a blank line between them, and the closing. Your name is added below. **Bold** and *italics* work.")
            }
            Section {
                TextField("CV, certificates, references", text: $letter.enclosures, axis: .vertical)
            } header: {
                Text(letter.lang.enclosuresLabel)
            }
            Section {
                TextField("Notes for yourself", text: $letter.notes, axis: .vertical)
                    .lineLimit(2...8)
            } header: {
                Text("Notes")
            } footer: {
                Text("Never printed.")
            }
        }
        .confirmationDialog("Restore the sent version?", isPresented: $confirmingRestore, titleVisibility: .visible) {
            Button("Restore sent version", role: .destructive) {
                letter.restoreSent()
                openedWith = text
            }
        } message: {
            Text("The subject, recipient and text go back to what was sent; your later changes are lost.")
        }
    }

    private var designForm: some View {
        ThemedForm {
            Section("Design") {
                ForEach(LetterLayout.allCases) { layout in
                    Button {
                        letter.layout = layout
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(layout.label).foregroundStyle(.primary)
                                Text(layout.summary).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if letter.layout == layout {
                                Image(systemName: "checkmark").foregroundStyle(.tint)
                            }
                        }
                    }
                }
            }
            if let application = letter.application {
                LetterBrandingSection(application: application, profile: profiles.first, highlighted: letter.layout == .signed)
                LetterStyleSection(application: application)
            }
        }
    }
}

/// The look shared by a card's letters in every language; what is not set follows the linked CV.
struct LetterStyleSection: View {
    @Bindable var application: JobApplication

    var body: some View {
        Section {
            Toggle("Own colour", isOn: Binding(
                get: { application.letterAccentHex != nil },
                set: { application.letterAccentHex = $0 ? (application.resume?.accentHex ?? "#348aa7") : nil }
            ))
            if application.letterAccentHex != nil {
                ColorPicker("Accent", selection: hexBinding(optionalBinding($application.letterAccentHex, fallback: "#348aa7")), supportsOpacity: false)
            }
            Toggle("Own text size", isOn: Binding(
                get: { application.letterFontSize != nil },
                set: { application.letterFontSize = $0 ? 11 : nil }
            ))
            if let size = application.letterFontSize {
                Stepper("Text size: \(size.formatted(.number.precision(.fractionLength(1)))) pt",
                        value: optionalBinding($application.letterFontSize, fallback: 11), in: 10...13, step: 0.5)
            }
        } header: {
            Text("Style")
        } footer: {
            Text("Shared by this card's letters in every language. Colour and size follow the linked CV until you change them.")
        }
    }
}

/// The company logo (this card) and the user's handwritten signature (every letter), for the Logo & signature design.
struct LetterBrandingSection: View {
    @Bindable var application: JobApplication
    let profile: SearchProfile?
    /// The chosen design prints them.
    let highlighted: Bool

    @Environment(\.theme) private var theme
    @State private var logoItem: PhotosPickerItem?
    @State private var signatureItem: PhotosPickerItem?
    @State private var working = false

    var body: some View {
        Section {
            HStack(spacing: 14) {
                LogoView(data: application.logo, name: application.company.isEmpty ? "?" : application.company, size: 52)
                VStack(alignment: .leading, spacing: 6) {
                    Text("Company logo").font(.subheadline.weight(.semibold))
                    HStack(spacing: 12) {
                        PhotosPicker(selection: $logoItem, matching: .images) {
                            Label(application.logo == nil ? "Upload" : "Replace", systemImage: "photo.badge.plus")
                        }
                        if application.logo != nil {
                            Button("Remove", role: .destructive) { application.logo = nil }
                        }
                    }
                    .font(.subheadline)
                    .buttonStyle(.borderless)
                }
            }
            Toggle("Print the logo", isOn: $application.letterShowLogo)

            if let profile {
                HStack(spacing: 14) {
                    Group {
                        if let data = profile.signature, let image = UIImage(data: data) {
                            Image(uiImage: image).resizable().scaledToFit().padding(4)
                        } else {
                            Image(systemName: "signature").font(.title2).foregroundStyle(theme.mutedForeground)
                        }
                    }
                    .frame(width: 96, height: 52)
                    .background(.white, in: .rect(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(theme.border))
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Your signature").font(.subheadline.weight(.semibold))
                        HStack(spacing: 12) {
                            PhotosPicker(selection: $signatureItem, matching: .images) {
                                Label(profile.signature == nil ? "Upload" : "Replace", systemImage: "signature")
                            }
                            if profile.signature != nil {
                                Button("Remove", role: .destructive) { profile.signature = nil }
                            }
                        }
                        .font(.subheadline)
                        .buttonStyle(.borderless)
                    }
                    if working { ProgressView() }
                }
            }
        } header: {
            Text("Logo & signature")
        } footer: {
            Text(highlighted
                 ? "Printed by this design: the logo beside the date, your signature above your name. Photograph your signature on white paper; the paper is removed."
                 : "Choose the Logo & signature design above to print them. The signature is used for all your letters.")
        }
        .onChange(of: logoItem) { _, item in
            Task {
                guard let data = try? await item?.loadTransferable(type: Data.self) else { return }
                application.logo = fitImage(data, maxSide: 256)
                logoItem = nil
            }
        }
        .onChange(of: signatureItem) { _, item in
            Task {
                guard let data = try? await item?.loadTransferable(type: Data.self) else { return }
                working = true
                profile?.signature = signatureCutout(data)
                working = false
                signatureItem = nil
            }
        }
    }
}
