//
//  ContentView.swift
//  Sforza
//
//  Created by Taneem Ahmed on 04.12.26.
//

import SwiftData
import SwiftUI

/// The areas of Sforza: the board, the CVs, the cover letters, the knowledge base and the job search, with the AI
/// agent on its own page. The app opens with a short animation and lands on the board.
struct ContentView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @Environment(AppearanceSettings.self) private var appearance
    @Query private var bases: [KnowledgeBase]
    @Query(filter: #Predicate<ResumeDocument> { $0.isMain }) private var mainCVs: [ResumeDocument]
    @Query private var applications: [JobApplication]

    @AppStorage("tab") private var tab = Tab.board
    @AppStorage("offeredSample") private var offeredSample = false
    @State private var showingSampleOffer = false
    @State private var showingSettings = false
    @State private var openAccount = false
    @State private var showingSplash = true
    @State private var showingAI = false
    @State private var aiRequest: AIRequest?
    /// The AI websites stay loaded (and signed in) while the app runs.
    @State private var aiStore = AIWebStore()

    enum Tab: String {
        case board, cvs, letters, knowledge, jobSearch
    }

    var body: some View {
        ZStack {
            tabs
            if showingSplash {
                SplashView {
                    showingSplash = false
                    if !offeredSample, applications.isEmpty {
                        offeredSample = true
                        showingSampleOffer = true
                    }
                }
                .transition(.opacity)
                .zIndex(1)
            }
        }
        .onAppear {
            // Every launch opens on the board, the dashboard of the job search.
            tab = .board
        }
        .task {
            Store.prepare(context)
            // Opening the app brings the account up to date (after sending what changed here).
            await SforzaSync.shared.syncAll(context: context, appearance: appearance, force: true)
        }
    }

    private var tabs: some View {
        TabView(selection: $tab) {
            SwiftUI.Tab("Board", systemImage: "rectangle.split.3x1", value: Tab.board) {
                BoardView()
            }
            SwiftUI.Tab("My CVs", systemImage: "doc.text", value: Tab.cvs) {
                CVsView()
            }
            SwiftUI.Tab("Letters", systemImage: "envelope", value: Tab.letters) {
                LettersView()
            }
            SwiftUI.Tab("Knowledge", systemImage: "books.vertical", value: Tab.knowledge) {
                KnowledgeView()
            }
            .badge(knowledgeScore < 60 ? Text("\(knowledgeScore)") : nil)
            SwiftUI.Tab("Job search", systemImage: "magnifyingglass.circle", value: Tab.jobSearch) {
                JobSearchView()
            }
        }
        .environment(\.openSettings, { showingSettings = true })
        .environment(\.openAI, { showingAI = true })
        .environment(\.askAI, { text in
            aiRequest = AIRequest(text: text)
            showingAI = true
        })
        .fullScreenCover(isPresented: $showingAI) {
            AIBrowserView(store: aiStore, request: $aiRequest)
                .themed()
        }
        .sheet(isPresented: $showingSettings, onDismiss: { openAccount = false }) {
            Group {
                if openAccount {
                    NavigationStack {
                        AccountView()
                            .toolbar {
                                ToolbarItem(placement: .confirmationAction) {
                                    Button("Done") { showingSettings = false }
                                }
                            }
                    }
                } else {
                    SettingsView()
                }
            }
            .themed()
        }
        .onAppear { KeyboardDismissal.install() }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .background:
                // Kept in the app, and sent to the account as the app closes.
                try? context.save()
                SforzaSync.shared.stopWatching()
                SforzaSync.shared.sendChanges(context: context, appearance: appearance)
            case .active:
                SforzaSync.shared.startWatching()
                Task { await SforzaSync.shared.syncAll(context: context, appearance: appearance) }
            default:
                try? context.save()
            }
        }
        .alert("Welcome to Sforza", isPresented: $showingSampleOffer) {
            Button("Sign in to Sforza") {
                openAccount = true
                showingSettings = true
            }
            Button("Load sample data") { Store.loadSample(into: context) }
            Button("Start empty", role: .cancel) {}
        } message: {
            Text("Bring in your Sforza account, look around with the sample data of a fictional applicant, or start with an empty master CV. Everything is kept on this device.")
        }
    }

    private var knowledgeScore: Int {
        guard let base = bases.first else { return 0 }
        let master = mainCVs.first
        return KnowledgeScore(content: master.map { $0.bestContent(for: $0.sourceLang) }, library: base.library, notes: base.notes).score
    }
}

#Preview {
    ContentView()
        .previewEnvironment()
        .modelContainer(Store.preview())
}
