//
//  LettersView.swift
//  Sforza
//

import SwiftData
import SwiftUI

/// My Cover Letters: every letter of every application, newest first.
struct LettersView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \CoverLetter.updatedAt, order: .reverse) private var letters: [CoverLetter]
    @Query(sort: \JobApplication.updatedAt, order: .reverse) private var applications: [JobApplication]

    @State private var search = ""
    @State private var path: [CoverLetter] = []

    private var shown: [CoverLetter] {
        let query = search.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return letters }
        return letters.filter { letter in
            [letter.subject, letter.body, letter.application?.company ?? "", letter.application?.title ?? ""]
                .contains { $0.localizedStandardContains(query) }
        }
    }

    var body: some View {
        NavigationStack(path: $path) {
            ThemedList {
                ForEach(shown) { letter in
                    NavigationLink(value: letter) {
                        HStack(spacing: 12) {
                            LogoView(data: letter.application?.logo, name: letter.application?.company ?? "?", size: 40)
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 6) {
                                    Text(letter.application?.company.isEmpty == false ? letter.application?.company ?? "" : "No company")
                                        .font(.headline)
                                        .lineLimit(1)
                                    Text(letter.lang.flag)
                                }
                                Text(letter.subject.isEmpty ? (letter.application?.title ?? "") : letter.subject)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(2)
                                SentStateLabel(letter: letter)
                            }
                        }
                    }
                }
                .onDelete { offsets in
                    for index in offsets {
                        let letter = shown[index]
                        letter.application?.logLetterChange(letter.lang, .removed)
                        context.delete(letter)
                    }
                }
            }
            .overlay {
                if letters.isEmpty {
                    ContentUnavailableView {
                        Label("No cover letters yet", systemImage: "envelope")
                    } description: {
                        Text("Letters belong to applications on the board. Tap + to write one for a card.")
                    }
                } else if shown.isEmpty {
                    ContentUnavailableView.search(text: search)
                }
            }
            .navigationTitle("My Cover Letters")
            .navigationDestination(for: CoverLetter.self) { LetterEditorView(letter: $0) }
            .searchable(text: $search)
            .toolbar {
                AppToolbar()
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        if applications.isEmpty {
                            Text("Add an application on the board first")
                        }
                        ForEach(applications) { application in
                            let missing = Lang.allCases.filter { application.letter(for: $0) == nil }
                            if !missing.isEmpty {
                                Menu("\(application.company.isEmpty ? "Untitled" : application.company) – \(application.title)") {
                                    ForEach(missing) { lang in
                                        Button("\(lang.flag) \(lang.name)") { newLetter(for: application, lang: lang) }
                                    }
                                }
                            }
                        }
                    } label: {
                        Label("New letter", systemImage: "plus")
                    }
                }
            }
        }
    }

    private func newLetter(for application: JobApplication, lang: Lang) {
        let letter = CoverLetter(lang: lang, recipient: application.company)
        application.letters.append(letter)
        application.logLetterChange(lang, .added)
        path = [letter]
    }
}

#Preview {
    LettersView()
        .previewEnvironment()
        .modelContainer(Store.preview())
}
