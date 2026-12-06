//
//  ApplicationDetailView.swift
//  Sforza
//
//  Everything about one application: the job, where it stands, the CV and letters sent, the form answers and notes.
//

import PhotosUI
import SwiftData
import SwiftUI

struct ApplicationDetailView: View {
    @Bindable var application: JobApplication

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \BoardColumn.position) private var columns: [BoardColumn]
    @Query(sort: \JobApplication.order) private var applications: [JobApplication]
    @Query(sort: \ResumeDocument.updatedAt, order: .reverse) private var resumes: [ResumeDocument]
    @Query private var bases: [KnowledgeBase]
    @Query private var profiles: [SearchProfile]
    @Environment(\.askAI) private var askAI

    @State private var logoItem: PhotosPickerItem?
    @State private var confirmingDelete = false
    @State private var addingCheck = false
    @State private var openedCV: ResumeDocument?
    @State private var openedLetter: CoverLetter?

    var body: some View {
        ThemedForm {
            header
            stageSection
            detailsSection
            contactSection
            cvSection
            lettersSection
            fitSection
            formAnswersSection
            aiChecksSection
            Section("Notes") {
                TextField("Anything to remember", text: $application.notes, axis: .vertical)
                    .lineLimit(3...10)
            }
            Section("Job description") {
                TextField("Paste the job ad to keep a copy (postings often go offline).", text: $application.jobDescription, axis: .vertical)
                    .lineLimit(4...30)
            }
            historySection
            Section {
                Button("Delete application", systemImage: "trash", role: .destructive) { confirmingDelete = true }
            }
        }
        .navigationTitle(application.company.isEmpty ? "Application" : application.company)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Done") { dismiss() }
            }
            if let url = URL(string: application.url), !application.url.isEmpty {
                ToolbarItem(placement: .topBarLeading) {
                    Link(destination: url) { Label("Posting", systemImage: "arrow.up.right.square") }
                }
            }
        }
        .onChange(of: logoItem) { _, item in
            Task {
                guard let data = try? await item?.loadTransferable(type: Data.self) else { return }
                application.logo = fitImage(data, maxSide: 256)
            }
        }
        .onChange(of: application.title) { application.updatedAt = .now }
        .confirmationDialog("Delete “\(application.title.isEmpty ? "this application" : application.title)”?", isPresented: $confirmingDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                context.delete(application)
                dismiss()
            }
        } message: {
            Text("Its letters are deleted with it. The CV stays.")
        }
        .sheet(isPresented: $addingCheck) {
            AddAICheckView(application: application)
        }
        .navigationDestination(item: $openedCV) { CVEditorView(resume: $0) }
        .navigationDestination(item: $openedLetter) { LetterEditorView(letter: $0) }
    }

    // MARK: Sections

    private var header: some View {
        Section {
            HStack(alignment: .top, spacing: 14) {
                PhotosPicker(selection: $logoItem, matching: .images) {
                    LogoView(data: application.logo, name: application.company.isEmpty ? application.title : application.company, size: 56)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Change the logo")
                .contextMenu {
                    if application.logo != nil {
                        Button("Remove logo", systemImage: "xmark", role: .destructive) { application.logo = nil }
                    }
                }
                VStack(alignment: .leading, spacing: 4) {
                    TextField("Job title", text: $application.title, axis: .vertical)
                        .font(.title3.weight(.semibold))
                    TextField("Company", text: $application.company)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.vertical, 4)
        }
    }

    private var stageSection: some View {
        Section {
            Picker(selection: stageBinding) {
                ForEach(columns) { column in
                    Text(column.label).tag(column.key)
                }
            } label: {
                Label {
                    Text("Stage")
                } icon: {
                    Circle().fill(application.baseStage.color).frame(width: 10, height: 10)
                }
            }
            HStack {
                TextField("Next step: follow up, interview…", text: $application.nextStep)
                OptionalDatePicker(date: $application.nextDate, addLabel: "Due")
            }
        }
    }

    private var stageBinding: Binding<String> {
        Binding(
            get: { application.stage },
            set: { key in
                withAnimation { BoardActions.move(application, to: key, among: applications) }
            }
        )
    }

    private var detailsSection: some View {
        Section("Details") {
            LabeledField("Job posting", text: $application.url, prompt: "https://www.linkedin.com/jobs/view/…", url: true)
            LabeledField("Direct application link", text: $application.applyURL, prompt: "Career page or application form", url: true)
            LabeledField("Location", text: $application.location, prompt: "City")
            LabeledField("Department", text: $application.department, prompt: "Data & Analytics")
            LabeledField("Work mode", text: $application.workMode, prompt: "On-site, Hybrid, Remote")
            LabeledField("Type", text: $application.employment, prompt: "Full-time · Permanent")
            LabeledField("German required", text: $application.german, prompt: "Not required, B2, fluent…")
            LabeledField("Salary", text: $application.salary, prompt: "€18/h, 55k…")
            LabeledField(application.appliedOn == nil ? "Found on" : "Applied via", text: $application.source, prompt: "LinkedIn, Indeed…")
            OptionalDateRow(title: "Apply by", date: $application.deadline)
            OptionalDateRow(title: "Applied on", date: $application.appliedOn)
            OptionalDateRow(title: "Posted on", date: $application.postedOn)
        }
    }

    private var contactSection: some View {
        Section("Contact") {
            LabeledField("Contact", text: $application.contact, prompt: "Name, role")
            HStack {
                LabeledField("Contact e-mail", text: $application.contactEmail, prompt: "jobs@company.de", email: true)
                if let mail = URL(string: "mailto:\(application.contactEmail)"), application.contactEmail.contains("@") {
                    Link(destination: mail) { Image(systemName: "envelope") }
                        .accessibilityLabel("Write to \(application.contactEmail)")
                }
            }
        }
    }

    private var cvSection: some View {
        Section {
            Picker(application.appliedOn == nil ? "CV to send" : "CV sent", selection: resumeBinding) {
                Text("None").tag(UUID?.none)
                ForEach(resumes) { resume in
                    Text(resume.name).tag(UUID?.some(resume.id))
                }
            }
            if let resume = application.resume {
                let langs = resume.langs
                if langs.count > 1 {
                    Picker("Language", selection: optionalBinding($application.lang, fallback: resume.sourceLang)) {
                        ForEach(langs) { Text("\($0.flag) \($0.name)").tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
                Button("Open the CV", systemImage: "doc.text") { openedCV = resume }
            }
            Menu {
                Button("Ask my AI to tailor it", systemImage: "sparkles") {
                    askAI(AIBridge.tailorPrompt(for: application))
                }
                Button("Copy the master CV to edit by hand", systemImage: "doc.on.doc", action: tailor)
            } label: {
                Label("Tailor a CV for this job", systemImage: "wand.and.stars")
            }
        } header: {
            Text("CV")
        } footer: {
            Text("Your AI (Claude, ChatGPT or Gemini) tailors it from your master CV and knowledge base; when it saves to the app, the CV lands in My CVs and is linked here.")
        }
    }

    private var resumeBinding: Binding<UUID?> {
        Binding(
            get: { application.resume?.id },
            set: { id in
                let resume = resumes.first { $0.id == id }
                application.resume = resume
                application.lang = resume?.sourceLang
            }
        )
    }

    private var master: ResumeDocument? {
        resumes.first(where: { $0.isMaster && $0.isMain }) ?? resumes.first(where: \.isMaster) ?? resumes.first
    }

    private func tailor() {
        guard let master = resumes.first(where: { $0.isMaster && $0.isMain }) ?? resumes.first(where: \.isMaster) ?? resumes.first else { return }
        let name = [application.company, application.title].filter { !$0.isEmpty }.joined(separator: " – ")
        let copy = master.duplicate(name: name.isEmpty ? "Tailored CV" : name, tailored: true)
        copy.jobTitle = application.title
        copy.jobCompany = application.company
        copy.jobURL = application.url
        context.insert(copy)
        application.resume = copy
        application.lang = application.lang ?? copy.sourceLang
        openedCV = copy
    }

    private var lettersSection: some View {
        Section {
            ForEach(application.sortedLetters) { letter in
                Button { openedLetter = letter } label: {
                    HStack {
                        Text(letter.lang.flag)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(letter.subject.isEmpty ? "Cover letter (\(letter.lang.name))" : letter.subject)
                                .lineLimit(1)
                                .foregroundStyle(.primary)
                            SentStateLabel(letter: letter)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                    }
                }
            }
            .onDelete { offsets in
                let letters = application.sortedLetters
                for index in offsets {
                    application.logLetterChange(letters[index].lang, .removed)
                    context.delete(letters[index])
                }
            }
            Menu {
                ForEach(Lang.allCases) { lang in
                    Button("\(lang.flag) \(lang.name)\(application.letter(for: lang) == nil ? "" : " (rewrite)")") {
                        askAI(AIBridge.letterPrompt(for: application, lang: lang))
                    }
                }
            } label: {
                Label("Ask my AI to write it", systemImage: "sparkles")
            }
            let missing = Lang.allCases.filter { application.letter(for: $0) == nil }
            if !missing.isEmpty {
                Menu {
                    ForEach(missing) { lang in
                        Button("\(lang.flag) \(lang.name)") { addLetter(lang) }
                    }
                } label: {
                    Label("Write a cover letter", systemImage: "square.and.pencil")
                }
            }
        } header: {
            Text("Cover letters")
        } footer: {
            if !application.baseStage.isUnsent {
                Text("The letters are kept as they were sent. Changes after sending are logged below.")
            }
        }
    }

    private func addLetter(_ lang: Lang) {
        let subject: String
        switch lang {
        case .en: subject = application.title.isEmpty ? "Application" : "Application for the \(application.title) position"
        case .fr: subject = application.title.isEmpty ? "Candidature" : "Candidature au poste de \(application.title)"
        case .de: subject = application.title.isEmpty ? "Bewerbung" : "Bewerbung als \(application.title)"
        }
        let letter = CoverLetter(lang: lang, subject: subject, recipient: application.company)
        application.letters.append(letter)
        application.logLetterChange(lang, .added)
        openedLetter = letter
    }

    private var fitSection: some View {
        Section {
            Toggle("Estimate the fit", isOn: Binding(
                get: { application.fitScore != nil },
                set: { application.fitScore = $0 ? (application.fitScore ?? 50) : nil }
            ))
            if let fit = application.fitScore {
                HStack(spacing: 14) {
                    ScoreRing(value: fit, size: 40)
                    Slider(value: Binding(get: { Double(fit) }, set: { application.fitScore = Int($0) }), in: 0...100, step: 1)
                        .accessibilityLabel("Fit")
                }
                TextField("Why it fits, and the gaps", text: $application.fitSummary, axis: .vertical)
                    .lineLimit(2...8)
            }
            Button("Ask my AI for the fit", systemImage: "sparkles") {
                askAI(AIBridge.fitPrompt(for: application))
            }
        } header: {
            Text("Fit")
        }
    }

    private var formAnswersSection: some View {
        Section {
            ForEach($application.formAnswers) { $answer in
                VStack(alignment: .leading, spacing: 6) {
                    TextField("Question", text: $answer.question, axis: .vertical)
                        .font(.subheadline.weight(.semibold))
                    HStack(alignment: .top) {
                        TextField("Answer", text: $answer.answer, axis: .vertical)
                        Button("Copy", systemImage: "doc.on.doc") { UIPasteboard.general.string = answer.answer }
                            .labelStyle(.iconOnly)
                            .buttonStyle(.borderless)
                    }
                    if !answer.note.isEmpty {
                        Text(answer.note).font(.caption).foregroundStyle(.orange)
                    }
                }
            }
            .onDelete { application.formAnswers.remove(atOffsets: $0) }
            .onMove { application.formAnswers.move(fromOffsets: $0, toOffset: $1) }
            Button("Add a question", systemImage: "plus") { application.formAnswers.append(FormAnswer()) }
        } header: {
            Text("Application form")
        } footer: {
            Text("Answers to the questions of the online form, in the form's order, ready to copy.")
        }
    }

    private var aiChecksSection: some View {
        Section {
            ForEach(application.latestAIChecks) { check in
                HStack {
                    Image(systemName: check.doc == "cv" ? "doc.text" : "envelope")
                    Text("\(check.doc == "cv" ? "CV" : "Letter") \(check.lang.flag)")
                    Text(check.tool).foregroundStyle(.secondary).lineLimit(1)
                    Spacer()
                    Text("\(check.aiPercent)% AI")
                        .monospacedDigit()
                        .foregroundStyle(check.aiPercent <= maxAIPercent ? .green : .red)
                }
            }
            Button("Add a detector result", systemImage: "checkmark.shield") { addingCheck = true }
        } header: {
            Text("AI-text checks")
        } footer: {
            Text("The latest score of each document; your target is \(maxAIPercent)% or less (Job search tab).")
        }
    }

    private var maxAIPercent: Int {
        (try? context.fetch(FetchDescriptor<SearchProfile>()))?.first?.maxAIPercent ?? 30
    }

    private var historySection: some View {
        Section("History") {
            ForEach(Array(application.history.enumerated().reversed()), id: \.offset) { _, event in
                HStack {
                    Circle().fill(BuiltinStage.base(ofKey: event.stage).color).frame(width: 8, height: 8)
                    Text(columns.first { $0.key == event.stage }?.label ?? BuiltinStage.base(ofKey: event.stage).label)
                    Spacer()
                    Text(event.at.formatted(date: .abbreviated, time: .shortened)).foregroundStyle(.secondary).font(.caption)
                }
            }
            ForEach(Array(application.letterLog.enumerated().reversed()), id: \.offset) { _, entry in
                HStack {
                    Image(systemName: "envelope").foregroundStyle(.secondary)
                    Text("\(entry.lang.flag) Letter \(entry.what.rawValue)")
                    Spacer()
                    Text(entry.at.formatted(date: .abbreviated, time: .shortened)).foregroundStyle(.secondary).font(.caption)
                }
            }
        }
    }
}

// MARK: - Small controls

/// "Sent on 12 Sep", "Edited after sending", "Written after sending".
struct SentStateLabel: View {
    let letter: CoverLetter

    var body: some View {
        switch letter.sentState {
        case .sent(let date):
            Label("Sent on \(date.shortLabel)", systemImage: "paperplane").font(.caption).foregroundStyle(.secondary)
        case .edited(let date):
            Label("Edited after sending (sent \(date.shortLabel))", systemImage: "pencil").font(.caption).foregroundStyle(.orange)
        case .added:
            Label("Written after sending", systemImage: "plus.circle").font(.caption).foregroundStyle(.orange)
        case nil:
            Text("Updated \(letter.updatedAt.shortLabel)").font(.caption).foregroundStyle(.secondary)
        }
    }
}

/// A text field with its label above it.
struct LabeledField: View {
    let title: String
    @Binding var text: String
    var prompt: String = ""
    var url = false
    var email = false

    init(_ title: String, text: Binding<String>, prompt: String = "", url: Bool = false, email: Bool = false) {
        self.title = title
        _text = text
        self.prompt = prompt
        self.url = url
        self.email = email
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            TextField(title, text: $text, prompt: Text(prompt))
                .keyboardType(url ? .URL : email ? .emailAddress : .default)
                .textInputAutocapitalization(url || email ? .never : .sentences)
                .autocorrectionDisabled(url || email)
        }
    }
}

/// A date that may be unset: "Add" until it is set, then a date picker and a clear button.
struct OptionalDatePicker: View {
    @Binding var date: Date?
    var addLabel = "Add date"

    var body: some View {
        if let value = date {
            HStack(spacing: 4) {
                DatePicker(addLabel, selection: Binding(get: { value }, set: { date = $0 }), displayedComponents: .date)
                    .labelsHidden()
                Button("Clear", systemImage: "xmark.circle.fill") { date = nil }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .foregroundStyle(.secondary)
            }
        } else {
            Button(addLabel, systemImage: "calendar.badge.plus") { date = .now }
                .buttonStyle(.borderless)
        }
    }
}

struct OptionalDateRow: View {
    let title: String
    @Binding var date: Date?

    var body: some View {
        HStack {
            Text(title)
            Spacer()
            OptionalDatePicker(date: $date, addLabel: "Add")
        }
    }
}

/// Records a detector run on the CV or a letter.
struct AddAICheckView: View {
    let application: JobApplication
    @Environment(\.dismiss) private var dismiss
    @State private var check = AICheck(tool: "GPTZero")

    var body: some View {
        NavigationStack {
            ThemedForm {
                Picker("Document", selection: $check.doc) {
                    Text("CV").tag("cv")
                    Text("Letter").tag("letter")
                }
                .pickerStyle(.segmented)
                Picker("Language", selection: $check.lang) {
                    ForEach(Lang.allCases) { Text("\($0.flag) \($0.name)").tag($0) }
                }
                TextField("Detector (GPTZero, ZeroGPT, AI or Not…)", text: $check.tool)
                Stepper("AI-written: \(check.aiPercent)%", value: $check.aiPercent, in: 0...100)
                TextField("Note", text: $check.note)
            }
            .navigationTitle("Detector result")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", role: .cancel) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        check.at = .now
                        application.aiChecks.append(check)
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.medium])
    }
}

#Preview {
    let container = Store.preview()
    let application = (try? container.mainContext.fetch(FetchDescriptor<JobApplication>()))?.first { $0.company == "Northwind Traders" }
    return NavigationStack {
        if let application { ApplicationDetailView(application: application) }
    }
    .previewEnvironment()
        .modelContainer(container)
}

/// A text field with its title always shown above it, so it stays visible while typing.
struct TitledField: View {
    let title: String
    @Binding var text: String
    var prompt: String = ""
    var multiline = false

    init(_ title: String, text: Binding<String>, prompt: String = "", multiline: Bool = false) {
        self.title = title
        _text = text
        self.prompt = prompt
        self.multiline = multiline
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            if multiline {
                TextField(title, text: $text, prompt: Text(prompt), axis: .vertical)
                    .lineLimit(1...8)
            } else {
                TextField(title, text: $text, prompt: Text(prompt))
            }
        }
        .padding(.vertical, 2)
    }
}
