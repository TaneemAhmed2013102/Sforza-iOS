//
//  SforzaSync.swift
//  Sforza
//
//  Keeps the app and the Sforza account in step while signed in:
//  • a few seconds after something changes here, it is sent to the account;
//  • when the app opens or comes back, and whenever the account changed elsewhere (checked every 30 seconds while
//    the app is open), what changed here is sent first and then the account is imported;
//  • when the app goes to the background, anything not yet sent is sent, with the time iOS grants for it.
//  Everything also stays in the app's own storage, so it works offline and catches up later.
//

import OSLog
import SwiftData
import SwiftUI
import UIKit

let syncLog = Logger(subsystem: "com.taneem.Sforza", category: "sync")

@Observable
final class SforzaSync {
    static let shared = SforzaSync()

    enum Status: Equatable {
        case idle
        case syncing(String)
        case done(Date)
        case failed(String)
    }

    var status = Status.idle

    private enum Job: Int, Comparable {
        case send = 0
        case full = 1
        static func < (a: Job, b: Job) -> Bool { a.rawValue < b.rawValue }
    }

    @ObservationIgnored private var running = false
    /// Asked for while a run was going: done right after it, the bigger of the two.
    @ObservationIgnored private var queued: Job?
    @ObservationIgnored private var lastFull: Date?
    @ObservationIgnored private var context: ModelContext?
    @ObservationIgnored private var appearance: AppearanceSettings?
    @ObservationIgnored private var debounce: Task<Void, Never>?
    @ObservationIgnored private var poll: Task<Void, Never>?
    @ObservationIgnored private var saveObserver: NSObjectProtocol?

    var isSignedIn: Bool { Keychain.string(AccountKeys.session) != nil }

    private var api: SforzaAPI {
        let server = URL(string: UserDefaults.standard.string(forKey: AccountKeys.server) ?? "") ?? SforzaAPI.defaultServer
        return SforzaAPI(base: server, session: Keychain.string(AccountKeys.session))
    }

    // MARK: Wiring

    /// Starts watching the app's saves, so changes go to the account shortly after they are made.
    func attach(context: ModelContext, appearance: AppearanceSettings) {
        self.context = context
        self.appearance = appearance
        guard saveObserver == nil else { return }
        saveObserver = NotificationCenter.default.addObserver(forName: ModelContext.didSave, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.changedHere() }
        }
    }

    private func changedHere() {
        // Saves made by the sync itself are not new changes.
        guard isSignedIn, !running else { return }
        debounce?.cancel()
        debounce = Task {
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            await run(.send)
        }
    }

    /// While the app is open: every 8 seconds, sends what changed here (nothing goes out when nothing changed);
    /// every 30 seconds, asks the server whether the account changed elsewhere and imports it if so.
    func startWatching() {
        poll?.cancel()
        poll = Task {
            var tick = 0
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(8))
                tick += 1
                guard !Task.isCancelled, isSignedIn, !running, let context else { continue }
                try? context.save()
                if tick % 4 == 0, let stamps = try? await api.data("api/changes"), stamps != SyncState.changeStamps {
                    syncLog.info("the account changed elsewhere; syncing")
                    await run(.full)
                } else if SforzaExport.hasChanges(context: context) {
                    await run(.send)
                }
            }
        }
    }

    func stopWatching() {
        poll?.cancel()
        poll = nil
    }

    // MARK: Runs

    /// Sends local changes, then imports the account. `force` skips the one-minute pause between automatic runs.
    func syncAll(context: ModelContext, appearance: AppearanceSettings, force: Bool = false) async {
        attach(context: context, appearance: appearance)
        if !force, let lastFull, Date.now.timeIntervalSince(lastFull) < 15 { return }
        await run(.full)
    }

    /// Sends what changed when the app goes to the background, asking iOS for time to finish.
    func sendChanges(context: ModelContext, appearance: AppearanceSettings) {
        attach(context: context, appearance: appearance)
        debounce?.cancel()
        Task { await run(.send) }
    }

    private func run(_ job: Job) async {
        guard isSignedIn, let context, let appearance else {
            syncLog.info("sync skipped: signed in \(self.isSignedIn)")
            return
        }
        if running {
            // Not dropped: done as soon as the current run ends.
            queued = max(queued ?? job, job)
            syncLog.info("sync queued: \(job == .full ? "full" : "send")")
            return
        }
        running = true
        // A run started in the foreground can finish after the app goes to the background.
        let background = UIApplication.shared.beginBackgroundTask(withName: "Sforza sync")
        defer {
            running = false
            UIApplication.shared.endBackgroundTask(background)
        }
        if SyncState.since == nil { SyncState.since = .now }
        try? context.save()
        do {
            status = .syncing("Sending your changes…")
            let report = try await SforzaExport.push(api: api, context: context, appearance: appearance)
            syncLog.info("sent: \(report.sent.joined(separator: ", ")); problems: \(report.problems.joined(separator: "; "))")
            // The account's "what changed" marker now includes our own changes; they are not news from elsewhere.
            if job == .send, !report.sent.isEmpty, let stamps = try? await api.data("api/changes") {
                SyncState.changeStamps = stamps
            }
            if job == .full {
                status = .syncing("Importing your account…")
                let summary = try await SforzaImporter.importAccount(api: api, context: context, appearance: appearance)
                lastFull = .now
                UserDefaults.standard.set(Date.now.timeIntervalSince1970, forKey: AccountKeys.lastImport)
                syncLog.info("imported \(summary.resumes) CVs, \(summary.applications) cards")
            }
            status = report.problems.isEmpty ? .done(.now) : .failed(report.problems.joined(separator: "\n"))
        } catch SforzaAPI.Failure.signedOut {
            syncLog.error("the server said the session ended; signing out")
            Keychain.set(nil, for: AccountKeys.session)
            status = .failed("Your session ended. Sign in again under Settings › Account.")
        } catch let error as URLError {
            syncLog.error("offline: \(error.localizedDescription)")
            status = .failed("Offline. Your changes are kept and sync when you're back online.")
        } catch {
            syncLog.error("sync failed: \(error.localizedDescription)")
            status = .failed(error.localizedDescription)
        }
        if let next = queued {
            queued = nil
            running = false
            await run(next)
        }
    }
}
