//
//  AIBrowserView.swift
//  Sforza
//
//  The AI page: Claude, ChatGPT or Gemini, signed in with the user's own account. Buttons put the user's profile or
//  a ready-made request into the chat; whatever the AI saves to the app lands in the app.
//

import SwiftData
import SwiftUI
import WebKit

struct AIBrowserView: View {
    let store: AIWebStore
    /// A request from elsewhere in the app, typed into the chat when the page opens.
    @Binding var request: AIRequest?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(\.theme) private var theme
    @AppStorage("ai.site") private var site = AISite.claude
    @State private var showingHelp = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                topBar
                AIWebView(webView: store.webView(for: site))
                    .id(site)
                    .transition(.opacity)
                actions
            }
            .background(theme.background)
            .toolbar(.hidden, for: .navigationBar)
            .overlay(alignment: .top) {
                if let toast = store.toast {
                    Label(toast, systemImage: "checkmark.circle.fill")
                        .font(.subheadline.weight(.medium))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(.regularMaterial, in: .capsule)
                        .shadow(color: .black.opacity(0.15), radius: 8, y: 2)
                        .padding(.top, 54)
                        .padding(.horizontal)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .sheet(isPresented: $showingHelp) { help }
            .onAppear {
                store.onBlock = { json in AIBridge.save(json, in: context) }
                sendPending()
            }
            .onChange(of: request) { sendPending() }
        }
    }

    /// One slim bar: Sforza and the page's name, the AI switcher, the browser menu and Close.
    private var topBar: some View {
        HStack(spacing: 10) {
            HStack(spacing: 8) {
                ThemeLogo(size: 30)
                VStack(alignment: .leading, spacing: 0) {
                    Text("My AI")
                        .font(.subheadline.weight(.bold))
                    Text(site.name)
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(theme.mutedForeground)
                        .contentTransition(.opacity)
                }
            }
            .accessibilityElement(children: .combine)

            Spacer(minLength: 4)

            AISitePicker(selection: $site)

            Menu {
                Button("Back", systemImage: "chevron.backward") { store.webView(for: site).goBack() }
                Button("Forward", systemImage: "chevron.forward") { store.webView(for: site).goForward() }
                Button("Reload", systemImage: "arrow.clockwise") { store.webView(for: site).reload() }
                Button("Start page", systemImage: "house") { store.webView(for: site).load(URLRequest(url: site.home)) }
                Divider()
                Button("How saving works", systemImage: "questionmark.circle") { showingHelp = true }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 15, weight: .semibold))
                    .frame(width: 34, height: 34)
                    .background(theme.muted.opacity(0.8), in: .circle)
            }
            .accessibilityLabel("Browser options")

            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .bold))
                    .frame(width: 34, height: 34)
                    .background(theme.muted.opacity(0.8), in: .circle)
            }
            .accessibilityLabel("Close")
        }
        .foregroundStyle(theme.foreground)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(.bar)
    }

    private func sendPending() {
        guard let pending = request else { return }
        request = nil
        store.insert(pending.text, into: site)
    }

    private var actions: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                action("Share my profile", "person.text.rectangle") {
                    store.insert(AIBridge.profilePrompt(in: context), into: site)
                }
                action("Find jobs", "magnifyingglass") {
                    store.insert(AIBridge.findJobsPrompt(in: context), into: site)
                }
                action("Clear", "eraser") {
                    store.clear(site)
                }
                // The system Paste button reads the clipboard without a permission prompt.
                HStack(spacing: 6) {
                    PasteButton(payloadType: String.self) { strings in
                        store.savePasted(strings.joined(separator: "\n"))
                    }
                    .buttonBorderShape(.capsule)
                    .labelStyle(.titleAndIcon)
                    .controlSize(.small)
                    .tint(theme.primary)
                    Text("a copied answer to save")
                        .font(.caption)
                        .foregroundStyle(theme.mutedForeground)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
        }
        .scrollIndicators(.hidden)
        .background(.bar)
    }

    private func action(_ title: String, _ symbol: String, _ run: @escaping () -> Void) -> some View {
        Button(action: run) {
            Label(title, systemImage: symbol)
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(theme.primary.opacity(0.12), in: .capsule)
                .foregroundStyle(theme.primary)
        }
        .buttonStyle(.plain)
    }

    private var help: some View {
        NavigationStack {
            ThemedForm {
                Section {
                    Label("Sign in to Claude, ChatGPT or Gemini with your own account. You stay signed in.", systemImage: "person.crop.circle.badge.checkmark")
                    Label("“Share my profile” puts your job-search details, master CV and knowledge base into the chat, with how to save to the app.", systemImage: "person.text.rectangle")
                    Label("Ask anything. When you say “save it to the app”, the AI answers with a small Sforza block and the app saves it at once.", systemImage: "text.bubble")
                    Label("Job postings go to Saved on the board, CVs to My CVs, letters to their application.", systemImage: "tray.and.arrow.down")
                    Label("If a save doesn't show up, copy the AI's answer and tap Paste at the bottom.", systemImage: "doc.on.clipboard")
                } header: {
                    Text("How it works")
                }
                Section {
                    Text("The buttons on the board, the CVs and the letters (“Ask my AI…”) open this page with the request already written.")
                        .font(.footnote)
                }
            }
            .navigationTitle("Your AI and Sforza")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { showingHelp = false }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
