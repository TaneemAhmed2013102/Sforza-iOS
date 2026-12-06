//
//  CVEditorView.swift
//  Sforza
//
//  One CV: its content per language, its template and style, and the A4 preview.
//

import PhotosUI
import SwiftData
import SwiftUI

struct CVEditorView: View {
    @Bindable var resume: ResumeDocument

    /// The language version being edited; it opens on the source language.
    @State private var lang: Lang
    @State private var draft = ResumeContent()
    @State private var loaded = false
    @State private var mode = Mode.content
    @State private var photoItem: PhotosPickerItem?
    /// The page as it is being edited, for the drawer here and on the section and entry screens.
    @State private var live: CVLivePreview?
    @Environment(\.askAI) private var askAI

    enum Mode: String, CaseIterable, Identifiable {
        case content = "Content"
        case design = "Design"
        var id: String { rawValue }
    }

    init(resume: ResumeDocument) {
        self.resume = resume
        lang = resume.sourceLang
    }

    var body: some View {
        Group {
            switch mode {
            case .content: contentForm
            case .design: designForm
            }
        }
        .modifier(CVPreviewDrawer())
        .environment(\.cvLivePreview, live)
        .navigationTitle(resume.name)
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
        .toolbar {
            ToolbarItem(placement: .primaryAction) { languageMenu }
        }
        .onChange(of: lang, initial: true) {
            draft = resume.bestContent(for: lang)
            loaded = true
            if let live {
                live.lang = lang
                live.content = draft
            } else {
                live = CVLivePreview(resume: resume, lang: lang, content: draft)
            }
        }
        .onChange(of: draft) {
            if loaded { resume.setContent(draft, for: lang) }
            live?.content = draft
        }
        .task(id: [draft.hashValue, resume.updatedAt.hashValue, lang.hashValue]) {
            // The PDF follows the page, a moment after typing stops.
            try? await Task.sleep(for: .milliseconds(900))
            guard !Task.isCancelled else { return }
            let name = draft.personal.name.isEmpty ? resume.name : "\(draft.personal.name) – CV"
            live?.pdf = renderPDF(ResumePageView(resume: resume, lang: lang, content: draft), fileName: "\(name) (\(lang.short))")
        }
        .onChange(of: photoItem) { _, item in
            Task {
                guard let data = try? await item?.loadTransferable(type: Data.self) else { return }
                resume.photo = fitImage(data, maxSide: 600, jpeg: true)
                resume.updatedAt = .now
            }
        }
    }

    // MARK: Languages

    private var languageMenu: some View {
        Menu {
            Picker("Language", selection: $lang) {
                ForEach(resume.langs) { Text("\($0.flag) \($0.name)").tag($0) }
            }
            let missing = Lang.allCases.filter { !resume.langs.contains($0) }
            if !missing.isEmpty {
                Menu("Ask my AI to translate", systemImage: "sparkles") {
                    ForEach(missing) { target in
                        Button("\(target.flag) \(target.name)") {
                            askAI(AIBridge.translatePrompt(for: resume, content: draft, from: lang, to: target))
                        }
                    }
                }
                Menu("Add a language (copy to translate by hand)", systemImage: "plus") {
                    ForEach(missing) { target in
                        Button("\(target.flag) \(target.name)") {
                            resume.setContent(draft.copied(from: lang, to: target), for: target)
                            lang = target
                        }
                    }
                }
            }
            if lang != resume.sourceLang {
                Button("Make \(lang.name) the source language", systemImage: "star") { resume.sourceLang = lang }
            }
            if resume.langs.count > 1 {
                Button("Delete the \(lang.name) version", systemImage: "trash", role: .destructive) {
                    let removed = lang
                    loaded = false
                    resume.removeContent(for: removed)
                    lang = resume.sourceLang
                }
            }
        } label: {
            Text("\(lang.flag) \(lang.short)").font(.subheadline.weight(.semibold))
        }
        .accessibilityLabel("Language: \(lang.name)")
    }

    // MARK: Content

    private var contentForm: some View {
        ThemedForm {
            Section("CV") {
                TextField("Name of this CV", text: $resume.name)
                if !resume.isMaster {
                    TextField("Job title", text: $resume.jobTitle)
                    TextField("Company", text: $resume.jobCompany)
                }
            }
            Section("Personal") {
                HStack(spacing: 14) {
                    PhotosPicker(selection: $photoItem, matching: .images) {
                        Group {
                            if let photo = resume.photo, let image = UIImage(data: photo) {
                                Image(uiImage: image).resizable().scaledToFill()
                            } else {
                                Image(systemName: "person.crop.circle.badge.plus")
                                    .font(.system(size: 28))
                                    .foregroundStyle(.tint)
                                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                                    .background(Color(.tertiarySystemFill))
                            }
                        }
                        .frame(width: 64, height: 64)
                        .clipShape(.circle)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Choose a photo")
                    .contextMenu {
                        if resume.photo != nil {
                            Button("Remove photo", systemImage: "trash", role: .destructive) { resume.photo = nil }
                        }
                    }
                    VStack(spacing: 6) {
                        TextField("Full name", text: $draft.personal.name)
                            .font(.headline)
                            .textContentType(.name)
                        TextField("Headline", text: $draft.personal.headline, axis: .vertical)
                    }
                }
            }
            Section("Contacts") {
                ForEach($draft.personal.contacts) { $contact in
                    HStack {
                        Menu {
                            Picker("Type", selection: $contact.type) {
                                ForEach(ContactType.allCases) { Label($0.label, systemImage: $0.symbol).tag($0) }
                            }
                        } label: {
                            Image(systemName: contact.type.symbol).frame(width: 26)
                        }
                        .accessibilityLabel("Contact type: \(contact.type.label)")
                        TextField(contact.type.label, text: $contact.value)
                            .keyboardType(contact.type == .email ? .emailAddress : contact.type == .phone ? .phonePad : .default)
                            .textInputAutocapitalization(contact.type == .location ? .words : .never)
                    }
                }
                .onDelete { draft.personal.contacts.remove(atOffsets: $0) }
                .onMove { draft.personal.contacts.move(fromOffsets: $0, toOffset: $1) }
                Menu {
                    ForEach(ContactType.allCases) { type in
                        Button(type.label, systemImage: type.symbol) { draft.personal.contacts.append(Contact(type: type)) }
                    }
                } label: {
                    Label("Add contact", systemImage: "plus")
                }
            }
            Section {
                ForEach($draft.sections) { $section in
                    NavigationLink {
                        SectionEditorView(section: $section)
                            .environment(\.cvLivePreview, live)
                    } label: {
                        Label {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(section.title.isEmpty ? section.type.defaultTitle(lang) : section.title)
                                Text(section.type == .summary ? (section.text.isEmpty ? "Empty" : section.text) : "\(section.items.count) entries")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        } icon: {
                            Image(systemName: section.type.symbol)
                        }
                        .opacity(section.visible ? 1 : 0.45)
                    }
                    .swipeActions(edge: .leading) {
                        Button(section.visible ? "Hide" : "Show", systemImage: section.visible ? "eye.slash" : "eye") {
                            section.visible.toggle()
                        }
                        .tint(.gray)
                    }
                }
                .onDelete { draft.sections.remove(atOffsets: $0) }
                .onMove { draft.sections.move(fromOffsets: $0, toOffset: $1) }
                Menu {
                    ForEach(SectionType.allCases) { type in
                        Button(type.defaultTitle(lang), systemImage: type.symbol) {
                            draft.sections.append(CVSection(type: type, lang: lang))
                        }
                    }
                } label: {
                    Label("Add section", systemImage: "plus")
                }
            } header: {
                HStack {
                    Text("Sections")
                    Spacer()
                    EditButton().font(.caption)
                }
            } footer: {
                Text("Swipe right to hide a section, left to delete it. The order here is the order on the page.")
            }
        }
    }

    // MARK: Design

    private var designForm: some View {
        ThemedForm {
            Section("Template") {
                ForEach(TemplateID.allCases) { template in
                    Button {
                        withAnimation { resume.apply(template) }
                    } label: {
                        HStack(spacing: 12) {
                            RoundedRectangle(cornerRadius: 4)
                                .fill(Color(hex: template.accentHex).gradient)
                                .frame(width: 28, height: 38)
                                .overlay(alignment: template.layout == .sidebar ? .leading : .top) {
                                    Rectangle().fill(.white.opacity(0.5))
                                        .frame(width: template.layout == .sidebar ? 8 : nil, height: template.layout == .sidebar ? nil : 8)
                                }
                            VStack(alignment: .leading, spacing: 2) {
                                Text(template.name).foregroundStyle(.primary)
                                Text(template.summary).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if resume.template == template {
                                Image(systemName: "checkmark").foregroundStyle(.tint)
                            }
                        }
                    }
                }
            }
            Section("Colour") {
                ColorPicker("Accent", selection: hexBinding($resume.accentHex), supportsOpacity: false)
                ScrollView(.horizontal) {
                    HStack(spacing: 10) {
                        ForEach(accentPresets, id: \.self) { hex in
                            Button {
                                resume.accentHex = hex
                            } label: {
                                Circle()
                                    .fill(Color(hex: hex))
                                    .frame(width: 30, height: 30)
                                    .overlay(Circle().strokeBorder(.white, lineWidth: resume.accentHex == hex ? 3 : 0))
                                    .overlay(Circle().strokeBorder(.quaternary))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Accent \(hex)")
                        }
                    }
                    .padding(.vertical, 4)
                }
                .scrollIndicators(.hidden)
            }
            Section("Layout") {
                Stepper("Text size: \(resume.fontSize.formatted(.number.precision(.fractionLength(1)))) pt", value: $resume.fontSize, in: 7...13, step: 0.5)
                Toggle("Photo", isOn: $resume.showPhoto)
                Toggle("Contact icons", isOn: $resume.showIcons)
                Toggle("Centred header", isOn: $resume.centerHeader)
            }
        }
        .onChange(of: [resume.accentHex, resume.templateRaw]) { resume.updatedAt = .now }
    }

}

/// One section: its heading, visibility and entries (or the text of a summary).
struct SectionEditorView: View {
    @Binding var section: CVSection

    var body: some View {
        ThemedForm {
            Section {
                TextField("Heading", text: $section.title)
                Toggle("Show on the CV", isOn: $section.visible)
            }
            if section.type == .summary {
                Section("Text") {
                    TextEditor(text: $section.text)
                        .frame(minHeight: 180)
                }
            } else {
                ItemListSection(type: section.type, items: $section.items, title: "Entries")
            }
        }
        .navigationTitle(section.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if section.type != .summary { EditButton() }
        }
        .modifier(CVPreviewDrawer())
    }
}

#Preview {
    let container = Store.preview()
    let cv = (try? container.mainContext.fetch(FetchDescriptor<ResumeDocument>()))?.first { $0.isMain }
    return NavigationStack {
        if let cv { CVEditorView(resume: cv) }
    }
    .previewEnvironment()
        .modelContainer(container)
}
