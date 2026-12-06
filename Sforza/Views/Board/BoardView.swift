//
//  BoardView.swift
//  Sforza
//
//  The applications board: a column per stage, cards dragged between them.
//

import SwiftData
import SwiftUI

struct BoardView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \BoardColumn.position) private var columns: [BoardColumn]
    @Query(sort: \JobApplication.order) private var applications: [JobApplication]

    @State private var search = ""
    @State private var selected: JobApplication?
    @State private var showingAdd = false
    /// The column of a card just added, to scroll to.
    @State private var added: String?
    @State private var showingAddColumn = false
    @State private var renaming: BoardColumn?
    @State private var newName = ""
    @State private var deleting: BoardColumn?

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                // A plain stack: the board has a handful of columns, and a lazy one kept showing an old
                // list in a column after a card was added.
                HStack(alignment: .top, spacing: 12) {
                    ForEach(shownColumns) { column in
                        BoardColumnView(
                            column: column,
                            cards: cards(in: column),
                            canDelete: columns.count > 1,
                            onOpen: { selected = $0 },
                            onDrop: { application, target in
                                BoardActions.move(application, to: column.key, before: target, among: applications)
                            },
                            onRename: {
                                newName = column.label
                                renaming = column
                            },
                            onDelete: { deleting = column },
                            onAdd: { addCard(to: column) }
                        )
                        .containerRelativeFrame(.horizontal) { width, _ in min(320, width * 0.86) }
                        .id(column.key)
                    }
                }
                .scrollTargetLayout()
                .padding(.horizontal)
                .padding(.vertical, 8)
            }
            .scrollTargetBehavior(.viewAligned)
            .onChange(of: search) {
                // The columns with results come first and are brought into view.
                if let first = shownColumns.first {
                    withAnimation(.snappy) { proxy.scrollTo(first.key, anchor: .leading) }
                }
            }
            .onChange(of: added) {
                guard let added else { return }
                let key = columns.contains { $0.key == added } ? added : columns.first?.key
                withAnimation(.snappy) { proxy.scrollTo(key, anchor: .leading) }
                self.added = nil
            }
            }
            .overlay {
                if isSearching, shownColumns.isEmpty {
                    ContentUnavailableView.search(text: search)
                }
            }
            .animation(.snappy, value: shownColumns.map(\.key))
            .background { ThemeBackdrop() }
            .navigationTitle("Board")
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search jobs and companies")
            .toolbar {
                AppToolbar()
                ToolbarItem(placement: .primaryAction) {
                    Button("New application", systemImage: "plus") { showingAdd = true }
                }
                ToolbarItem(placement: .secondaryAction) {
                    Button("Add column", systemImage: "rectangle.stack.badge.plus") { showingAddColumn = true }
                }
            }
            .sheet(isPresented: $showingAdd) {
                AddApplicationView(columns: columns, applications: applications) { application in
                    // The new card shows at the top of its column, brought into view; a search could hide it.
                    search = ""
                    added = application.stage
                }
            }
            .sheet(isPresented: $showingAddColumn) {
                AddColumnView(columns: columns)
            }
            .sheet(item: $selected, onDismiss: {
                // A card edited or added from a column goes to the account when it is closed.
                try? context.save()
                SforzaSync.shared.sendNow()
            }) { application in
                NavigationStack {
                    ApplicationDetailView(application: application)
                }
            }
            .alert("Rename column", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
                TextField("Name", text: $newName)
                Button("Cancel", role: .cancel) { renaming = nil }
                Button("Rename") {
                    let name = newName.trimmingCharacters(in: .whitespaces)
                    if let renaming, !name.isEmpty { renaming.label = name }
                    renaming = nil
                }
            }
            .confirmationDialog(
                "Delete “\(deleting?.label ?? "")”?",
                isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                titleVisibility: .visible
            ) {
                if let deleting {
                    ForEach(columns.filter { $0 != deleting }) { target in
                        Button("Delete and move cards to \(target.label)", role: .destructive) {
                            BoardActions.delete(deleting, moveTo: target, columns: columns, applications: applications, context: context)
                            self.deleting = nil
                        }
                    }
                }
            } message: {
                Text("Its cards go to the column you pick. “Add column” brings a built-in column back.")
            }
        }
    }

    private var isSearching: Bool { !search.trimmingCharacters(in: .whitespaces).isEmpty }

    /// While searching, only the columns with results, in board order; otherwise all of them.
    private var shownColumns: [BoardColumn] {
        isSearching ? columns.filter { !cards(in: $0).isEmpty } : columns
    }

    /// The cards of a column that match the search. Cards whose column was removed show in the first one.
    private func cards(in column: BoardColumn) -> [JobApplication] {
        let keys = Set(columns.map(\.key))
        let query = search.trimmingCharacters(in: .whitespaces)
        return applications.filter { application in
            let inColumn = application.stage == column.key || (column == columns.first && !keys.contains(application.stage))
            guard inColumn else { return false }
            guard !query.isEmpty else { return true }
            return application.title.localizedStandardContains(query) || application.company.localizedStandardContains(query)
                || application.location.localizedStandardContains(query) || application.notes.localizedStandardContains(query)
                || application.source.localizedStandardContains(query)
        }
    }

    private func addCard(to column: BoardColumn) {
        let application = JobApplication(stage: column.key, order: BoardActions.topOrder(in: column.key, among: applications))
        let main = (try? context.fetch(FetchDescriptor<ResumeDocument>(predicate: #Predicate { $0.isMain })))?.first
        application.resume = main
        application.lang = main?.sourceLang
        context.insert(application)
        try? context.save()
        selected = application
    }
}

struct BoardColumnView: View {
    let column: BoardColumn
    let cards: [JobApplication]
    let canDelete: Bool
    let onOpen: (JobApplication) -> Void
    let onDrop: (JobApplication, JobApplication?) -> Void
    let onRename: () -> Void
    let onDelete: () -> Void
    let onAdd: () -> Void

    @Environment(\.modelContext) private var context
    @Environment(\.theme) private var theme
    @State private var targeted = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Circle().fill(column.isBuiltin ? column.base.color : .teal).frame(width: 8, height: 8)
                Text(column.label).font(.headline)
                Text("\(cards.count)")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
                Spacer()
                Menu {
                    Button("Add a card", systemImage: "plus", action: onAdd)
                    Button("Rename", systemImage: "pencil", action: onRename)
                    if canDelete {
                        Button("Delete column", systemImage: "trash", role: .destructive, action: onDelete)
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .frame(width: 30, height: 30)
                        .contentShape(.rect)
                }
                .accessibilityLabel("\(column.label) column options")
            }
            .padding(.horizontal, 4)

            ScrollView {
                LazyVStack(spacing: 8) {
                    ForEach(cards) { card in
                        Button { onOpen(card) } label: {
                            ApplicationCard(application: card)
                        }
                        .buttonStyle(.plain)
                        .draggable(card.id.uuidString) {
                            ApplicationCard(application: card).frame(width: 260)
                        }
                        .dropDestination(for: String.self) { ids, _ in
                            drop(ids, before: card)
                        } isTargeted: { _ in }
                        .contextMenu {
                            Button("Open", systemImage: "arrow.up.right.square") { onOpen(card) }
                            Button("Delete", systemImage: "trash", role: .destructive) { context.delete(card) }
                        }
                    }
                    if cards.isEmpty {
                        Text("Drop a card here")
                            .font(.subheadline)
                            .foregroundStyle(.tertiary)
                            .frame(maxWidth: .infinity, minHeight: 80)
                            .background(RoundedRectangle(cornerRadius: 12).strokeBorder(.quaternary, style: StrokeStyle(lineWidth: 1, dash: [5])))
                    }
                }
                .padding(.bottom, 40)
            }
            .scrollIndicators(.hidden)
        }
        .padding(10)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(RoundedRectangle(cornerRadius: 18).fill(targeted ? theme.primary.opacity(0.14) : theme.muted.opacity(0.55)))
        .dropDestination(for: String.self) { ids, _ in
            drop(ids, before: nil)
        } isTargeted: { targeted = $0 }
    }

    private func drop(_ ids: [String], before target: JobApplication?) -> Bool {
        guard let id = ids.first.flatMap(UUID.init(uuidString:)),
              let application = try? context.fetch(FetchDescriptor<JobApplication>(predicate: #Predicate { $0.id == id })).first
        else { return false }
        withAnimation(.snappy) { onDrop(application, target) }
        return true
    }
}

/// A card on the board.
struct ApplicationCard: View {
    let application: JobApplication
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 10) {
                LogoView(data: application.logo, name: application.company.isEmpty ? application.title : application.company, size: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text(application.title.isEmpty ? "Untitled application" : application.title)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(2)
                    Text([application.company, application.location].filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                if let fit = application.fitScore {
                    ScoreRing(value: fit, size: 30, lineWidth: 3)
                }
            }

            let chips = chips
            if !chips.isEmpty {
                FlowLayout(spacing: 6, lineSpacing: 4) {
                    ForEach(chips, id: \.text) { chip in
                        Label(chip.text, systemImage: chip.symbol)
                            .font(.caption2.weight(.medium))
                            .lineLimit(1)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(chip.tint.opacity(0.14), in: .capsule)
                            .foregroundStyle(chip.tint)
                    }
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.card, in: .rect(cornerRadius: 14))
        .shadow(color: .black.opacity(0.06), radius: 3, y: 1)
        .contentShape(.rect(cornerRadius: 14))
    }

    private struct Chip {
        let text: String
        let symbol: String
        let tint: Color
    }

    private var chips: [Chip] {
        var out: [Chip] = []
        if let date = application.nextDate {
            let days = date.daysFromToday
            let text = application.nextStep.isEmpty ? date.shortLabel : "\(application.nextStep) · \(date.shortLabel)"
            out.append(Chip(text: text, symbol: "calendar", tint: days < 0 ? .red : days <= 2 ? .orange : .blue))
        } else if !application.nextStep.isEmpty {
            out.append(Chip(text: application.nextStep, symbol: "arrow.forward.circle", tint: .blue))
        }
        if let deadline = application.deadline, application.baseStage.isUnsent {
            let days = deadline.daysFromToday
            out.append(Chip(text: "Apply by \(deadline.shortLabel)", symbol: "hourglass", tint: days < 0 ? .red : days <= 3 ? .orange : .secondary))
        }
        if let applied = application.appliedOn, !application.baseStage.isUnsent {
            out.append(Chip(text: "Applied \(applied.shortLabel)", symbol: "paperplane", tint: .secondary))
        }
        let letters = application.sortedLetters
        if !letters.isEmpty {
            let edited = letters.contains { if case .edited = $0.sentState { true } else { false } }
            out.append(Chip(text: letters.map(\.lang.flag).joined(separator: " "), symbol: edited ? "pencil.circle" : "envelope", tint: edited ? .orange : .purple))
        }
        return out
    }
}

#Preview {
    BoardView()
        .previewEnvironment()
        .modelContainer(Store.preview())
}
