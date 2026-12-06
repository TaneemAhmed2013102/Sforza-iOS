//
//  CVsView.swift
//  Sforza
//

import SwiftData
import SwiftUI

/// My CVs: the master CVs and the copies tailored for jobs.
struct CVsView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \ResumeDocument.updatedAt, order: .reverse) private var resumes: [ResumeDocument]

    @State private var path: [ResumeDocument] = []
    @State private var renaming: ResumeDocument?
    @State private var newName = ""
    @State private var deleting: ResumeDocument?

    var body: some View {
        NavigationStack(path: $path) {
            ThemedList {
                let masters = resumes.filter(\.isMaster)
                let tailored = resumes.filter { !$0.isMaster }
                if !masters.isEmpty {
                    Section("Master CVs") {
                        ForEach(masters) { row($0) }
                    }
                }
                if !tailored.isEmpty {
                    Section("Tailored") {
                        ForEach(tailored) { row($0) }
                    }
                }
            }
            .overlay {
                if resumes.isEmpty {
                    ContentUnavailableView("No CVs", systemImage: "doc.text", description: Text("Tap + to start your master CV."))
                }
            }
            .navigationTitle("My CVs")
            .navigationDestination(for: ResumeDocument.self) { CVEditorView(resume: $0) }
            .toolbar {
                AppToolbar()
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Button("Empty master CV", systemImage: "doc") {
                            let cv = ResumeDocument(name: "Master CV", isMain: resumes.isEmpty)
                            context.insert(cv)
                            path = [cv]
                        }
                        if let main = resumes.first(where: \.isMain) {
                            Button("Copy of \(main.name)", systemImage: "doc.on.doc") {
                                let copy = main.duplicate(name: "\(main.name) (copy)", tailored: false)
                                context.insert(copy)
                                path = [copy]
                            }
                        }
                    } label: {
                        Label("New CV", systemImage: "plus")
                    }
                }
            }
            .alert("Rename CV", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
                TextField("Name", text: $newName)
                Button("Cancel", role: .cancel) { renaming = nil }
                Button("Rename") {
                    let name = newName.trimmingCharacters(in: .whitespaces)
                    if let renaming, !name.isEmpty { renaming.name = name }
                    renaming = nil
                }
            }
            .confirmationDialog(
                "Delete “\(deleting?.name ?? "")”?",
                isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                titleVisibility: .visible
            ) {
                Button("Delete", role: .destructive) {
                    if let deleting { delete(deleting) }
                    deleting = nil
                }
            } message: {
                Text("Applications that use it keep their letters but lose the link to this CV.")
            }
        }
    }

    private func row(_ resume: ResumeDocument) -> some View {
        NavigationLink(value: resume) {
            HStack(spacing: 12) {
                RoundedRectangle(cornerRadius: 5)
                    .fill(Color(hex: resume.accentHex).gradient)
                    .frame(width: 34, height: 46)
                    .overlay {
                        Image(systemName: "doc.text").foregroundStyle(.white.opacity(0.85))
                    }
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(resume.name).font(.headline).lineLimit(1)
                        if resume.isMain {
                            Image(systemName: "star.fill").font(.caption).foregroundStyle(.yellow)
                                .accessibilityLabel("Main CV")
                        }
                    }
                    if !resume.isMaster, !(resume.jobTitle + resume.jobCompany).isEmpty {
                        Text([resume.jobCompany, resume.jobTitle].filter { !$0.isEmpty }.joined(separator: " – "))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Text("\(resume.template.name) · \(resume.langs.map(\.flag).joined(separator: " ")) · \(resume.updatedAt.shortLabel)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .contextMenu {
            Button("Rename", systemImage: "pencil") {
                newName = resume.name
                renaming = resume
            }
            Button("Duplicate", systemImage: "doc.on.doc") {
                context.insert(resume.duplicate(name: "\(resume.name) (copy)", tailored: !resume.isMaster))
            }
            if !resume.isMain {
                Button("Make main CV", systemImage: "star") { makeMain(resume) }
            }
            Button("Delete", systemImage: "trash", role: .destructive) { deleting = resume }
        }
        .swipeActions {
            Button("Delete", systemImage: "trash") { deleting = resume }
                .tint(.red)
        }
    }

    private func makeMain(_ resume: ResumeDocument) {
        for other in resumes where other.isMain { other.isMain = false }
        resume.isMain = true
    }

    private func delete(_ resume: ResumeDocument) {
        let wasMain = resume.isMain
        context.delete(resume)
        if wasMain, let next = resumes.first(where: { $0 != resume && $0.isMaster }) ?? resumes.first(where: { $0 != resume }) {
            next.isMain = true
        }
    }
}

#Preview {
    CVsView()
        .previewEnvironment()
        .modelContainer(Store.preview())
}
