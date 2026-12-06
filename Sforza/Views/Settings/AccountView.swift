//
//  AccountView.swift
//  Sforza
//

import SwiftData
import SwiftUI

/// Signs in to a Sforza server and brings the account's data into the app.
struct AccountView: View {
    @Environment(\.modelContext) private var context
    @Environment(AppearanceSettings.self) private var appearance
    @Environment(\.theme) private var theme

    @AppStorage(AccountKeys.server) private var server = SforzaAPI.defaultServer.absoluteString
    @AppStorage(AccountKeys.username) private var username = ""
    @AppStorage(AccountKeys.lastImport) private var lastImport = 0.0
    @State private var password = ""
    @State private var signedIn = Keychain.string(AccountKeys.session) != nil
    @State private var busy = false
    @State private var message: String?
    @State private var failed = false

    var body: some View {
        ThemedForm {
            if signedIn {
                Section {
                    LabeledContent("Account", value: username)
                    LabeledContent("Server", value: URL(string: server)?.host() ?? server)
                    syncStatus
                } footer: {
                    Text("Sforza syncs with your account by itself: when the app opens, your changes are sent and the account is imported; when you leave the app, your changes are sent. Everything is also kept on this iPhone.")
                }
                Section {
                    Button {
                        Task { await SforzaSync.shared.syncAll(context: context, appearance: appearance, force: true) }
                    } label: {
                        Label(isSyncing ? "Syncing…" : "Sync now", systemImage: "arrow.triangle.2.circlepath")
                    }
                    .disabled(busy || isSyncing)
                    Button("Sign out", systemImage: "rectangle.portrait.and.arrow.right", role: .destructive) {
                        Task { await signOut() }
                    }
                    .disabled(busy)
                }
            } else {
                Section {
                    TextField("Server", text: $server)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    TextField("Username", text: $username)
                        .textContentType(.username)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    SecureField("Password", text: $password)
                        .textContentType(.password)
                        .onSubmit { Task { await signIn() } }
                } header: {
                    Text("Sforza account")
                } footer: {
                    Text("Brings your CVs, board, letters, knowledge base, job-search profile, theme and MCP connector into the app. Your password is used once to sign in and is not kept; the session is stored in the Keychain.")
                }
                Section {
                    Button {
                        Task { await signIn() }
                    } label: {
                        Label(busy ? "Signing in…" : "Sign in and import", systemImage: "person.crop.circle.badge.checkmark")
                    }
                    .disabled(busy || username.isEmpty || password.isEmpty)
                }
            }
            if let message {
                Section {
                    Label(message, systemImage: failed ? "exclamationmark.triangle" : "checkmark.circle")
                        .foregroundStyle(failed ? .red : theme.primary)
                }
            }
            if busy {
                Section { ProgressView().frame(maxWidth: .infinity) }
            }
        }
        .navigationTitle("Account")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var api: SforzaAPI {
        SforzaAPI(base: URL(string: server.trimmingCharacters(in: .whitespaces)) ?? SforzaAPI.defaultServer,
                  session: Keychain.string(AccountKeys.session))
    }

    private func signIn() async {
        guard !busy else { return }
        busy = true
        message = nil
        defer { busy = false }
        do {
            let session = try await api.login(username: username.trimmingCharacters(in: .whitespaces), password: password)
            Keychain.set(session, for: AccountKeys.session)
            // Syncing starts now: what was made in the app before (sample data, say) stays here only.
            SyncState.since = .now
            password = ""
            signedIn = true
            busy = false
            await runImport()
        } catch {
            failed = true
            message = error.localizedDescription
        }
    }

    private var isSyncing: Bool {
        if case .syncing = SforzaSync.shared.status { return true }
        return false
    }

    @ViewBuilder
    private var syncStatus: some View {
        switch SforzaSync.shared.status {
        case .syncing(let note):
            LabeledContent("Sync") { HStack(spacing: 6) { ProgressView(); Text(note) } }
        case .done(let date):
            LabeledContent("Last sync", value: date.formatted(date: .abbreviated, time: .shortened))
        case .failed(let problem):
            VStack(alignment: .leading, spacing: 2) {
                Text("Last sync").font(.caption).foregroundStyle(.secondary)
                Label(problem, systemImage: "exclamationmark.triangle").font(.subheadline).foregroundStyle(.orange)
            }
        case .idle:
            if lastImport > 0 {
                LabeledContent("Last sync", value: Date(timeIntervalSince1970: lastImport).formatted(date: .abbreviated, time: .shortened))
            }
        }
    }

    private func runImport() async {
        busy = true
        message = "Importing…"
        failed = false
        defer { busy = false }
        do {
            let summary = try await SforzaImporter.importAccount(api: api, context: context, appearance: appearance)
            lastImport = Date.now.timeIntervalSince1970
            message = "Imported \(summary.resumes) CVs, \(summary.applications) applications and \(summary.letters) letters."
        } catch SforzaAPI.Failure.signedOut {
            Keychain.set(nil, for: AccountKeys.session)
            signedIn = false
            failed = true
            message = SforzaAPI.Failure.signedOut.localizedDescription
        } catch {
            failed = true
            message = error.localizedDescription
        }
    }

    private func signOut() async {
        // Send what changed before leaving the account.
        await SforzaSync.shared.syncAll(context: context, appearance: appearance, force: true)
        await api.logout()
        Keychain.set(nil, for: AccountKeys.session)
        Keychain.set(nil, for: AccountKeys.connector)
        SyncState.reset()
        signedIn = false
        message = "Signed out. The imported data stays in the app."
        failed = false
    }
}
