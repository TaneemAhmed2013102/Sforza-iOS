//
//  AddApplicationView.swift
//  Sforza
//

import SwiftData
import SwiftUI

/// A new card: the job, the column it starts in and the CV it goes with.
struct AddApplicationView: View {
    let columns: [BoardColumn]
    let applications: [JobApplication]
    let onCreated: (JobApplication) -> Void

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \ResumeDocument.updatedAt, order: .reverse) private var resumes: [ResumeDocument]
    @Environment(\.theme) private var theme

    @State private var title = ""
    @State private var company = ""
    @State private var url = ""
    @State private var location = ""
    @State private var jobDescription = ""
    @State private var stage = BuiltinStage.saved.rawValue
    @State private var resumeID: UUID?
    /// What the link reader found beyond the visible fields.
    @State private var posting: Posting?
    @State private var reading = false
    @State private var readNote: String?
    @State private var readFailed = false

    var body: some View {
        NavigationStack {
            ThemedForm {
                Section {
                    HStack(spacing: 8) {
                        TextField("Link to the posting", text: $url)
                            .keyboardType(.URL)
                            .textContentType(.URL)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .onSubmit(read)
                        if !url.isEmpty, !reading {
                            Button(action: read) {
                                Label("Read", systemImage: "doc.text.magnifyingglass")
                                    .font(.subheadline.weight(.semibold))
                            }
                            .buttonStyle(.borderedProminent)
                            .buttonBorderShape(.capsule)
                            .controlSize(.small)
                        } else if reading {
                            ProgressView()
                        } else {
                            PasteButton(payloadType: String.self) { strings in
                                if let link = strings.first {
                                    url = link
                                    read()
                                }
                            }
                            .labelStyle(.iconOnly)
                            .buttonBorderShape(.capsule)
                        }
                    }
                    if let readNote {
                        Label(readNote, systemImage: readFailed ? "exclamationmark.triangle" : (reading ? "hourglass" : "checkmark.circle"))
                            .font(.caption)
                            .foregroundStyle(readFailed ? .orange : theme.mutedForeground)
                    }
                } header: {
                    Text("Posting")
                } footer: {
                    Text("Read fills in the job from its link: title, company, place, description and logo.")
                }
                Section("Job") {
                    HStack(spacing: 12) {
                        if posting?.logo != nil {
                            LogoView(data: posting?.logo, name: company, size: 40)
                        }
                        VStack(spacing: 8) {
                            TextField("Job title", text: $title)
                            TextField("Company", text: $company)
                        }
                    }
                    TextField("Location", text: $location)
                    if let posting, !(posting.workMode + posting.employment + posting.salary).isEmpty {
                        Text([posting.workMode, posting.employment, posting.salary].filter { !$0.isEmpty }.joined(separator: " · "))
                            .font(.caption)
                            .foregroundStyle(theme.mutedForeground)
                    }
                }
                Section {
                    Picker("Column", selection: $stage) {
                        ForEach(columns) { Text($0.label).tag($0.key) }
                    }
                    Picker("CV", selection: $resumeID) {
                        Text("None").tag(UUID?.none)
                        ForEach(resumes) { Text($0.name).tag(UUID?.some($0.id)) }
                    }
                }
                Section {
                    TextField("Paste the job ad to keep a copy (postings often go offline).", text: $jobDescription, axis: .vertical)
                        .lineLimit(4...12)
                } header: {
                    Text("Job description")
                }
            }
            .navigationTitle("New application")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add", action: add)
                        .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty && company.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear {
                if !columns.contains(where: { $0.key == stage }), let first = columns.first {
                    stage = first.key
                }
                resumeID = resumeID ?? (resumes.first(where: \.isMain) ?? resumes.first)?.id
            }
        }
    }

    private func add() {
        let application = JobApplication(
            title: title.trimmingCharacters(in: .whitespaces),
            company: company.trimmingCharacters(in: .whitespaces),
            stage: stage,
            order: BoardActions.topOrder(in: stage, among: applications)
        )
        application.url = url.trimmingCharacters(in: .whitespaces)
        application.location = location
        application.jobDescription = jobDescription
        application.source = posting?.source.isEmpty == false ? posting?.source ?? "" : Self.source(of: application.url)
        if let posting {
            application.logo = posting.logo
            application.workMode = posting.workMode
            application.employment = posting.employment
            application.salary = posting.salary
            application.postedOn = posting.postedOn
            application.deadline = posting.deadline
            if posting.applyURL != application.url { application.applyURL = posting.applyURL }
        }
        if let resume = resumes.first(where: { $0.id == resumeID }) {
            application.resume = resume
            application.lang = resume.sourceLang
        }
        if application.baseStage.isSent {
            application.appliedOn = .now
        }
        context.insert(application)
        // Saved at once so the board shows it straight away, and sent to the account without waiting for the next sync.
        try? context.save()
        SforzaSync.shared.sendNow()
        onCreated(application)
        dismiss()
    }

    /// Fills the form from the posting's link.
    private func read() {
        guard !url.trimmingCharacters(in: .whitespaces).isEmpty, !reading else { return }
        reading = true
        readFailed = false
        readNote = "Reading…"
        Task {
            do {
                let found = try await PostingReader.read(url) { note in readNote = note }
                posting = found
                // What the user typed already stays.
                if title.isEmpty { title = found.title }
                if company.isEmpty { company = found.company }
                if location.isEmpty { location = found.location }
                if jobDescription.isEmpty { jobDescription = found.description }
                readNote = found.isUseful ? "Read from the posting." : "Read part of the posting; check the fields."
            } catch {
                readFailed = true
                readNote = error.localizedDescription
            }
            reading = false
        }
    }

    /// "LinkedIn", "Indeed", "StepStone"… from a posting's link.
    static func source(of link: String) -> String {
        guard let host = URL(string: link)?.host()?.lowercased() else { return "" }
        let known = ["linkedin": "LinkedIn", "indeed": "Indeed", "stepstone": "StepStone", "xing": "XING", "glassdoor": "Glassdoor",
                     "arbeitsagentur": "Bundesagentur für Arbeit", "welcometothejungle": "Welcome to the Jungle", "greenhouse": "Greenhouse",
                     "lever": "Lever", "personio": "Personio", "workday": "Workday"]
        return known.first { host.contains($0.key) }?.value ?? ""
    }
}

/// Adds a column after one of the existing ones, or brings back a built-in column that was deleted.
struct AddColumnView: View {
    let columns: [BoardColumn]

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var afterKey = ""

    private var deletedStages: [BuiltinStage] {
        BuiltinStage.allCases.filter { stage in !columns.contains { $0.key == stage.rawValue } }
    }

    var body: some View {
        NavigationStack {
            ThemedForm {
                Section {
                    TextField("Column name", text: $name)
                    Picker("After", selection: $afterKey) {
                        ForEach(columns) { Text($0.label).tag($0.key) }
                    }
                } footer: {
                    Text("A new column counts as the column it follows: one after Applied holds sent applications.")
                }
                if !deletedStages.isEmpty {
                    Section("Bring back") {
                        ForEach(deletedStages) { stage in
                            Button {
                                BoardActions.restore(stage, columns: columns, context: context)
                                dismiss()
                            } label: {
                                Label(stage.label, systemImage: "arrow.uturn.backward")
                            }
                        }
                    }
                }
            }
            .navigationTitle("Add column")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        if let after = columns.first(where: { $0.key == afterKey }) {
                            BoardActions.addColumn(name.trimmingCharacters(in: .whitespaces), after: after, columns: columns, context: context)
                        }
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear { afterKey = columns.last?.key ?? "" }
        }
        .presentationDetents([.medium, .large])
    }
}
