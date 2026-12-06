//
//  ItemEditorView.swift
//  Sforza
//
//  Editing one entry of a section, with the fields its section type uses. Shared by the CV editor and the
//  knowledge base.
//

import SwiftUI

extension SectionType {
    /// The fields an entry of this type uses, with their labels.
    struct Fields {
        var title: String
        var subtitle: String?
        var location = false
        var dates = false
        var current = false
        var date = false
        var url = false
        var details = false
        var description = false
        /// "Level" (skills) or "Rating" (languages)
        var rating: String?
    }

    var fields: Fields {
        switch self {
        case .summary:
            Fields(title: "Title")
        case .experience:
            Fields(title: "Position", subtitle: "Company", location: true, dates: true, current: true, url: true, description: true)
        case .projects:
            Fields(title: "Name", subtitle: "Subtitle", dates: true, url: true, description: true)
        case .education:
            Fields(title: "Degree", subtitle: "School", location: true, dates: true, current: true, url: true, description: true)
        case .skills:
            Fields(title: "Skill or group", details: true, rating: "Level")
        case .certifications:
            Fields(title: "Name", subtitle: "Issuer", date: true, url: true)
        case .languages:
            Fields(title: "Language", subtitle: "Level (Native, C1, B2…)", rating: "Rating")
        case .custom:
            Fields(title: "Title", subtitle: "Subtitle", location: true, dates: true, url: true, description: true)
        }
    }

    /// The line a list shows for an entry.
    func headline(of item: SectionItem) -> String {
        let parts = [item.title, item.subtitle].filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        return parts.isEmpty ? "New entry" : parts.joined(separator: " · ")
    }
}

struct ItemEditorView: View {
    let type: SectionType
    @Binding var item: SectionItem

    var body: some View {
        let fields = type.fields
        ThemedForm {
            Section {
                TextField(fields.title, text: $item.title, axis: .vertical)
                if let subtitle = fields.subtitle {
                    TextField(subtitle, text: $item.subtitle)
                }
                if fields.location {
                    TextField("Location", text: $item.location)
                }
                if fields.url {
                    TextField("Link", text: $item.url)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                }
            }
            if fields.dates || fields.date {
                Section {
                    if fields.dates {
                        TextField("Start (2024/07)", text: $item.start)
                        if !item.current {
                            TextField("End (2024/12, Expected 2026)", text: $item.end)
                        }
                        if fields.current {
                            Toggle("I still do this", isOn: $item.current)
                        }
                    }
                    if fields.date {
                        TextField("Date", text: $item.date)
                    }
                } header: {
                    Text("Dates")
                }
            }
            if fields.details {
                Section {
                    TextField("Python, SQL, Power BI…", text: $item.details, axis: .vertical)
                        .lineLimit(2...6)
                } header: {
                    Text("Details")
                } footer: {
                    Text("With details, the name is a group: “Languages: Python, SQL”.")
                }
            }
            if let rating = fields.rating {
                Section {
                    Picker(rating, selection: $item.level) {
                        Text("None").tag(0)
                        ForEach(1...5, id: \.self) { Text(String(repeating: "●", count: $0) + String(repeating: "○", count: 5 - $0)).tag($0) }
                    }
                }
            }
            if fields.description {
                Section {
                    TextEditor(text: $item.description)
                        .frame(minHeight: 160)
                } header: {
                    Text("Description")
                } footer: {
                    Text("One point per line starting with “- ”. **Bold** marks keywords. Points with a figure (time saved, users, scale) count as results.")
                }
            }
            Section {
                Toggle("Hide on the CV", isOn: $item.hidden)
            }
        }
        .navigationTitle(type.headline(of: item))
        .navigationBarTitleDisplayMode(.inline)
        .modifier(CVPreviewDrawer())
    }
}

/// A list of entries with add, delete, reorder and hide.
struct ItemListSection: View {
    let type: SectionType
    @Binding var items: [SectionItem]
    var title: String?
    @Environment(\.cvLivePreview) private var live

    var body: some View {
        Section {
            ForEach($items) { $item in
                NavigationLink {
                    ItemEditorView(type: type, item: $item)
                        .environment(\.cvLivePreview, live)
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(type.headline(of: item))
                            .foregroundStyle(item.hidden ? .secondary : .primary)
                            .strikethrough(item.hidden)
                        let dates = item.dateRange(.en)
                        if !dates.isEmpty || !item.details.isEmpty {
                            Text(item.details.isEmpty ? dates : item.details)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                }
                .swipeActions(edge: .leading) {
                    Button(item.hidden ? "Show" : "Hide", systemImage: item.hidden ? "eye" : "eye.slash") { item.hidden.toggle() }
                        .tint(.gray)
                }
            }
            .onDelete { items.remove(atOffsets: $0) }
            .onMove { items.move(fromOffsets: $0, toOffset: $1) }
            Button("Add entry", systemImage: "plus") {
                withAnimation { items.append(SectionItem()) }
            }
        } header: {
            if let title { Text(title) }
        }
    }
}
